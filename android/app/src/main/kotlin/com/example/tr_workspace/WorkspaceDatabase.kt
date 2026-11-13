package com.example.tr_workspace

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import org.json.JSONArray
import java.io.File
import java.time.Instant

data class LocalOwner(val server: String, val user: Long) {
    init { require(server.isNotBlank() && user > 0) }
    val args get() = arrayOf(server, user.toString())
    fun values() = ContentValues().apply { put("server_key", server); put("user_id", user) }
    companion object {
        fun authorized(args: Map<*, *>): LocalOwner {
            val session = args["session"] as? String
            require(session != null && session == MediaSession.key)
            val key = JSONArray(session)
            val owner = LocalOwner(args["server_key"] as String, (args["user_id"] as Number).toLong())
            require(key.getString(0) == owner.server && key.getLong(1) == owner.user)
            return owner
        }
    }
}

class WorkspaceDatabase(context: Context, path: String = File(context.noBackupFilesDir, "workspace.db").path) :
    SQLiteOpenHelper(context, path, null, 2) {
    override fun onCreate(db: SQLiteDatabase) = createTables(db)
    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        createTables(db)
        db.rawQuery("PRAGMA table_info(note_drafts)", null).use { cursor ->
            var hasBase = false
            while (cursor.moveToNext()) if (cursor.getString(1) == "base_note_json") hasBase = true
            if (!hasBase) db.execSQL("ALTER TABLE note_drafts ADD COLUMN base_note_json TEXT")
        }
    }
    override fun onOpen(db: SQLiteDatabase) {
        super.onOpen(db)
        db.execSQL("UPDATE note_drafts SET state='uncertain', last_error=? WHERE state='sending'",
            arrayOf("Отправка прервалась. Перед повтором нужно проверить план на сервере."))
    }
    private fun createTables(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE IF NOT EXISTS sample_records (_id INTEGER PRIMARY KEY AUTOINCREMENT, field_one TEXT NOT NULL, field_two TEXT NOT NULL)")
        db.execSQL("""CREATE TABLE IF NOT EXISTS note_drafts (
            local_id INTEGER PRIMARY KEY AUTOINCREMENT, server_key TEXT NOT NULL, user_id INTEGER NOT NULL,
            training_plan_id INTEGER NOT NULL, training_note_id INTEGER, intensity TEXT NOT NULL,
            result TEXT NOT NULL, tags_json TEXT NOT NULL, note TEXT NOT NULL, state TEXT NOT NULL,
            last_error TEXT, updated_at TEXT NOT NULL, base_note_json TEXT,
            UNIQUE(server_key,user_id,training_plan_id))""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS training_locations (
            server_key TEXT NOT NULL, user_id INTEGER NOT NULL, scheduled_training_id INTEGER NOT NULL,
            latitude REAL NOT NULL, longitude REAL NOT NULL, accuracy_m REAL, measured_at TEXT NOT NULL,
            updated_at TEXT NOT NULL, UNIQUE(server_key,user_id,scheduled_training_id))""")
    }
    private fun rows(table: String, selection: String? = null, args: Array<String>? = null,
                     order: String): List<Map<String, Any?>> = readableDatabase.query(table, null,
        selection, args, null, null, order).use { cursor ->
        buildList {
            while (cursor.moveToNext()) add(cursor.columnNames.mapIndexed { index, column ->
                column to when (cursor.getType(index)) {
                    android.database.Cursor.FIELD_TYPE_NULL -> null
                    android.database.Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(index)
                    android.database.Cursor.FIELD_TYPE_FLOAT -> cursor.getDouble(index)
                    else -> cursor.getString(index)
                }
            }.toMap())
        }
    }
    fun samples() = rows("sample_records", order = "_id")
    fun addSample(one: String, two: String) {
        require(one.trim().length in 1..255 && two.trim().length in 1..255)
        writableDatabase.insertOrThrow("sample_records", null, ContentValues().apply {
            put("field_one", one.trim()); put("field_two", two.trim())
        })
    }
    fun clearSamples() { writableDatabase.delete("sample_records", null, null) }
    fun drafts(owner: LocalOwner) = rows("note_drafts", "server_key=? AND user_id=?", owner.args,
        "updated_at DESC, local_id DESC")
    fun recoverDrafts(owner: LocalOwner) {
        writableDatabase.execSQL("UPDATE note_drafts SET state='uncertain', last_error=? WHERE server_key=? AND user_id=? AND state='sending'",
            arrayOf<Any>("Предыдущая отправка прервалась. Перед повтором проверьте план.", owner.server, owner.user))
    }
    fun draft(owner: LocalOwner, plan: Long) = drafts(owner).firstOrNull { it["training_plan_id"] == plan }
    fun saveDraft(owner: LocalOwner, data: Map<*, *>): Map<String, Any?> {
        val plan = (data["training_plan_id"] as Number).toLong()
        require(plan > 0)
        val note = data["note"] as String
        val tags = data["tags_json"] as String
        val tagArray = JSONArray(tags)
        require(note.length <= 20000 && tagArray.length() <= 20)
        for (i in 0 until tagArray.length()) require(tagArray.get(i) is String && tagArray.getString(i).length in 1..100)
        val state = data["state"] as? String ?: "draft"
        require(state in setOf("draft", "sending", "error", "uncertain"))
        val values = owner.values().apply {
            put("training_plan_id", plan)
            val noteId = data["training_note_id"] as? Number
            require(noteId == null || noteId.toLong() > 0)
            if (noteId == null) putNull("training_note_id") else put("training_note_id", noteId.toLong())
            for (key in listOf("intensity", "result")) {
                val value = data[key] as? String ?: ""
                require(value.length <= 100); put(key, value)
            }
            put("tags_json", tags); put("note", note); put("state", state)
            put("base_note_json", data["base_note_json"] as? String)
            put("last_error", data["last_error"] as? String)
            put("updated_at", Instant.now().toString())
        }
        val db = writableDatabase
        db.beginTransaction()
        try {
            if (db.update("note_drafts", values, "server_key=? AND user_id=? AND training_plan_id=?",
                    owner.args + plan.toString()) == 0) db.insertOrThrow("note_drafts", null, values)
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
        return draft(owner, plan)!!
    }
    fun deleteDraft(owner: LocalOwner, plan: Long) {
        writableDatabase.delete("note_drafts", "server_key=? AND user_id=? AND training_plan_id=?", owner.args + plan.toString())
    }
    fun location(owner: LocalOwner, training: Long) = rows("training_locations",
        "server_key=? AND user_id=? AND scheduled_training_id=?", owner.args + training.toString(), "updated_at").singleOrNull()
    fun saveLocation(owner: LocalOwner, training: Long, latitude: Double, longitude: Double,
                     accuracy: Double?, measured: String) {
        require(training > 0 && latitude.isFinite() && latitude in -90.0..90.0 &&
            longitude.isFinite() && longitude in -180.0..180.0 &&
            (accuracy == null || accuracy.isFinite() && accuracy >= 0))
        Instant.parse(measured)
        writableDatabase.insertWithOnConflict("training_locations", null, owner.values().apply {
            put("scheduled_training_id", training); put("latitude", latitude); put("longitude", longitude)
            if (accuracy == null) putNull("accuracy_m") else put("accuracy_m", accuracy)
            put("measured_at", measured); put("updated_at", Instant.now().toString())
        }, SQLiteDatabase.CONFLICT_REPLACE).also { check(it != -1L) }
    }
    companion object {
        @Volatile private var instance: WorkspaceDatabase? = null
        fun get(context: Context): WorkspaceDatabase = instance ?: synchronized(this) {
            instance ?: WorkspaceDatabase(context.applicationContext).also { instance = it }
        }
    }
}
