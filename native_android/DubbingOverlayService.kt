package com.iraqdub.live

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.util.Base64
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs

class DubbingOverlayService : Service() {
    companion object {
        const val CHANNEL_ID = "dubbing_live_channel"
        const val NOTIF_ID = 707
        const val ACTION_UPDATE = "com.iraqdub.live.ACTION_UPDATE"
        const val ACTION_STOP = "com.iraqdub.live.ACTION_STOP"
        const val ACTION_START_CAPTURE = "com.iraqdub.live.ACTION_START_CAPTURE"
    }

    private var windowManager: WindowManager? = null
    private var overlayView: View? = null
    private var layoutParams: WindowManager.LayoutParams? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var cornerIdx = 0

    private var mediaProjection: MediaProjection? = null
    private var audioRecord: AudioRecord? = null
    private var captureThread: Thread? = null
    @Volatile private var capturing = false

    private var currentText = ""
    private var currentOriginal = ""
    private var currentStatus = "متصل"
    private var currentLatency = "فوري"
    private var isRunning = false
    private var isMuted = false
    private var hideSubtitle = false
    private var showOriginal = false
    private var dialect = "iraqi"
    private var fontSize = 18f
    private var textColor = Color.WHITE
    private var bgColor = 0xCC111318.toInt()
    private var strokeShadow = true
    private var maxLines = 2
    private var locked = false
    private var autoHide = false
    private var whisperBoost = true

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        startForeground(NOTIF_ID, buildNotification())
        if (Settings.canDrawOverlays(this)) {
            createOverlayWindow()
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopAudioCapture()
                sendBroadcast(Intent("com.iraqdub.live.EVENT_STOP_ALL").setPackage(packageName))
                removeOverlayWindow()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_START_CAPTURE -> {
                val resCode = intent.getIntExtra("resultCode", Activity.RESULT_CANCELED)
                val resData: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra("resultData", Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra("resultData")
                }
                startAudioCapture(resCode, resData)
            }
            ACTION_UPDATE, null -> {
                intent?.let {
                    if (it.hasExtra("text")) currentText = it.getStringExtra("text") ?: ""
                    if (it.hasExtra("original")) currentOriginal = it.getStringExtra("original") ?: ""
                    if (it.hasExtra("status")) currentStatus = it.getStringExtra("status") ?: "متصل"
                    if (it.hasExtra("latency")) currentLatency = it.getStringExtra("latency") ?: "فوري"
                    if (it.hasExtra("isRunning")) isRunning = it.getBooleanExtra("isRunning", isRunning)
                    if (it.hasExtra("isMuted")) isMuted = it.getBooleanExtra("isMuted", isMuted)
                    if (it.hasExtra("hideSubtitle")) hideSubtitle = it.getBooleanExtra("hideSubtitle", hideSubtitle)
                    if (it.hasExtra("showOriginal")) showOriginal = it.getBooleanExtra("showOriginal", showOriginal)
                    if (it.hasExtra("dialect")) dialect = it.getStringExtra("dialect") ?: dialect
                    if (it.hasExtra("fontSize")) fontSize = it.getFloatExtra("fontSize", fontSize)
                    if (it.hasExtra("textColor")) textColor = it.getIntExtra("textColor", textColor)
                    if (it.hasExtra("bgColor")) bgColor = it.getIntExtra("bgColor", bgColor)
                    if (it.hasExtra("strokeShadow")) strokeShadow = it.getBooleanExtra("strokeShadow", strokeShadow)
                    if (it.hasExtra("maxLines")) maxLines = it.getIntExtra("maxLines", maxLines)
                    if (it.hasExtra("locked")) locked = it.getBooleanExtra("locked", locked)
                    if (it.hasExtra("autoHide")) autoHide = it.getBooleanExtra("autoHide", autoHide)
                    if (it.hasExtra("whisperBoost")) whisperBoost = it.getBooleanExtra("whisperBoost", whisperBoost)
                }
                if (!isRunning) {
                    stopAudioCapture()
                } else if (!capturing) {
                    startMicFallbackCapture()
                }
            }
        }
        startForeground(NOTIF_ID, buildNotification())
        refreshOverlayUI()
        return START_STICKY
    }

    private fun startAudioCapture(resultCode: Int, data: Intent?) {
        stopAudioCapture()
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            return
        }
        val sampleRate = 16000
        val channelConfig = AudioFormat.CHANNEL_IN_MONO
        val encoding = AudioFormat.ENCODING_PCM_16BIT
        val minBuf = AudioRecord.getMinBufferSize(sampleRate, channelConfig, encoding).coerceAtLeast(4096)

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && resultCode == Activity.RESULT_OK && data != null) {
                val mgr = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                mediaProjection = mgr.getMediaProjection(resultCode, data)
                val captureConfig = AudioPlaybackCaptureConfiguration.Builder(mediaProjection!!)
                    .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                    .addMatchingUsage(AudioAttributes.USAGE_GAME)
                    .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
                    .build()
                audioRecord = AudioRecord.Builder()
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setEncoding(encoding)
                            .setSampleRate(sampleRate)
                            .setChannelMask(channelConfig)
                            .build()
                    )
                    .setBufferSizeInBytes(minBuf * 2)
                    .setAudioPlaybackCaptureConfig(captureConfig)
                    .build()
            } else {
                audioRecord = AudioRecord(
                    MediaRecorder.AudioSource.MIC,
                    sampleRate,
                    channelConfig,
                    encoding,
                    minBuf * 2
                )
            }
        } catch (_: Exception) {
            startMicFallbackCapture()
            return
        }

        beginReadLoop(sampleRate)
    }

    private fun startMicFallbackCapture() {
        if (capturing) return
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            return
        }
        val sampleRate = 16000
        val minBuf = AudioRecord.getMinBufferSize(sampleRate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT).coerceAtLeast(4096)
        try {
            audioRecord = AudioRecord(
                MediaRecorder.AudioSource.MIC,
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                minBuf * 2
            )
            beginReadLoop(sampleRate)
        } catch (_: Exception) {}
    }

    private fun beginReadLoop(sampleRate: Int) {
        val rec = audioRecord ?: return
        if (rec.state != AudioRecord.STATE_INITIALIZED) return
        capturing = true
        rec.startRecording()

        captureThread = Thread {
            val readBuf = ShortArray(1600)
            val pcmStream = ByteArrayOutputStream()
            var voicedSamples = 0
            var silentChunks = 0
            val maxChunkSamples = sampleRate * 4 // ~4 seconds max per utterance

            while (capturing) {
                val read = rec.read(readBuf, 0, readBuf.size)
                if (read <= 0) continue

                var peak = 0
                val gain = if (whisperBoost) 2.4f else 1.0f
                val byteBuf = ByteBuffer.allocate(read * 2).order(ByteOrder.LITTLE_ENDIAN)
                for (i in 0 until read) {
                    val boosted = (readBuf[i] * gain).toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
                    val a = abs(boosted.toInt())
                    if (a > peak) peak = a
                    byteBuf.putShort(boosted)
                }

                val threshold = if (whisperBoost) 380 else 750
                if (peak >= threshold) {
                    pcmStream.write(byteBuf.array())
                    voicedSamples += read
                    silentChunks = 0
                } else if (voicedSamples > 0) {
                    pcmStream.write(byteBuf.array())
                    voicedSamples += read
                    silentChunks++
                }

                val readyToFlush = voicedSamples >= sampleRate / 2 && (silentChunks >= 5 || voicedSamples >= maxChunkSamples)
                if (readyToFlush) {
                    val rawPcm = pcmStream.toByteArray()
                    pcmStream.reset()
                    voicedSamples = 0
                    silentChunks = 0

                    val wavBytes = pcmToWav(rawPcm, sampleRate, 1, 16)
                    val b64 = Base64.encodeToString(wavBytes, Base64.NO_WRAP)
                    sendBroadcast(
                        Intent("com.iraqdub.live.EVENT_AUDIO_CHUNK")
                            .setPackage(packageName)
                            .putExtra("pcmBase64", b64)
                            .putExtra("mimeType", "audio/wav")
                    )
                }
            }
        }.apply { start() }
    }

    private fun pcmToWav(pcm: ByteArray, sampleRate: Int, channels: Int, bitsPerSample: Int): ByteArray {
        val totalDataLen = pcm.size + 36
        val byteRate = sampleRate * channels * bitsPerSample / 8
        val out = ByteArrayOutputStream(pcm.size + 44)
        out.write("RIFF".toByteArray())
        out.write(intToLittleEndian(totalDataLen))
        out.write("WAVE".toByteArray())
        out.write("fmt ".toByteArray())
        out.write(intToLittleEndian(16))
        out.write(shortToLittleEndian(1))
        out.write(shortToLittleEndian(channels.toShort()))
        out.write(intToLittleEndian(sampleRate))
        out.write(intToLittleEndian(byteRate))
        out.write(shortToLittleEndian((channels * bitsPerSample / 8).toShort()))
        out.write(shortToLittleEndian(bitsPerSample.toShort()))
        out.write("data".toByteArray())
        out.write(intToLittleEndian(pcm.size))
        out.write(pcm)
        return out.toByteArray()
    }

    private fun intToLittleEndian(v: Int): ByteArray =
        ByteBuffer.allocate(4).order(ByteOrder.LITTLE_ENDIAN).putInt(v).array()

    private fun shortToLittleEndian(v: Short): ByteArray =
        ByteBuffer.allocate(2).order(ByteOrder.LITTLE_ENDIAN).putShort(v).array()

    private fun stopAudioCapture() {
        capturing = false
        try {
            captureThread?.interrupt()
        } catch (_: Exception) {}
        captureThread = null
        try {
            audioRecord?.stop()
            audioRecord?.release()
        } catch (_: Exception) {}
        audioRecord = null
        try {
            mediaProjection?.stop()
        } catch (_: Exception) {}
        mediaProjection = null
    }

    private fun snapToCorner(idx: Int) {
        val params = layoutParams ?: return
        val dm = resources.displayMetrics
        val marginX = (16 * dm.density).toInt()
        val marginY = (60 * dm.density).toInt()
        when (idx) {
            0 -> { params.x = -marginX; params.y = marginY }
            1 -> { params.x = marginX; params.y = marginY }
            2 -> { params.x = -marginX; params.y = (dm.heightPixels / 2) - marginY }
            else -> { params.x = marginX; params.y = (dm.heightPixels / 2) - marginY }
        }
        windowManager?.updateViewLayout(overlayView, params)
    }

    private fun createOverlayWindow() {
        if (overlayView != null) return
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val typeFlag = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            typeFlag,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            y = (90 * resources.displayMetrics.density).toInt()
        }
        layoutParams = params

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            val pad = (10 * resources.displayMetrics.density).toInt()
            setPadding(pad, pad, pad, pad)
        }

        val statusRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val statusTv = TextView(this).apply {
            tag = "statusTv"
            textSize = 11f
            setTextColor(Color.parseColor("#A5F3FC"))
        }

        val btnRun = makeMiniBtn(this, "تشغيل/إيقاف") {
            sendBroadcast(Intent("com.iraqdub.live.EVENT_TOGGLE_RUN").setPackage(packageName))
        }
        val btnMute = makeMiniBtn(this, "كتم") {
            sendBroadcast(Intent("com.iraqdub.live.EVENT_TOGGLE_MUTE").setPackage(packageName))
        }
        val btnHide = makeMiniBtn(this, "إخفاء") {
            sendBroadcast(Intent("com.iraqdub.live.EVENT_TOGGLE_HIDE").setPackage(packageName))
        }
        val btnDialect = makeMiniBtn(this, "عراقي/فصحى") {
            sendBroadcast(Intent("com.iraqdub.live.EVENT_SWITCH_DIALECT").setPackage(packageName))
        }
        val btnCorner = makeMiniBtn(this, "زاوية") {
            cornerIdx = (cornerIdx + 1) % 4
            snapToCorner(cornerIdx)
        }

        statusRow.addView(statusTv)
        statusRow.addView(btnRun)
        statusRow.addView(btnMute)
        statusRow.addView(btnHide)
        statusRow.addView(btnDialect)
        statusRow.addView(btnCorner)

        val origTv = TextView(this).apply {
            tag = "origTv"
            textSize = 13f
            setTextColor(Color.parseColor("#CBD5E1"))
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            visibility = View.GONE
        }

        val subTv = TextView(this).apply {
            tag = "subTv"
            textSize = fontSize
            setTextColor(textColor)
            maxLines = maxLines
            ellipsize = TextUtils.TruncateAt.END
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
        }

        root.addView(statusRow)
        root.addView(origTv)
        root.addView(subTv)

        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f

        root.setOnTouchListener { _, event ->
            if (autoHide) {
                root.alpha = 0.25f
                mainHandler.removeCallbacksAndMessages(null)
                mainHandler.postDelayed({ root.alpha = 1f }, 1200)
            }
            if (locked) return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    params.x = initialX + (event.rawX - initialTouchX).toInt()
                    params.y = initialY + (event.rawY - initialTouchY).toInt()
                    windowManager?.updateViewLayout(root, params)
                    true
                }
                else -> false
            }
        }

        overlayView = root
        refreshOverlayUI()
        windowManager?.addView(root, params)
    }

    private fun refreshOverlayUI() {
        val root = overlayView as? LinearLayout ?: return
        val bgDrawable = GradientDrawable().apply {
            setColor(bgColor)
            cornerRadius = 14f * resources.displayMetrics.density
            if (strokeShadow) {
                setStroke(2, Color.parseColor("#33FFFFFF"))
            }
        }
        root.background = bgDrawable

        val statusTv = root.findViewWithTag<TextView>("statusTv")
        val origTv = root.findViewWithTag<TextView>("origTv")
        val subTv = root.findViewWithTag<TextView>("subTv")

        val dLabel = if (dialect == "iraqi") "عراقي" else "فصحى"
        statusTv?.text = "$currentStatus • $currentLatency • $dLabel"

        if (showOriginal && currentOriginal.isNotBlank() && !hideSubtitle) {
            origTv?.visibility = View.VISIBLE
            origTv?.text = currentOriginal
        } else {
            origTv?.visibility = View.GONE
        }

        if (hideSubtitle) {
            subTv?.visibility = View.GONE
        } else {
            subTv?.visibility = View.VISIBLE
            subTv?.setTextSize(TypedValue.COMPLEX_UNIT_SP, fontSize)
            subTv?.setTextColor(textColor)
            subTv?.maxLines = maxLines
            subTv?.text = if (currentText.isBlank()) "بانتظار الصوت..." else currentText
            if (strokeShadow) {
                subTv?.setShadowLayer(6f, 2f, 2f, Color.BLACK)
            } else {
                subTv?.setShadowLayer(0f, 0f, 0f, Color.TRANSPARENT)
            }
        }
    }

    private fun makeMiniBtn(ctx: Context, label: String, onClick: () -> Unit): Button {
        return Button(ctx).apply {
            text = label
            textSize = 10f
            setPadding(10, 2, 10, 2)
            minimumHeight = 0
            minHeight = 0
            minimumWidth = 0
            minWidth = 0
            val lp = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                (28 * ctx.resources.displayMetrics.density).toInt()
            ).apply {
                marginStart = 4
            }
            layoutParams = lp
            setOnClickListener { onClick() }
        }
    }

    private fun removeOverlayWindow() {
        overlayView?.let {
            try {
                windowManager?.removeView(it)
            } catch (_: Exception) {}
        }
        overlayView = null
    }

    private fun buildNotification(): Notification {
        val stopIntent = Intent(this, DubbingOverlayService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPending = PendingIntent.getService(
            this, 1, stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val openIntent = Intent(this, MainActivity::class.java)
        val openPending = PendingIntent.getActivity(
            this, 0, openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("الدبلجة الفورية نشطة")
            .setContentText("الحالة: $currentStatus (${if (dialect == "iraqi") "عراقية" else "فصحى"})")
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentIntent(openPending)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "إيقاف", stopPending)
            .setOngoing(true)
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "خدمة الدبلجة الفورية",
                NotificationManager.IMPORTANCE_LOW
            )
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(channel)
        }
    }

    override fun onDestroy() {
        stopAudioCapture()
        mainHandler.removeCallbacksAndMessages(null)
        removeOverlayWindow()
        super.onDestroy()
    }
}
