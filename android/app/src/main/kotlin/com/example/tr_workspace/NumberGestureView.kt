package com.example.tr_workspace

import android.content.Context
import android.gesture.Gesture
import android.gesture.GestureLibraries
import android.gesture.GestureOverlayView
import android.graphics.Color
import android.view.MotionEvent
import android.view.View
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class NumberGestureViewFactory(private val messenger: BinaryMessenger) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        NumberGestureView(context, messenger, viewId, ((args as? Map<*, *>)?.get("revision") as? Number)?.toInt() ?: 0)
}

class NumberGestureView(context: Context, messenger: BinaryMessenger, viewId: Int, private var revision: Int) :
    GestureOverlayView(context), PlatformView {
    private val channel = MethodChannel(messenger, "trainer_workspace/number_gestures/$viewId")
    private val names = (0..9).map { "digit_$it" }.toSet() + "submit"
    private var disposed = false
    private var lastGestureId = -1L
    private val library = try { GestureLibraries.fromRawResource(context, R.raw.gestures).takeIf { lib ->
        lib.load() && lib.gestureEntries.containsAll(names) && names.all { (lib.getGestures(it)?.size ?: 0) >= 3 }
    } } catch (_: Exception) { null }

    init {
        setBackgroundColor(Color.rgb(251, 234, 228))
        gestureColor = Color.rgb(245, 48, 3)
        uncertainGestureColor = Color.GRAY
        gestureStrokeType = GESTURE_STROKE_TYPE_SINGLE
        orientation = ORIENTATION_HORIZONTAL
        gestureStrokeAngleThreshold = 0f
        gestureStrokeSquarenessTreshold = 0f
        gestureStrokeLengthThreshold = 12f * resources.displayMetrics.density
        fadeOffset = 0L
        isFadeEnabled = false
        isEventsInterceptionEnabled = true
        isEnabled = library != null
        contentDescription = "Область рисования цифры. Один символ одним штрихом. S — принять."
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        addOnGesturePerformedListener { _, gesture -> recognize(gesture) }
        addOnGestureListener(object : OnGestureListener {
            override fun onGestureStarted(overlay: GestureOverlayView, event: MotionEvent) {}
            override fun onGesture(overlay: GestureOverlayView, event: MotionEvent) {}
            override fun onGestureEnded(overlay: GestureOverlayView, event: MotionEvent) {
                if (!isGesturing) gesture?.let { publish(it, null, 0.0) }
            }
            override fun onGestureCancelled(overlay: GestureOverlayView, event: MotionEvent) {}
        })
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "info" -> result.success(mapOf(
                    "ready" to (library != null),
                    "samples" to names.associateWith { library?.getGestures(it)?.size ?: 0 },
                ))
                "clear" -> {
                    val next = (call.arguments as? Number)?.toInt()
                    if (next == null) result.error("invalid_revision", "Некорректная версия холста", null)
                    else {
                        if (next >= revision) { resetCanvas(); revision = next }
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun recognize(gesture: Gesture) {
        if (disposed || gesture.id <= lastGestureId) return
        val best = library?.recognize(gesture)?.firstOrNull()
        val valid = best != null && best.name in names && best.score.isFinite() && best.score > 0
        publish(gesture, if (valid) best!!.name else null, if (valid) best!!.score else 0.0)
        clear(false)
    }

    private fun publish(gesture: Gesture, name: String?, score: Double) {
        if (disposed || gesture.id <= lastGestureId) return
        lastGestureId = gesture.id
        channel.invokeMethod("prediction", mapOf("id" to gesture.id, "name" to name, "score" to score, "revision" to revision))
    }

    private fun resetCanvas() {
        // Android cancelGesture dereferences the current gesture even before the first stroke.
        if (gesture != null) cancelGesture()
        clear(false)
        cancelClearAnimation()
    }

    override fun onSizeChanged(width: Int, height: Int, oldWidth: Int, oldHeight: Int) {
        super.onSizeChanged(width, height, oldWidth, oldHeight)
        if (oldWidth > 0 && oldHeight > 0 && (oldWidth != width || oldHeight != height)) {
            resetCanvas()
            if (!disposed) channel.invokeMethod("canvasReset", null)
        }
    }
    override fun getView(): View = this
    override fun dispose() {
        disposed = true
        resetCanvas()
        removeAllOnGesturePerformedListeners()
        removeAllOnGestureListeners()
        channel.setMethodCallHandler(null)
    }
}
