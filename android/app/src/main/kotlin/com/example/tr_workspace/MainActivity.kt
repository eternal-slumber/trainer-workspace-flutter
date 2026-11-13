package com.example.tr_workspace

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.widget.Toast
import android.content.Intent

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        LocalToolsChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "trainer_workspace/media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "session" -> {
                        MediaSession.key = call.arguments as? String
                        MediaSession.activity?.get()?.let {
                            if (it.sessionKey != MediaSession.key) it.finish()
                        }
                        LocalToolsChannel.activity?.get()?.let {
                            if (it.sessionKey != MediaSession.key) it.finish()
                        }
                        result.success(null)
                    }
                    "open" -> try {
                        val args = call.arguments as Map<*, *>
                        val context = MediaContext.from(args)
                        val session = args["session"] as String
                        require(session == MediaSession.key)
                        if (MediaSession.activity?.get()?.isFinishing != false) {
                            startActivity(Intent(this, MediaActivity::class.java)
                                .putExtra("context", context.json().toString())
                                .putExtra("session", session))
                        }
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("media", "Не удалось открыть материалы. Войдите снова.", null)
                    }
                    else -> result.notImplemented()
                }
            }
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "trainer_workspace/number_gestures", NumberGestureViewFactory(flutterEngine.dartExecutor.binaryMessenger)
        )
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "trainer_workspace/gesture_surface", GestureTouchViewFactory(flutterEngine.dartExecutor.binaryMessenger)
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "trainer_workspace/gestures/config")
            .setMethodCallHandler { call, result ->
                if (call.method == "get") result.success(GestureTouchView.configuration(this))
                else result.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "trainer_workspace/toast")
            .setMethodCallHandler { call, result ->
                if (call.method == "show" && call.arguments is String) {
                    Toast.makeText(this, call.arguments as String, Toast.LENGTH_SHORT).show()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
