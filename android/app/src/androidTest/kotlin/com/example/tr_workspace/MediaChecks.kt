package com.example.tr_workspace

import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.CheckBox
import android.widget.EditText
import android.widget.TextView
import androidx.exifinterface.media.ExifInterface
import androidx.media3.exoplayer.ExoPlayer
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.File
import java.io.InputStream

// Uses the platform runner so repository checks need no additional test dependencies.
class MediaChecks : Instrumentation() {
    override fun onCreate(arguments: Bundle?) { super.onCreate(arguments); start() }
    override fun onStart() {
        val result = Bundle()
        try {
            repositoryChecks()
            playerChecks()
            WorkspaceChecks(this).run()
            result.putString("stream", "Media and workspace checks passed: storage, SQLite migration/isolation, charts, WebView orientation/timer, playback and lifecycle")
            finish(Activity.RESULT_OK, result)
        } catch (error: Throwable) {
            result.putString("stream", error.stackTraceToString())
            finish(Activity.RESULT_CANCELED, result)
        }
    }

    private fun rejects(action: () -> Unit) {
        check(runCatching(action).isFailure) { "Expected a rejected operation" }
    }

    private fun repositoryChecks() {
        val root = File(targetContext.cacheDir, "media-checks-${System.nanoTime()}")
        val context = MediaContext("https://one.example/api/mobile/v1/", 1, "exercise", 7)
        val repo = LocalMediaRepository(root, context)
        try {
            check(repo.list().isEmpty())
            val staged = repo.stage()
            val bitmap = Bitmap.createBitmap(60, 40, Bitmap.Config.ARGB_8888)
            staged.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 85, it) }
            bitmap.recycle()
            ExifInterface(staged.path).apply {
                setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_ROTATE_90.toString())
                saveAttributes()
            }
            val photo = repo.commit(staged, "photo", "image/jpeg", "Own image")
            check(LocalMediaRepository(root, context).list().single().id == photo.id)
            val image = repo.image(photo, 100, 100)
            check(image.width == 40 && image.height == 60)
            image.recycle()
            for (other in listOf(context.copy(userId = 2), context.copy(origin = "https://two.example/api/mobile/v1/"),
                context.copy(origin = "demo://trainer_workspace"), context.copy(ownerId = 8),
                context.copy(ownerType = "scheduled_training"))) {
                val foreign = LocalMediaRepository(root, other)
                check(foreign.list().isEmpty())
                rejects { foreign.file(photo) }
            }
            val unsafe = LocalMedia(JSONObject(photo.json.toString()).put("relative_path", "../outside.jpg"))
            rejects { repo.file(unsafe) }
            val blocked = File(repo.file(photo).parentFile, "index.json.new").apply { mkdir() }
            File(blocked, "block").writeText("force write failure")
            val incomplete = repo.stage().apply { writeText("incomplete") }
            rejects { repo.commit(incomplete, "photo", "image/jpeg", "failed") }
            check(!incomplete.exists() && repo.list().size == 1)
            blocked.deleteRecursively()
            rejects { repo.import(ByteArrayInputStream(byteArrayOf(1, 2)), "audio/wav", "bad") { false } }
            rejects { repo.import(ByteArrayInputStream(byteArrayOf(1, 2)), "audio/wav", "cancel") { true } }
            val tooLarge = object : InputStream() {
                var sent = 0L
                override fun read(): Int = 0
                override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                    if (sent > LocalMediaRepository.MAX_BYTES) return -1
                    sent += length
                    return length
                }
            }
            rejects { repo.import(tooLarge, "audio/wav", "oversize") { false } }
            check(repo.file(photo).parentFile!!.listFiles()!!.none { it.extension == "part" })
            val audio = repo.import(targetContext.assets.open("media/tone.wav"), "audio/wav", "tone") { false }
            val video = repo.import(targetContext.assets.open("media/motion.mp4"), "video/mp4", "motion") { false }
            check(repo.file(audio).isFile && repo.file(video).isFile && repo.list().size == 3)
            repo.file(photo).delete()
            rejects { repo.image(photo, 100, 100) }
            check(repo.list().size == 3)
            val index = File(repo.file(audio).parentFile, "index.json")
            index.writeText("not JSON")
            rejects { repo.list() }
            val extra = repo.stage().apply { writeText("new") }
            rejects { repo.commit(extra, "photo", "image/jpeg", "preserve corrupt index") }
            check(index.readText() == "not JSON" && repo.file(audio).isFile)
            rejects { mediaHttps("http://example.test/media.mp4") }
            rejects { mediaHttps("https://user:password@example.test/media.mp4") }
            rejects { mediaHttps("https:///missing") }
            check(mediaHttps("https://example.test/a.mp4").scheme == "https")
        } finally { root.deleteRecursively() }
    }

    private fun views(root: View): List<View> = listOf(root) + if (root is ViewGroup)
        (0 until root.childCount).flatMap { views(root.getChildAt(it)) } else emptyList()
    private fun click(activity: MediaActivity, label: Int) = runOnMainSync {
        val button = views(activity.window.decorView).filterIsInstance<Button>()
            .first { it.text == targetContext.getString(label) }
        check(button.isEnabled) { "Disabled: ${button.text}" }
        button.performClick()
    }
    private fun awaitState(activity: MediaActivity, state: MediaPlaybackState) = await {
        var matches = false
        runOnMainSync { matches = activity.playbackState == state }
        matches
    }
    private fun await(condition: () -> Boolean) {
        val deadline = SystemClock.elapsedRealtime() + 15000
        while (!condition()) {
            check(SystemClock.elapsedRealtime() < deadline) { "Timed out" }
            SystemClock.sleep(50)
        }
    }
    private fun player(activity: MediaActivity) = activity.javaClass.getDeclaredField("player").let {
        it.isAccessible = true; it.get(activity) as ExoPlayer?
    }

    private fun playerChecks() {
        MediaSession.key = "instrumentation"
        val context = MediaContext("demo://trainer_workspace", 1, "exercise", System.currentTimeMillis())
        val repository = LocalMediaRepository(File(targetContext.noBackupFilesDir, "materials"), context)
        var activity = startActivitySync(Intent(targetContext, MediaActivity::class.java)
            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("session", "instrumentation")
            .putExtra("context", context.json().toString())) as MediaActivity
        try {
            click(activity, R.string.media_photos)
            await {
                var empty = false
                runOnMainSync { empty = views(activity.window.decorView).filterIsInstance<TextView>()
                    .any { it.text == targetContext.getString(R.string.media_empty) } }
                empty
            }
            click(activity, R.string.media_back)
            val photos = (1..2).map {
                val staged = repository.stage()
                val bitmap = Bitmap.createBitmap(20, 30, Bitmap.Config.ARGB_8888)
                staged.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 80, it) }
                bitmap.recycle()
                repository.commit(staged, "photo", "image/jpeg", "Photo $it")
            }
            click(activity, R.string.media_photos)
            await {
                var ready = false
                runOnMainSync { ready = views(activity.window.decorView).filterIsInstance<Button>()
                    .any { it.text == targetContext.getString(R.string.media_next) && it.isEnabled } }
                ready
            }
            click(activity, R.string.media_next)
            await {
                var ready = false
                runOnMainSync { ready = views(activity.window.decorView).filterIsInstance<TextView>()
                    .any { it.text == targetContext.getString(R.string.media_counter, 2, 2) } }
                ready
            }
            click(activity, R.string.media_back)
            repository.file(photos.last()).delete()
            click(activity, R.string.media_photos)
            await {
                var ready = false
                runOnMainSync { ready = views(activity.window.decorView).filterIsInstance<TextView>()
                    .any { it.text == targetContext.getString(R.string.media_counter, 1, 1) } }
                ready
            }
            runOnMainSync {
                views(activity.window.decorView).filterIsInstance<Button>()
                    .filter { it.text in listOf(targetContext.getString(R.string.media_previous), targetContext.getString(R.string.media_next)) }
                    .forEach { check(!it.isEnabled) }
            }
            click(activity, R.string.media_back)
            click(activity, R.string.media_player)
            awaitState(activity, MediaPlaybackState.IDLE)
            click(activity, R.string.media_demo_audio)
            awaitState(activity, MediaPlaybackState.PAUSED)
            click(activity, R.string.media_start)
            awaitState(activity, MediaPlaybackState.PLAYING)
            SystemClock.sleep(250)
            click(activity, R.string.media_pause)
            awaitState(activity, MediaPlaybackState.PAUSED)
            var at = 0L
            runOnMainSync { at = player(activity)!!.currentPosition }
            check(at > 0)
            SystemClock.sleep(150)
            runOnMainSync { check(player(activity)!!.currentPosition == at) }
            click(activity, R.string.media_resume)
            awaitState(activity, MediaPlaybackState.PLAYING)
            click(activity, R.string.media_stop)
            awaitState(activity, MediaPlaybackState.STOPPED)
            runOnMainSync { check(player(activity)!!.currentPosition == 0L) }
            click(activity, R.string.media_start)
            awaitState(activity, MediaPlaybackState.PLAYING)
            val old = activity
            runOnMainSync { activity.recreate() }
            await { MediaSession.activity?.get()?.let { it !== old } == true }
            activity = MediaSession.activity!!.get()!!
            awaitState(activity, MediaPlaybackState.PAUSED)
            runOnMainSync { check(player(old) == null && !player(activity)!!.playWhenReady) }
            click(activity, R.string.media_demo_video)
            awaitState(activity, MediaPlaybackState.PAUSED)
            runOnMainSync {
                views(activity.window.decorView).filterIsInstance<CheckBox>().single().isChecked = true
            }
            click(activity, R.string.media_start)
            awaitState(activity, MediaPlaybackState.PLAYING)
            SystemClock.sleep(4500)
            awaitState(activity, MediaPlaybackState.PLAYING)
            runOnMainSync {
                views(activity.window.decorView).filterIsInstance<CheckBox>().single().isChecked = false
            }
            awaitState(activity, MediaPlaybackState.ENDED)
            runOnMainSync { views(activity.window.decorView).filterIsInstance<EditText>().single()
                .setText("https://127.0.0.1:1/missing.mp4") }
            click(activity, R.string.media_url_open)
            awaitState(activity, MediaPlaybackState.ERROR)
            click(activity, R.string.media_back)
            runOnMainSync { check(player(activity) == null) }
            MediaSession.key = null
            runOnMainSync { activity.recreate() }
            await { activity.isDestroyed }
        } finally {
            runOnMainSync { activity.finish() }
            MediaSession.key = null
            repository.stage().parentFile!!.deleteRecursively()
        }
    }
}
