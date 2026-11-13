package com.example.tr_workspace

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.MediaMetadataRetriever
import android.util.AtomicFile
import androidx.exifinterface.media.ExifInterface
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.security.MessageDigest
import java.time.Instant
import java.util.UUID

data class MediaContext(val origin: String, val userId: Long, val ownerType: String, val ownerId: Long) {
    init {
        require(origin.isNotBlank() && userId > 0 && ownerId > 0)
        require(ownerType in setOf("exercise", "scheduled_training"))
    }
    fun json() = JSONObject().put("server_origin", origin).put("user_id", userId)
        .put("owner_type", ownerType).put("owner_id", ownerId)

    companion object {
        fun from(map: Map<*, *>) = MediaContext(map["server_origin"] as String,
            (map["user_id"] as Number).toLong(), map["owner_type"] as String,
            (map["owner_id"] as Number).toLong())
        fun from(json: JSONObject) = MediaContext(json.getString("server_origin"),
            json.getLong("user_id"), json.getString("owner_type"), json.getLong("owner_id"))
    }
}

data class LocalMedia(val json: JSONObject) {
    val id: String get() = json.getString("local_id")
    val path: String get() = json.getString("relative_path")
    val kind: String get() = json.getString("kind")
    val name: String get() = json.getString("display_name")
}

class LocalMediaRepository(root: File, val context: MediaContext) {
    private val directory = File(root, MessageDigest.getInstance("SHA-256")
        .digest(context.json().toString().toByteArray()).joinToString("") { "%02x".format(it) })
    private val index get() = AtomicFile(File(directory, "index.json"))

    private fun ensureDirectory() {
        if (!directory.isDirectory && !directory.mkdirs()) throw IOException("storage")
    }

    fun stage(): File {
        ensureDirectory()
        return File(directory, "${UUID.randomUUID()}.part")
    }

    fun file(item: LocalMedia): File {
        require(item.path.matches(Regex("[0-9a-f-]{36}\\.(jpg|media)")))
        require(MediaContext.from(item.json) == context)
        return File(directory, item.path)
    }

    fun list(): List<LocalMedia> = synchronized(lock) {
        if (!index.baseFile.exists() && !File(directory, "index.json.bak").exists()) return emptyList()
        val data = index.openRead().bufferedReader().use { JSONArray(it.readText()) }
        (0 until data.length()).map { LocalMedia(data.getJSONObject(it)) }.onEach {
            file(it)
            UUID.fromString(it.id)
            require(it.kind in setOf("photo", "audio", "video"))
            Instant.parse(it.json.getString("created_at"))
        }.sortedWith(compareBy({ it.json.getString("created_at") }, { it.id }))
    }

    fun commit(staged: File, kind: String, mime: String, name: String): LocalMedia = synchronized(lock) {
        require(staged.parentFile?.canonicalFile == directory.canonicalFile && staged.extension == "part")
        require(kind in setOf("photo", "audio", "video"))
        val id = UUID.randomUUID().toString()
        val destination = File(directory, "$id.${if (kind == "photo") "jpg" else "media"}")
        try {
            if (staged.length() == 0L || !staged.renameTo(destination)) throw IOException("storage")
            val item = LocalMedia(context.json().put("local_id", id).put("kind", kind)
                .put("relative_path", destination.name).put("mime_type", mime)
                .put("created_at", Instant.now().toString()).put("display_name", name.take(255)))
            val entries = JSONArray()
            list().forEach { entries.put(it.json) }
            entries.put(item.json)
            val output = index.startWrite()
            try {
                output.write(entries.toString().toByteArray())
                index.finishWrite(output)
            } catch (error: Exception) {
                index.failWrite(output)
                throw error
            }
            item
        } catch (error: Exception) {
            staged.delete()
            destination.delete()
            throw error
        }
    }

    fun import(input: InputStream, mime: String, name: String, cancelled: () -> Boolean): LocalMedia {
        require(mime.startsWith("audio/") || mime.startsWith("video/"))
        val staged = stage()
        try {
            input.use { source ->
                staged.outputStream().use { output ->
                    val buffer = ByteArray(32 * 1024)
                    var total = 0L
                    while (true) {
                        if (cancelled()) throw IOException("cancelled")
                        val count = source.read(buffer)
                        if (count < 0) break
                        total += count
                        if (total > MAX_BYTES) throw IOException("size")
                        output.write(buffer, 0, count)
                    }
                    output.fd.sync()
                }
            }
            val metadata = MediaMetadataRetriever()
            try {
                metadata.setDataSource(staged.path)
                val key = if (mime.startsWith("video/")) MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO
                    else MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO
                if (metadata.extractMetadata(key) != "yes") throw IOException("format")
            } finally {
                metadata.release()
            }
            if (cancelled()) throw IOException("cancelled")
            return commit(staged, mime.substringBefore('/'), mime, name)
        } finally {
            staged.delete()
        }
    }

    fun image(item: LocalMedia, width: Int, height: Int): Bitmap {
        val path = file(item).path
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw IOException("format")
        var sample = 1
        while (bounds.outWidth / sample > width.coerceAtLeast(1) * 2 ||
            bounds.outHeight / sample > height.coerceAtLeast(1) * 2) sample *= 2
        val exif = ExifInterface(path)
        val bitmap = BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: throw IOException("format")
        val matrix = Matrix().apply {
            postRotate(exif.rotationDegrees.toFloat())
            if (exif.isFlipped) postScale(-1f, 1f)
        }
        val oriented = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        if (oriented !== bitmap) bitmap.recycle()
        return oriented
    }

    companion object {
        const val MAX_BYTES = 100L * 1024 * 1024
        private val lock = Any()
    }
}
