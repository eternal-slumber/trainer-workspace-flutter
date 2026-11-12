package com.example.tr_workspace

import android.content.Context
import android.graphics.Color
import android.os.SystemClock
import android.view.GestureDetector
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import kotlin.math.abs
import kotlin.math.max

class GestureTouchViewFactory(private val messenger: BinaryMessenger) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        GestureTouchView(context, messenger, viewId, args as? Map<*, *>)
}

class GestureTouchView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    args: Map<*, *>?,
) : View(context), PlatformView {
    companion object {
        fun configuration(context: Context): Map<String, Double> {
            val config = ViewConfiguration.get(context)
            val density = context.resources.displayMetrics.density
            return mapOf(
                "distance" to max(48.0, config.scaledTouchSlop * 2.0 / density),
                "velocity" to max(50.0, config.scaledMinimumFlingVelocity.toDouble() / density),
                "maxVelocity" to config.scaledMaximumFlingVelocity.toDouble() / density,
            )
        }
    }

    private val channel = MethodChannel(messenger, "trainer_workspace/gestures/$viewId")
    private val density = context.resources.displayMetrics.density
    private val thresholds = configuration(context)
    private var flingOnly = args?.get("mode") == "fling"
    private var generation = (args?.get("generation") as? Number)?.toInt() ?: 0
    private var disposed = false
    private var waitingForDown = true
    private var lastMoveAt: Long? = null

    // The selective listener implements only the callbacks needed for fling.
    private inner class FlingListener : GestureDetector.SimpleOnGestureListener() {
        override fun onDown(e: MotionEvent): Boolean = true
        override fun onFling(e1: MotionEvent?, e2: MotionEvent, vx: Float, vy: Float): Boolean {
            fling(e1, e2, vx, vy)
            return true
        }
    }

    private inner class FullListener : GestureDetector.OnGestureListener,
        GestureDetector.OnDoubleTapListener {
        override fun onDown(e: MotionEvent): Boolean { emit("onDown", e); return true }
        override fun onShowPress(e: MotionEvent) { emit("onShowPress", e) }
        override fun onSingleTapUp(e: MotionEvent): Boolean {
            emit("onSingleTapUp", e)
            performClick()
            return true
        }
        override fun onScroll(e1: MotionEvent?, e2: MotionEvent, dx: Float, dy: Float): Boolean {
            emit("onScroll", e2, displacement(e1, e2), moving = true)
            return true
        }
        override fun onLongPress(e: MotionEvent) { emit("onLongPress", e); performLongClick() }
        override fun onFling(e1: MotionEvent?, e2: MotionEvent, vx: Float, vy: Float): Boolean {
            fling(e1, e2, vx, vy)
            return true
        }
        override fun onSingleTapConfirmed(e: MotionEvent): Boolean { emit("onSingleTapConfirmed", e); return true }
        override fun onDoubleTap(e: MotionEvent): Boolean { emit("onDoubleTap", e); return true }
        override fun onDoubleTapEvent(e: MotionEvent): Boolean {
            emit("onDoubleTapEvent", e, moving = e.actionMasked == MotionEvent.ACTION_MOVE)
            return true
        }
    }

    private fun newDetector(): GestureDetector = if (flingOnly) {
        GestureDetector(context, FlingListener()).apply { setIsLongpressEnabled(false) }
    } else {
        val listener = FullListener()
        GestureDetector(context, listener).apply { setOnDoubleTapListener(listener) }
    }
    private var detector = newDetector()

    init {
        setBackgroundColor(Color.rgb(251, 234, 228))
        isClickable = true
        describeMode()
        channel.setMethodCallHandler { call, result ->
            val values = call.arguments as? Map<*, *>
            val mode = values?.get("mode")
            val version = (values?.get("generation") as? Number)?.toInt()
            if (call.method == "setMode" && (mode == "all" || mode == "fling") && version != null) {
                if (version >= generation) {
                    cancelDetector()
                    generation = version
                    flingOnly = mode == "fling"
                    lastMoveAt = null
                    detector = newDetector()
                    waitingForDown = true
                    describeMode()
                }
                result.success(null)
            } else result.notImplemented()
        }
    }

    private fun describeMode() {
        isLongClickable = !flingOnly
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        contentDescription = if (flingOnly) "Область жестов. Быстро проведите пальцем. В журнале только fling."
            else "Область жестов. Коснитесь, удерживайте, прокрутите или быстро проведите пальцем."
    }

    private fun displacement(first: MotionEvent?, last: MotionEvent): Map<String, Double> =
        if (first == null) emptyMap() else mapOf(
            "dx" to (last.x - first.x).toDouble() / density,
            "dy" to (last.y - first.y).toDouble() / density,
        )

    private fun fling(first: MotionEvent?, last: MotionEvent, vx: Float, vy: Float) {
        val delta = displacement(first, last)
        val dx = delta["dx"]
        val dy = delta["dy"]
        val velocity = vx.toDouble() / density
        val horizontal = dx != null && dy != null && abs(dx) >= thresholds.getValue("distance") &&
            abs(dx) > abs(dy) && abs(velocity) >= thresholds.getValue("velocity") && dx * velocity > 0
        emit("onFling", last, delta + mapOf(
            "vx" to velocity, "vy" to vy.toDouble() / density,
            "direction" to if (horizontal) (if (dx!! < 0) "next" else "previous") else "none",
        ))
    }

    private fun emit(name: String, event: MotionEvent, extra: Map<String, Any> = emptyMap(), moving: Boolean = false) {
        if (disposed) return
        val now = SystemClock.uptimeMillis()
        if (moving && lastMoveAt?.let { now - it < 100 } == true) return
        if (moving) lastMoveAt = now
        val phase = when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> "down"
            MotionEvent.ACTION_MOVE -> "move"
            MotionEvent.ACTION_UP -> "up"
            MotionEvent.ACTION_CANCEL -> "cancel"
            else -> "other"
        }
        channel.invokeMethod("event", mapOf(
            "name" to name, "time" to System.currentTimeMillis(), "phase" to phase, "generation" to generation,
            "x" to event.x.toDouble() / density, "y" to event.y.toDouble() / density,
        ) + extra)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (disposed) return false
        if (event.actionMasked == MotionEvent.ACTION_DOWN) { waitingForDown = false; lastMoveAt = null }
        if (waitingForDown) return true
        val handled = detector.onTouchEvent(event)
        return handled || super.onTouchEvent(event)
    }

    override fun performClick(): Boolean { super.performClick(); return true }
    override fun performLongClick(): Boolean { super.performLongClick(); return true }
    override fun getView(): View = this

    private fun cancelDetector() {
        val now = SystemClock.uptimeMillis()
        val cancel = MotionEvent.obtain(now, now, MotionEvent.ACTION_CANCEL, 0f, 0f, 0)
        detector.onTouchEvent(cancel)
        cancel.recycle()
    }

    override fun dispose() {
        disposed = true
        channel.setMethodCallHandler(null)
        cancelDetector()
    }
}
