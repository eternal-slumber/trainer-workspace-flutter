package com.example.tr_workspace

import android.Manifest
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.View
import android.webkit.*
import android.widget.*
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.webkit.WebViewAssetLoader
import com.androidplot.pie.PieChart
import com.androidplot.pie.PieRenderer
import com.androidplot.pie.Segment
import com.androidplot.pie.SegmentFormatter
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.lang.ref.WeakReference
import java.time.Instant
import java.util.concurrent.Executors

class LocalToolsActivity : ComponentActivity(), LocationListener {
    var sessionKey: String? = null
        private set
    private lateinit var owner: LocalOwner
    private lateinit var data: JSONObject
    private lateinit var body: LinearLayout
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var web: WebView? = null
    private var manager: LocationManager? = null
    private var watching = false
    private var point: Location? = null
    private var saved: Map<String, Any?>? = null
    private var locationState: TextView? = null
    private var measurement: TextView? = null
    private var savedText: TextView? = null
    private var savePoint: Button? = null
    private var mapButton: Button? = null
    private var start: Button? = null
    private var stop: Button? = null
    private var fresh = false
    private val timeout = Runnable {
        stopLocations()
        locationState?.setText(R.string.local_no_fix)
    }
    private val permissions = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        if (granted(Manifest.permission.ACCESS_COARSE_LOCATION)) startLocations()
        else locationState?.setText(R.string.local_denied)
    }
    private fun valid() = sessionKey != null && sessionKey == MediaSession.key && !isFinishing && !isDestroyed
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
    private fun text(id: Int) = TextView(this).apply { setText(id); textSize = 16f; body.addView(this) }
    private fun button(id: Int, action: () -> Unit) = Button(this).apply {
        setText(id); setOnClickListener { action() }; body.addView(this)
    }
    private fun message(id: Int) = Toast.makeText(this, id, Toast.LENGTH_LONG).show()
    private fun granted(permission: String) = ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED
    private fun work(action: () -> Unit) = io.execute {
        try { action() } catch (_: Exception) { runOnUiThread { if (valid()) message(R.string.local_storage_error) } }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        sessionKey = intent.getStringExtra("session")
        if (!valid()) { finish(); return }
        try {
            data = JSONObject(intent.getStringExtra("data")!!)
            owner = LocalOwner.authorized(data.keys().asSequence().associateWith { data.get(it) })
        } catch (_: Exception) { finish(); return }
        LocalToolsChannel.activity = WeakReference(this)
        body = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(16), dp(8), dp(16), dp(16)) }
        val scroll = ScrollView(this).apply { addView(body); isFillViewport = true }
        ViewCompat.setOnApplyWindowInsetsListener(scroll) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom); insets
        }
        setContentView(scroll)
        button(R.string.media_back) { finish() }
        if (owner.server.startsWith("demo:")) text(R.string.media_demo)
        try {
            when (intent.getStringExtra("screen")) {
                "location" -> locationScreen()
                "pie" -> pieScreen()
                "sqlite" -> sqliteScreen()
                "html" -> webScreen(state)
                else -> finish()
            }
        } catch (_: Exception) { message(R.string.local_screen_error); finish() }
    }

    private fun locationScreen() {
        require(data.getLong("training_id") > 0)
        text(R.string.local_location).textSize = 24f
        text(R.string.local_device_hint)
        TextView(this).apply { text = data.getString("location"); textSize = 18f; body.addView(this) }
        text(R.string.media_local)
        locationState = text(R.string.local_not_requested)
        locationState?.setText(when {
            granted(Manifest.permission.ACCESS_FINE_LOCATION) -> R.string.local_precise
            granted(Manifest.permission.ACCESS_COARSE_LOCATION) -> R.string.local_approximate
            getPreferences(MODE_PRIVATE).getBoolean("locationAsked", false) -> R.string.local_denied
            else -> R.string.local_not_requested
        })
        measurement = text(R.string.local_waiting).apply { text = "" }
        start = button(R.string.local_start) {
            if (granted(Manifest.permission.ACCESS_COARSE_LOCATION)) startLocations()
            else {
                getPreferences(MODE_PRIVATE).edit().putBoolean("locationAsked", true).apply()
                permissions.launch(arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION))
            }
        }
        stop = button(R.string.local_stop) { stopLocations(); locationState?.setText(R.string.local_stopped) }.apply { isEnabled = false }
        savePoint = button(R.string.local_save_point) {
            val value = point?.let { Location(it) } ?: return@button
            if (!fresh || !validPoint(value)) return@button
            work {
                val db = WorkspaceDatabase.get(this)
                db.saveLocation(owner, data.getLong("training_id"), value.latitude, value.longitude,
                    if (value.hasAccuracy()) value.accuracy.toDouble() else null, Instant.ofEpochMilli(value.time).toString())
                val stored = db.location(owner, data.getLong("training_id"))
                runOnUiThread { if (valid()) { saved = stored; updateSaved(); message(R.string.local_saved) } }
            }
        }.apply { isEnabled = false }
        savedText = text(R.string.local_saved_point).apply { text = "" }
        mapButton = button(R.string.local_maps) {
            val value = saved ?: return@button
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse("geo:${value["latitude"]},${value["longitude"]}?q=${value["latitude"]},${value["longitude"]}"))
            try {
                if (intent.resolveActivity(packageManager) == null) message(R.string.local_maps_missing) else startActivity(intent)
            } catch (_: Exception) { message(R.string.local_maps_missing) }
        }.apply { isEnabled = false }
        button(R.string.media_settings) { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))) }
        work {
            val stored = WorkspaceDatabase.get(this).location(owner, data.getLong("training_id"))
            runOnUiThread { if (valid()) { saved = stored; updateSaved() } }
        }
    }
    private fun updateSaved() {
        savedText?.text = saved?.let { getString(R.string.local_measurement,
            getString(R.string.local_saved_point), "${it["latitude"]}", "${it["longitude"]}",
            "${it["accuracy_m"] ?: "—"}", "${it["measured_at"]}", getString(R.string.media_local)) } ?: ""
        mapButton?.isEnabled = saved != null
    }
    private fun startLocations() {
        stopLocations()
        fresh = false; savePoint?.isEnabled = false
        point?.let { showMeasurement(it, getString(R.string.local_old)) }
        val fine = granted(Manifest.permission.ACCESS_FINE_LOCATION)
        val precision = getString(if (fine) R.string.local_precise else R.string.local_approximate)
        try {
            manager = getSystemService(LOCATION_SERVICE) as LocationManager
            val sources = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER).filter {
                (fine || it == LocationManager.NETWORK_PROVIDER) && manager!!.allProviders.contains(it) && manager!!.isProviderEnabled(it)
            }
            if (sources.isEmpty()) { locationState?.text = "$precision\n${getString(R.string.local_providers_off)}"; return }
            watching = true; start?.isEnabled = false; stop?.isEnabled = true
            locationState?.text = "$precision\n${getString(R.string.local_waiting)}"
            for (source in sources) {
                manager!!.getLastKnownLocation(source)?.takeIf(::validPoint)?.let {
                    point = it
                    showMeasurement(it, getString(R.string.local_old))
                }
                manager!!.requestLocationUpdates(source, 5000L, 5f, this, Looper.getMainLooper())
            }
            main.postDelayed(timeout, 30000)
        } catch (_: Exception) { stopLocations(); locationState?.setText(R.string.local_source_error) }
    }
    override fun onLocationChanged(location: Location) {
        if (!watching || !valid() || !validPoint(location)) return
        val age = (SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos) / 1000000
        if (age !in 0..30000) { if (!fresh) showMeasurement(location, getString(R.string.local_old)); return }
        point = Location(location); fresh = true; savePoint?.isEnabled = true
        main.removeCallbacks(timeout)
        val precision = getString(if (granted(Manifest.permission.ACCESS_FINE_LOCATION)) R.string.local_precise else R.string.local_approximate)
        locationState?.text = "$precision\n${getString(R.string.local_fresh)}"
        showMeasurement(location, getString(R.string.local_fresh))
    }
    private fun showMeasurement(location: Location, label: String) {
        measurement?.text = getString(R.string.local_measurement, label, "${location.latitude}", "${location.longitude}",
            "${if (location.hasAccuracy()) location.accuracy else "—"}", "${Instant.ofEpochMilli(location.time)}", location.provider ?: "—")
    }
    override fun onProviderDisabled(provider: String) {
        if (watching) {
            val enabled = manager?.getProviders(true).orEmpty()
            val remaining = LocationManager.NETWORK_PROVIDER in enabled ||
                granted(Manifest.permission.ACCESS_FINE_LOCATION) && LocationManager.GPS_PROVIDER in enabled
            if (!remaining) { stopLocations(); locationState?.setText(R.string.local_providers_off) }
        }
    }
    override fun onProviderEnabled(provider: String) {}
    @Deprecated("Platform callback")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
    private fun stopLocations() {
        main.removeCallbacks(timeout)
        try { manager?.removeUpdates(this) } catch (_: SecurityException) { locationState?.setText(R.string.local_denied) }
        watching = false; start?.isEnabled = true; stop?.isEnabled = false
    }

    private fun pieScreen() {
        val title = data.getString("title")
        TextView(this).apply { text = title; textSize = 24f; body.addView(this) }
        val categories = data.getJSONArray("categories")
        val chart = PieChart(this, title).apply {
            setBackgroundColor(android.graphics.Color.DKGRAY)
            contentDescription = title
        }
        var total = 0.0
        for (i in 0 until categories.length()) {
            val category = categories.getJSONObject(i)
            val value = category.getDouble("value")
            require(value.isFinite() && value >= 0)
            total += value
            val label = category.getString("label")
            if (value > 0) {
                val color = category.getLong("color").toInt()
                val formatter = SegmentFormatter(color)
                formatter.labelPaint.color = if (android.graphics.Color.luminance(color) > 0.179f)
                    android.graphics.Color.BLACK else android.graphics.Color.WHITE
                formatter.outerEdgePaint.color = android.graphics.Color.BLACK
                formatter.outerEdgePaint.strokeWidth = dp(2).toFloat()
                chart.addSegment(Segment(label, value), formatter)
            }
            TextView(this).apply { text = "$label: ${value.toInt()}"; textSize = 18f; body.addView(this) }
        }
        if (total > 0) {
            chart.getRenderer(PieRenderer::class.java).setDonutSize(0f, PieRenderer.DonutMode.PERCENT)
            body.addView(chart, LinearLayout.LayoutParams(-1, dp(340))); chart.redraw()
        }
        else text(R.string.local_chart_empty)
    }

    private fun sqliteScreen() {
        text(R.string.local_sqlite).textSize = 24f
        val one = EditText(this).apply { hint = getString(R.string.local_field_one); body.addView(this) }
        val two = EditText(this).apply { hint = getString(R.string.local_field_two); body.addView(this) }
        val output = text(R.string.local_empty)
        fun showRows() = work {
            val rows = WorkspaceDatabase.get(this).samples()
            runOnUiThread { if (valid()) output.text = if (rows.isEmpty()) getString(R.string.local_empty)
                else rows.joinToString("\n") { "${it["_id"]}: ${it["field_one"]} · ${it["field_two"]}" } }
        }
        button(R.string.local_add) {
            val first = one.text.toString().trim(); val second = two.text.toString().trim()
            if (first.length !in 1..255 || second.length !in 1..255) { message(R.string.local_fields_error); return@button }
            work { WorkspaceDatabase.get(this).addSample(first, second); runOnUiThread { if (valid()) { message(R.string.local_saved); showRows() } } }
        }
        button(R.string.local_show) { showRows() }
        button(R.string.local_clear) {
            AlertDialog.Builder(this).setMessage(R.string.local_clear_question)
                .setNegativeButton(R.string.local_cancel, null)
                .setPositiveButton(R.string.local_clear) { _, _ -> work {
                    WorkspaceDatabase.get(this).clearSamples(); runOnUiThread { if (valid()) showRows() }
                } }.show()
        }
    }

    @android.annotation.SuppressLint("SetJavaScriptEnabled")
    private fun webScreen(state: Bundle?) {
        val loader = WebViewAssetLoader.Builder().addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(this)).build()
        val view = WebView(this)
        web = view
        view.settings.apply {
            javaScriptEnabled = true; domStorageEnabled = true
            allowFileAccess = false; allowContentAccess = false
            setSupportZoom(true); builtInZoomControls = true; displayZoomControls = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
        }
        view.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse =
                loader.shouldInterceptRequest(request.url) ?: WebResourceResponse("text/plain", "utf-8", 403, "Blocked", emptyMap(), ByteArrayInputStream(byteArrayOf()))
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (request.url.toString().startsWith("https://appassets.androidplatform.net/assets/lab8/")) return false
                if (request.isForMainFrame && request.url.scheme in setOf("https", "http")) {
                    try { startActivity(Intent(Intent.ACTION_VIEW, request.url)) } catch (_: Exception) { message(R.string.local_web_error) }
                }
                return true
            }
            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                (view.parent as? android.view.ViewGroup)?.removeView(view); view.destroy(); web = null
                text(R.string.local_web_error); return true
            }
        }
        body.addView(view, LinearLayout.LayoutParams(-1, (resources.displayMetrics.heightPixels - dp(110)).coerceAtLeast(dp(300))))
        view.loadUrl("https://appassets.androidplatform.net/assets/lab8/index.html")
    }
    override fun onResume() {
        super.onResume()
        if (!valid()) { finish(); return }
        web?.onResume(); web?.resumeTimers(); web?.evaluateJavascript("window.workspaceVisibility?.(true)", null)
    }
    override fun onConfigurationChanged(configuration: android.content.res.Configuration) {
        super.onConfigurationChanged(configuration)
        web?.let { view ->
            view.layoutParams = view.layoutParams.apply {
                height = (resources.displayMetrics.heightPixels - dp(110)).coerceAtLeast(dp(300))
            }
        }
    }
    override fun onStop() {
        stopLocations()
        locationState?.setText(R.string.local_stopped)
        super.onStop()
    }
    override fun onPause() {
        stopLocations()
        web?.evaluateJavascript("window.workspaceVisibility?.(false)", null)
        web?.onPause(); web?.pauseTimers()
        super.onPause()
    }
    override fun onDestroy() {
        stopLocations()
        web?.let { (it.parent as? android.view.ViewGroup)?.removeView(it); it.destroy() }
        io.shutdown()
        if (LocalToolsChannel.activity?.get() === this) LocalToolsChannel.activity = null
        super.onDestroy()
    }
    companion object {
        fun validPoint(value: Location) = value.latitude.isFinite() && value.latitude in -90.0..90.0 &&
            value.longitude.isFinite() && value.longitude in -180.0..180.0 &&
            (!value.hasAccuracy() || value.accuracy.isFinite() && value.accuracy >= 0)
    }
}
