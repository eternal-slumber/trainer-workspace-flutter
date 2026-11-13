package com.example.tr_workspace

import android.app.Instrumentation
import android.content.Intent
import android.content.pm.ActivityInfo
import android.database.sqlite.SQLiteDatabase
import android.location.Location
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.webkit.WebView
import com.androidplot.pie.PieChart
import com.androidplot.pie.PieRenderer
import org.json.JSONObject
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class WorkspaceChecks(private val runner: Instrumentation) {
    fun run() { database(); localScreens() }
    private fun database() {
        val file = File(runner.targetContext.cacheDir, "workspace-check-${System.nanoTime()}.db")
        val owner = LocalOwner("https://one.example/api/mobile/v1/", 7)
        val data = mapOf("training_plan_id" to 8L, "training_note_id" to null,
            "intensity" to "", "result" to "", "tags_json" to "[\"Кириллица\",\"O'Brien\"]",
            "note" to "Незавершённая заметка", "state" to "draft")
        try {
            SQLiteDatabase.openOrCreateDatabase(file, null).use { db ->
                db.execSQL("CREATE TABLE sample_records (_id INTEGER PRIMARY KEY AUTOINCREMENT, field_one TEXT NOT NULL, field_two TEXT NOT NULL)")
                db.execSQL("INSERT INTO sample_records(field_one,field_two) VALUES (?,?)", arrayOf("Старая запись", "O'Brien"))
                db.version = 1
            }
            WorkspaceDatabase(runner.targetContext, file.path).use { db ->
                check(db.samples().single()["field_one"] == "Старая запись")
                db.addSample("  Кириллица  ", "O'Brien")
                check(db.samples().last()["field_one"] == "Кириллица")
                check(runCatching { db.addSample(" ", "x") }.isFailure)
                val draft = db.saveDraft(owner, data)
                check(db.saveDraft(owner, data + ("note" to "Обновлено"))["local_id"] == draft["local_id"])
                db.saveLocation(owner, 9, 0.0, 0.0, null, "2026-11-13T14:00:00Z")
                check(db.location(owner, 9)!!["latitude"] == 0.0)
                check(runCatching { db.saveLocation(owner, 9, Double.NaN, 0.0, null, "bad") }.isFailure)
                check(db.drafts(owner.copy(user = 8)).isEmpty())
                check(db.drafts(owner.copy(server = "demo://trainer_workspace")).isEmpty())
                check(db.location(owner.copy(user = 8), 9) == null)
                db.clearSamples()
                check(db.samples().isEmpty() && db.drafts(owner).size == 1 && db.location(owner, 9) != null)
                db.saveDraft(owner, data + ("state" to "sending"))
            }
            WorkspaceDatabase(runner.targetContext, file.path).use { db ->
                check(db.draft(owner, 8)!!["state"] == "uncertain")
                check(db.draft(owner, 8)!!["tags_json"] == data["tags_json"])
                db.deleteDraft(owner.copy(user = 8), 8)
                check(db.drafts(owner).size == 1)
                db.deleteDraft(owner, 8)
                check(db.drafts(owner).isEmpty() && db.location(owner, 9) != null)
            }
            val zero = Location("gps").apply { latitude = 0.0; longitude = 0.0; accuracy = 0f }
            check(LocalToolsActivity.validPoint(zero))
            check(!LocalToolsActivity.validPoint(Location(zero).apply { latitude = Double.NaN }))
            check(!LocalToolsActivity.validPoint(Location(zero).apply { longitude = 181.0 }))
        } finally { SQLiteDatabase.deleteDatabase(file) }
    }
    private fun views(root: View): List<View> = listOf(root) + if (root is ViewGroup)
        (0 until root.childCount).flatMap { views(root.getChildAt(it)) } else emptyList()
    private fun open(screen: String, extra: JSONObject = JSONObject()): LocalToolsActivity {
        val session = "[\"demo://trainer_workspace\",1,1]"
        MediaSession.key = session
        val data = extra.put("session", session).put("server_key", "demo://trainer_workspace").put("user_id", 1)
        return runner.startActivitySync(Intent(runner.targetContext, LocalToolsActivity::class.java)
            .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK).putExtra("session", session)
            .putExtra("screen", screen).putExtra("data", data.toString())) as LocalToolsActivity
    }
    private fun javascript(activity: LocalToolsActivity, code: String): String {
        val done = CountDownLatch(1)
        var result = "null"
        runner.runOnMainSync {
            views(activity.window.decorView).filterIsInstance<WebView>().single().evaluateJavascript(code) {
                result = it; done.countDown()
            }
        }
        check(done.await(5, TimeUnit.SECONDS))
        return result
    }
    private fun await(condition: () -> Boolean) {
        val deadline = SystemClock.elapsedRealtime() + 15000
        while (!condition()) { check(SystemClock.elapsedRealtime() < deadline) { "Workspace screen timeout" }; SystemClock.sleep(100) }
    }
    private fun localScreens() {
        val pie = open("pie", JSONObject().put("title", "25/25/25/25").put("categories", org.json.JSONArray().apply {
            for ((index, label) in listOf("Bananas", "Kiwi", "Oranges", "Cream").withIndex())
                put(JSONObject().put("label", label).put("value", 25).put("color", listOf(0xffffd54f, 0xff70a94c, 0xffff8b35, 0xffffffff)[index]))
        }))
        runner.runOnMainSync {
            val chart = views(pie.window.decorView).filterIsInstance<PieChart>().single()
            check(chart.registry.seriesList.size == 4 && chart.registry.seriesList.all { it.value.toInt() == 25 })
            val cream = chart.registry.seriesList.single { it.title == "Cream" }
            check(chart.getFormatter(cream, PieRenderer::class.java).labelPaint.color == android.graphics.Color.BLACK)
            pie.finish()
        }
        for (value in listOf(0, 1, -1)) {
            val single = open("pie", JSONObject().put("title", "Boundary")
                .put("categories", org.json.JSONArray().put(JSONObject().put("label", "One").put("value", value).put("color", 0xffffffff))))
            runner.runOnMainSync {
                if (value < 0) check(single.isFinishing || single.isDestroyed)
                else check(views(single.window.decorView).filterIsInstance<PieChart>().size == if (value == 0) 0 else 1)
                single.finish()
            }
        }
        val html = open("html")
        try {
            await { javascript(html, "typeof window.workspaceVisibility") == "\"function\"" }
            check(javascript(html, "formatTime(new Date(2026,10,13,8,3,5))") == "\"08:03:05\"")
            runner.runOnMainSync { html.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT }
            await { javascript(html, "document.getElementById('mode').textContent") == "\"Тренировка\"" }
            runner.runOnMainSync { html.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE }
            await { javascript(html, "document.getElementById('mode').textContent") == "\"Отдых\"" }
            javascript(html, "document.getElementById('reset').click(); document.getElementById('toggle').click()")
            SystemClock.sleep(350)
            javascript(html, "document.getElementById('toggle').click()")
            val remaining = javascript(html, "document.getElementById('remaining').textContent")
            SystemClock.sleep(350)
            check(javascript(html, "document.getElementById('remaining').textContent") == remaining)
            check(javascript(html, "location.protocol") == "\"https:\"")
        } finally {
            runner.runOnMainSync { html.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED; html.finish() }
            MediaSession.key = null
        }
    }
}
