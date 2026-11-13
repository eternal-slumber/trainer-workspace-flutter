package com.example.tr_workspace

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import android.text.InputType
import android.view.View
import android.widget.*
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.PlayerView
import org.json.JSONObject
import java.io.File
import java.lang.ref.WeakReference
import java.net.URI
import java.util.concurrent.Executors

object MediaSession {
    @Volatile
    var key: String? = null
    var activity: WeakReference<MediaActivity>? = null
}

enum class MediaPlaybackState { IDLE, PREPARING, PLAYING, PAUSED, STOPPED, ENDED, ERROR }

fun mediaHttps(value: String): Uri {
    val uri = URI(value.trim())
    require(uri.scheme == "https" && !uri.host.isNullOrBlank() && uri.rawUserInfo == null)
    return Uri.parse(uri.toASCIIString())
}

class MediaActivity : ComponentActivity() {
    var sessionKey: String? = null
        private set
    private lateinit var repository: LocalMediaRepository
    private lateinit var body: LinearLayout
    private var screen = "home"
    @Volatile private var generation = 0
    private val io = Executors.newSingleThreadExecutor()
    private var camera: ProcessCameraProvider? = null
    private var capture: ImageCapture? = null
    private var saving = false
    private var captureFile: File? = null
    private var bitmap: Bitmap? = null
    private var selectedPhoto: String? = null
    private var photoIndex = 0
    private var source: String? = null
    private var sourceName = ""
    private var position = 0L
    private var repeat = false
    private var urlText = ""
    private var player: ExoPlayer? = null
    var playbackState = MediaPlaybackState.IDLE
        private set
    private var status: TextView? = null
    private var start: Button? = null
    private var pause: Button? = null
    private var resume: Button? = null
    private var stop: Button? = null
    private var video: PlayerView? = null
    private var url: EditText? = null
    private var failure = ""

