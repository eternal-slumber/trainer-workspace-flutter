package com.example.tr_workspace

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.lang.ref.WeakReference
import java.util.concurrent.Executors

object LocalToolsChannel {
    var activity: WeakReference<LocalToolsActivity>? = null
    private val io = Executors.newSingleThreadExecutor()
    fun register(host: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "trainer_workspace/local").setMethodCallHandler { call, result ->
            try {
                val data = call.arguments as Map<*, *>
                val owner = LocalOwner.authorized(data)
                val session = data["session"] as String
                if (call.method == "open") {
                    val screen = data["screen"] as String
                    require(screen in setOf("location", "pie", "sqlite", "html"))
                    host.startActivity(Intent(host, LocalToolsActivity::class.java)
                        .putExtra("screen", screen).putExtra("session", session)
                        .putExtra("data", JSONObject(data).toString()))
                    result.success(null)
                } else io.execute {
                    try {
                        val db = WorkspaceDatabase.get(host)
                        val value: Any? = when (call.method) {
                            "draft.list" -> { db.recoverDrafts(owner); db.drafts(owner) }
                            "draft.get" -> { db.recoverDrafts(owner); db.draft(owner, (data["training_plan_id"] as Number).toLong()) }
                            "draft.save" -> db.saveDraft(owner, data)
                            "draft.delete" -> { db.deleteDraft(owner, (data["training_plan_id"] as Number).toLong()); null }
                            else -> throw IllegalArgumentException("method")
                        }
                        host.runOnUiThread {
                            if (session == MediaSession.key) result.success(value)
                            else result.error("session", "Сеанс изменился. Войдите снова.", null)
                        }
                    } catch (_: Exception) {
                        host.runOnUiThread { result.error("storage", "Не удалось прочитать или сохранить локальные данные.", null) }
                    }
                }
            } catch (_: Exception) { result.error("session", "Сеанс изменился. Войдите снова.", null) }
        }
    }
}
