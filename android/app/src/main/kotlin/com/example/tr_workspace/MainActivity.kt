package com.example.tr_workspace

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.widget.Toast

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