    private val permission = registerForActivityResult(ActivityResultContracts.RequestPermission()) {
        if (screen == "camera") show("camera")
    }
    private val picker = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null && screen == "player" && valid()) importMedia(uri)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        sessionKey = intent.getStringExtra("session")
        if (!valid()) { finish(); return }
        try {
            val context = MediaContext.from(JSONObject(intent.getStringExtra("context")!!))
            repository = LocalMediaRepository(File(noBackupFilesDir, "materials"), context)
        } catch (_: Exception) { finish(); return }
        MediaSession.activity = WeakReference(this)
        savedInstanceState?.let {
            screen = it.getString("screen", "home")
            selectedPhoto = it.getString("photo")
            photoIndex = it.getInt("photoIndex")
            source = it.getString("source")
            sourceName = it.getString("sourceName", "")
            position = it.getLong("position")
            repeat = it.getBoolean("repeat")
            urlText = it.getString("url", "")
            playbackState = if (source == null) MediaPlaybackState.IDLE
                else if (it.getBoolean("stopped")) MediaPlaybackState.STOPPED else MediaPlaybackState.PAUSED
        }
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (screen == "home") finish() else show("home")
            }
        })
        show(screen)
    }

    private fun valid() = sessionKey != null && sessionKey == MediaSession.key && !isFinishing && !isDestroyed
    private fun current(token: Int) = valid() && generation == token
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()
    private fun text(id: Int) = TextView(this).apply { setText(id); textSize = 16f; body.addView(this) }
    private fun button(id: Int, action: () -> Unit) = Button(this).apply {
        setText(id); setOnClickListener { action() }; body.addView(this)
    }
    private fun message(id: Int) = Toast.makeText(this, id, Toast.LENGTH_LONG).show()

    private fun show(next: String) {
        if (!valid()) { finish(); return }
        generation++
        releasePlayer()
        camera?.unbindAll()
        capture = null
        saving = false
        bitmap?.recycle()
        bitmap = null
        status = null; video = null; url = null
        start = null; pause = null; resume = null; stop = null
        screen = next
        body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(8), dp(16), dp(16))
        }
        val scroll = ScrollView(this).apply { addView(body); isFillViewport = true }
        ViewCompat.setOnApplyWindowInsetsListener(scroll) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            insets
        }
        setContentView(scroll)
        button(R.string.media_back) { if (screen == "home") finish() else show("home") }
        text(R.string.media_title).textSize = 24f
        text(R.string.media_local)
        if (repository.context.origin.startsWith("demo:")) text(R.string.media_demo)
        when (next) {
            "camera" -> cameraScreen()
            "gallery" -> galleryScreen()
            "player" -> playerScreen()
            else -> {
                button(R.string.media_camera) { show("camera") }
                button(R.string.media_photos) { show("gallery") }
                button(R.string.media_player) { show("player") }
            }
        }
    }

    private fun cameraScreen() {
        button(R.string.media_photos) { show("gallery") }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            text(R.string.media_permission)
            val asked = getPreferences(MODE_PRIVATE).getBoolean("cameraAsked", false)
            if (asked && !shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)) {
                button(R.string.media_settings) {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                }
            } else {
                button(R.string.media_grant) { askCamera() }
                if (!asked) askCamera()
            }
            return
        }
        val preview = PreviewView(this).apply {
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            contentDescription = getString(R.string.media_camera)
        }
        body.addView(preview, LinearLayout.LayoutParams(-1, dp(300)))
        val state = text(R.string.media_preparing)
        lateinit var shutter: Button
        shutter = button(R.string.media_capture) { takePhoto(state, shutter) }.apply { isEnabled = false }
        val token = generation
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            if (!current(token) || !lifecycle.currentState.isAtLeast(androidx.lifecycle.Lifecycle.State.RESUMED)) return@addListener
            try {
                camera = future.get()
                if (!camera!!.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA)) throw IllegalStateException("camera")
                val useCase = Preview.Builder().build().apply { surfaceProvider = preview.surfaceProvider }
                capture = ImageCapture.Builder().setTargetRotation(preview.display.rotation).build()
                camera!!.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, useCase, capture)
                state.text = ""
                shutter.isEnabled = true
            } catch (_: Exception) { state.setText(R.string.media_camera_error) }
        }, ContextCompat.getMainExecutor(this))
    }

    private fun askCamera() {
        getPreferences(MODE_PRIVATE).edit().putBoolean("cameraAsked", true).apply()
        permission.launch(Manifest.permission.CAMERA)
    }

    private fun takePhoto(state: TextView, shutter: Button) {
        val useCase = capture ?: return
        if (saving) return
        saving = true
        shutter.isEnabled = false
        state.setText(R.string.media_saving)
        val token = generation
        val staged = try { repository.stage() } catch (_: Exception) {
            saving = false; shutter.isEnabled = true; state.setText(R.string.media_storage_error); return
        }
        captureFile = staged
        try {
            useCase.takePicture(ImageCapture.OutputFileOptions.Builder(staged).build(), io,
                object : ImageCapture.OnImageSavedCallback {
                    override fun onImageSaved(output: ImageCapture.OutputFileResults) {
                        try {
                            if (!current(token)) return
                            val item = repository.commit(staged, "photo", "image/jpeg", "Photo")
                            runOnUiThread {
                                if (current(token)) {
                                    selectedPhoto = item.id
                                    saving = false
                                    shutter.isEnabled = true
                                    state.setText(R.string.media_saved)
                                }
                            }
                        } catch (_: Exception) { failed() }
                        finally { staged.delete() }
                    }
                    override fun onError(error: ImageCaptureException) { staged.delete(); failed() }
                    private fun failed() = runOnUiThread {
                        if (current(token)) { saving = false; shutter.isEnabled = true; state.setText(R.string.media_storage_error) }
                    }
                })
        } catch (_: Exception) {
            staged.delete(); saving = false; shutter.isEnabled = true; state.setText(R.string.media_camera_error)
        }
    }

    private fun galleryScreen() {
        val state = text(R.string.media_preparing)
        val image = ImageView(this).apply {
            scaleType = ImageView.ScaleType.FIT_CENTER
            contentDescription = getString(R.string.media_photo_description)
        }
        body.addView(image, LinearLayout.LayoutParams(-1, dp(340)))
        val previous = button(R.string.media_previous) {}.apply { isEnabled = false }
        val next = button(R.string.media_next) {}.apply { isEnabled = false }
        button(R.string.media_capture) { show("camera") }
        val token = generation
        io.execute {
            try {
                val all = repository.list().filter { it.kind == "photo" }
                val photos = all.filter { repository.file(it).isFile }
                val savedIndex = all.indexOfFirst { it.id == selectedPhoto }.takeIf { it >= 0 } ?: photoIndex
                val index = photos.indexOfFirst { it.id == selectedPhoto }.takeIf { it >= 0 }
                    ?: savedIndex.coerceIn(0, (photos.size - 1).coerceAtLeast(0))
                runOnUiThread {
                    if (!current(token)) return@runOnUiThread
                    if (photos.size != all.size) message(R.string.media_file_error)
                    if (photos.isEmpty()) { state.setText(R.string.media_empty); return@runOnUiThread }
                    photoIndex = index
                    selectedPhoto = photos[index].id
                    state.text = getString(R.string.media_counter, index + 1, photos.size)
                    previous.isEnabled = index > 0
                    next.isEnabled = index < photos.lastIndex
                    previous.setOnClickListener { selectedPhoto = photos[index - 1].id; show("gallery") }
                    next.setOnClickListener { selectedPhoto = photos[index + 1].id; show("gallery") }
                }
                if (photos.isNotEmpty() && current(token)) {
                    val decoded = repository.image(photos[index], resources.displayMetrics.widthPixels,
                        resources.displayMetrics.heightPixels)
                    runOnUiThread {
                        if (current(token)) { bitmap = decoded; image.setImageBitmap(decoded) }
                        else decoded.recycle()
                    }
                }
            } catch (_: Exception) {
                runOnUiThread { if (current(token)) state.setText(R.string.media_file_error) }
            }
        }
    }

    private fun playerScreen() {
        button(R.string.media_pick) { picker.launch(arrayOf("audio/*", "video/*")) }
        button(R.string.media_demo_audio) { choose("asset:///media/tone.wav", getString(R.string.media_demo_audio)) }
        button(R.string.media_demo_video) { choose("asset:///media/motion.mp4", getString(R.string.media_demo_video)) }
        url = EditText(this).apply {
            hint = getString(R.string.media_url_hint)
            contentDescription = hint
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            setText(urlText)
            body.addView(this)
        }
        button(R.string.media_url_open) {
            try { choose(mediaHttps(url!!.text.toString()).toString(), getString(R.string.media_url_source)) }
            catch (_: Exception) { message(R.string.media_bad_url) }
        }
        video = PlayerView(this).apply {
            useController = false
            contentDescription = getString(R.string.media_player)
            body.addView(this, LinearLayout.LayoutParams(-1, dp(220)))
        }
        status = text(R.string.media_idle)
        start = button(R.string.media_start) { prepare(true, 0) }
        pause = button(R.string.media_pause) { player?.pause(); updateState() }
        resume = button(R.string.media_resume) { player?.play(); updateState() }
        stop = button(R.string.media_stop) {
            player?.pause(); player?.stop(); player?.seekTo(0)
            position = 0; playbackState = MediaPlaybackState.STOPPED; updateControls()
        }
        CheckBox(this).apply {
            setText(R.string.media_repeat); isChecked = repeat; body.addView(this)
            setOnCheckedChangeListener { _, checked ->
                repeat = checked
                player?.repeatMode = if (repeat) Player.REPEAT_MODE_ONE else Player.REPEAT_MODE_OFF
            }
        }
        val token = generation
        io.execute {
            try {
                val items = repository.list().filter { it.kind != "photo" }
                runOnUiThread {
                    if (!current(token)) return@runOnUiThread
                    items.forEach { item ->
                        Button(this).apply {
                            text = item.name
                            body.addView(this)
                            setOnClickListener {
                                val file = repository.file(item)
                                if (file.isFile) choose(Uri.fromFile(file).toString(), item.name)
                                else message(R.string.media_file_error)
                            }
                        }
                    }
                }
            } catch (_: Exception) {
                runOnUiThread { if (current(token)) message(R.string.media_index_error) }
            }
        }
        if (source != null && playbackState != MediaPlaybackState.STOPPED) prepare(false, position)
        else updateControls()
    }

    private fun choose(uri: String, name: String) {
        source = uri; sourceName = name; position = 0
        prepare(false, 0)
    }

    private fun importMedia(uri: Uri) {
        val token = generation
        status?.setText(R.string.media_importing)
        io.execute {
            try {
                require(uri.scheme == "content")
                val mime = contentResolver.getType(uri) ?: throw IllegalArgumentException("mime")
                val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else "Media"
                } ?: "Media"
                val input = contentResolver.openInputStream(uri) ?: throw IllegalStateException("file")
                val item = input.use { repository.import(it, mime, name) { !current(token) || Thread.currentThread().isInterrupted } }
                runOnUiThread {
                    if (current(token)) {
                        releasePlayer()
                        source = Uri.fromFile(repository.file(item)).toString(); sourceName = item.name; position = 0
                        show("player")
                    }
                }
            } catch (_: Exception) {
                runOnUiThread { if (current(token)) { message(R.string.media_storage_error); updateControls() } }
            }
        }
    }

    private fun prepare(play: Boolean, at: Long) {
        val uri = source ?: return
        releasePlayer()
        playbackState = MediaPlaybackState.PREPARING
        failure = ""
        try {
            val http = DefaultHttpDataSource.Factory().setConnectTimeoutMs(10000).setReadTimeoutMs(30000)
                .setAllowCrossProtocolRedirects(false)
            val data = DefaultDataSource.Factory(this, http)
            val next = ExoPlayer.Builder(this).setMediaSourceFactory(DefaultMediaSourceFactory(data)).build()
            player = next
            next.setAudioAttributes(AudioAttributes.Builder().setUsage(C.USAGE_MEDIA)
                .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE).build(), true)
            next.setHandleAudioBecomingNoisy(true)
            next.repeatMode = if (repeat) Player.REPEAT_MODE_ONE else Player.REPEAT_MODE_OFF
            next.addListener(object : Player.Listener {
                override fun onEvents(player: Player, events: Player.Events) {
                    if (this@MediaActivity.player === player) updateState()
                }
                override fun onPlayerError(error: PlaybackException) {
                    failure = error.errorCodeName
                    playbackState = MediaPlaybackState.ERROR
                    updateControls()
                }
            })
            video?.player = next
            next.setMediaItem(MediaItem.fromUri(uri), at)
            next.playWhenReady = play
            next.prepare()
        } catch (_: Exception) { failure = "SOURCE"; playbackState = MediaPlaybackState.ERROR }
        updateControls()
    }

    private fun updateState() {
        val p = player ?: return
        playbackState = when {
            p.playerError != null -> MediaPlaybackState.ERROR
            p.playbackState == Player.STATE_BUFFERING -> MediaPlaybackState.PREPARING
            p.playbackState == Player.STATE_ENDED -> MediaPlaybackState.ENDED
            p.playbackState == Player.STATE_READY -> if (p.isPlaying) MediaPlaybackState.PLAYING else MediaPlaybackState.PAUSED
            playbackState == MediaPlaybackState.STOPPED -> MediaPlaybackState.STOPPED
            else -> playbackState
        }
        updateControls()
    }

    private fun updateControls() {
        val label = when (playbackState) {
            MediaPlaybackState.IDLE -> R.string.media_idle
            MediaPlaybackState.PREPARING -> R.string.media_preparing
            MediaPlaybackState.PLAYING -> R.string.media_playing
            MediaPlaybackState.PAUSED -> R.string.media_paused
            MediaPlaybackState.STOPPED -> R.string.media_stopped
            MediaPlaybackState.ENDED -> R.string.media_ended
            MediaPlaybackState.ERROR -> R.string.media_play_error
        }
        status?.text = sourceName + "\n" + if (playbackState == MediaPlaybackState.ERROR)
            getString(label, failure) else getString(label)
        start?.isEnabled = source != null && playbackState != MediaPlaybackState.PREPARING
        pause?.isEnabled = playbackState == MediaPlaybackState.PLAYING
        resume?.isEnabled = playbackState == MediaPlaybackState.PAUSED && player != null
        stop?.isEnabled = source != null && playbackState !in setOf(MediaPlaybackState.IDLE, MediaPlaybackState.STOPPED)
    }

    private fun releasePlayer() {
        url?.let { urlText = it.text.toString() }
        player?.let {
            position = if (playbackState == MediaPlaybackState.STOPPED) 0 else it.currentPosition
            player = null
            video?.player = null
            it.release()
            if (playbackState in setOf(MediaPlaybackState.PLAYING, MediaPlaybackState.PREPARING))
                playbackState = MediaPlaybackState.PAUSED
        }
    }

    override fun onResume() {
        super.onResume()
        if (!valid()) { finish(); return }
        if (!::repository.isInitialized) return
        if (screen == "camera") show("camera")
        if (screen == "player" && source != null && player == null && playbackState != MediaPlaybackState.STOPPED)
            prepare(false, position)
    }

    override fun onPause() {
        releasePlayer()
        if (screen == "camera") { generation++; captureFile?.delete(); captureFile = null }
        camera?.unbindAll(); capture = null
        super.onPause()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        releasePlayer()
        outState.putString("screen", screen)
        outState.putString("photo", selectedPhoto)
        outState.putInt("photoIndex", photoIndex)
        outState.putString("source", source)
        outState.putString("sourceName", sourceName)
        outState.putLong("position", position)
        outState.putBoolean("repeat", repeat)
        outState.putBoolean("stopped", playbackState == MediaPlaybackState.STOPPED)
        outState.putString("url", urlText)
        super.onSaveInstanceState(outState)
    }

    override fun onDestroy() {
        generation++
        releasePlayer()
        camera?.unbindAll()
        bitmap?.recycle()
        io.shutdownNow()
        if (MediaSession.activity?.get() === this) MediaSession.activity = null
        super.onDestroy()
    }
}
