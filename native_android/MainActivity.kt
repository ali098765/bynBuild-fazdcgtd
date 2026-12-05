package com.iraqdub.live

import android.Manifest
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.iraqdub.live/native"
    private val OVERLAY_REQUEST_CODE = 1001
    private val PROJECTION_REQUEST_CODE = 1002
    private val AUDIO_PERM_REQUEST_CODE = 1003
    private var pendingProjectionResult: MethodChannel.Result? = null
    private var pendingAudioPermResult: MethodChannel.Result? = null
    private var methodChannel: MethodChannel? = null

    private val overlayEventReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val action = intent?.action ?: return
            when (action) {
                "com.iraqdub.live.EVENT_TOGGLE_RUN" -> methodChannel?.invokeMethod("onOverlayToggleRun", null)
                "com.iraqdub.live.EVENT_TOGGLE_MUTE" -> methodChannel?.invokeMethod("onOverlayToggleMute", null)
                "com.iraqdub.live.EVENT_TOGGLE_HIDE" -> methodChannel?.invokeMethod("onOverlayToggleHide", null)
                "com.iraqdub.live.EVENT_SWITCH_DIALECT" -> methodChannel?.invokeMethod("onOverlaySwitchDialect", null)
                "com.iraqdub.live.EVENT_STOP_ALL" -> methodChannel?.invokeMethod("onOverlayStopAll", null)
                "com.iraqdub.live.EVENT_AUDIO_CHUNK" -> {
                    val b64 = intent.getStringExtra("pcmBase64") ?: return
                    val mime = intent.getStringExtra("mimeType") ?: "audio/wav"
                    methodChannel?.invokeMethod("onCapturedAudioChunk", mapOf("data" to b64, "mimeType" to mime))
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = ch

        val filter = IntentFilter().apply {
            addAction("com.iraqdub.live.EVENT_TOGGLE_RUN")
            addAction("com.iraqdub.live.EVENT_TOGGLE_MUTE")
            addAction("com.iraqdub.live.EVENT_TOGGLE_HIDE")
            addAction("com.iraqdub.live.EVENT_SWITCH_DIALECT")
            addAction("com.iraqdub.live.EVENT_STOP_ALL")
            addAction("com.iraqdub.live.EVENT_AUDIO_CHUNK")
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(overlayEventReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(overlayEventReceiver, filter)
        }

        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "canDrawOverlays" -> result.success(Settings.canDrawOverlays(this))
                "requestOverlayPermission" -> {
                    if (!Settings.canDrawOverlays(this)) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        )
                        startActivityForResult(intent, OVERLAY_REQUEST_CODE)
                    }
                    result.success(Settings.canDrawOverlays(this))
                }
                "requestAudioPermissions" -> {
                    val needed = mutableListOf<String>()
                    if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        needed.add(Manifest.permission.RECORD_AUDIO)
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                    ) {
                        needed.add(Manifest.permission.POST_NOTIFICATIONS)
                    }
                    if (needed.isEmpty()) {
                        result.success(true)
                    } else {
                        pendingAudioPermResult = result
                        ActivityCompat.requestPermissions(this, needed.toTypedArray(), AUDIO_PERM_REQUEST_CODE)
                    }
                }
                "requestMediaProjection" -> {
                    val mgr = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                    pendingProjectionResult = result
                    startActivityForResult(mgr.createScreenCaptureIntent(), PROJECTION_REQUEST_CODE)
                }
                "startOverlayService" -> {
                    val text = call.argument<String>("text") ?: ""
                    val original = call.argument<String>("original") ?: ""
                    val status = call.argument<String>("status") ?: "متصل"
                    val latency = call.argument<String>("latency") ?: "فوري"
                    val isRunning = call.argument<Boolean>("isRunning") ?: false
                    val isMuted = call.argument<Boolean>("isMuted") ?: false
                    val hideSubtitle = call.argument<Boolean>("hideSubtitle") ?: false
                    val showOriginal = call.argument<Boolean>("showOriginal") ?: false
                    val dialect = call.argument<String>("dialect") ?: "iraqi"
                    val fontSize = (call.argument<Double>("fontSize") ?: 18.0).toFloat()
                    val textColor = (call.argument<Int>("textColor") ?: 0xFFFFFFFF.toInt())
                    val bgColor = (call.argument<Int>("bgColor") ?: 0xCC111318.toInt())
                    val strokeShadow = call.argument<Boolean>("strokeShadow") ?: true
                    val maxLines = call.argument<Int>("maxLines") ?: 2
                    val locked = call.argument<Boolean>("locked") ?: false
                    val autoHide = call.argument<Boolean>("autoHide") ?: false
                    val whisperBoost = call.argument<Boolean>("whisperBoost") ?: true

                    val intent = Intent(this, DubbingOverlayService::class.java).apply {
                        action = DubbingOverlayService.ACTION_UPDATE
                        putExtra("text", text)
                        putExtra("original", original)
                        putExtra("status", status)
                        putExtra("latency", latency)
                        putExtra("isRunning", isRunning)
                        putExtra("isMuted", isMuted)
                        putExtra("hideSubtitle", hideSubtitle)
                        putExtra("showOriginal", showOriginal)
                        putExtra("dialect", dialect)
                        putExtra("fontSize", fontSize)
                        putExtra("textColor", textColor)
                        putExtra("bgColor", bgColor)
                        putExtra("strokeShadow", strokeShadow)
                        putExtra("maxLines", maxLines)
                        putExtra("locked", locked)
                        putExtra("autoHide", autoHide)
                        putExtra("whisperBoost", whisperBoost)
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(true)
                }
                "stopOverlayService" -> {
                    val intent = Intent(this, DubbingOverlayService::class.java).apply {
                        action = DubbingOverlayService.ACTION_STOP
                    }
                    startService(intent)
                    result.success(true)
                }
                "setAudioVolumes" -> {
                    val duckOriginal = call.argument<Boolean>("duckOriginal") ?: false
                    val muteOriginal = call.argument<Boolean>("muteOriginal") ?: false
                    val originalVol = (call.argument<Double>("originalVol") ?: 1.0).toFloat()
                    val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                    val maxVol = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                    val targetVol = when {
                        muteOriginal -> 0
                        duckOriginal -> (maxVol * originalVol * 0.2f).toInt().coerceAtLeast(1)
                        else -> (maxVol * originalVol).toInt().coerceIn(0, maxVol)
                    }
                    try {
                        audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, targetVol, 0)
                    } catch (_: SecurityException) {}
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == AUDIO_PERM_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingAudioPermResult?.success(granted)
            pendingAudioPermResult = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == PROJECTION_REQUEST_CODE) {
            if (resultCode == Activity.RESULT_OK && data != null) {
                val svcIntent = Intent(this, DubbingOverlayService::class.java).apply {
                    action = DubbingOverlayService.ACTION_START_CAPTURE
                    putExtra("resultCode", resultCode)
                    putExtra("resultData", data)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(svcIntent)
                } else {
                    startService(svcIntent)
                }
                pendingProjectionResult?.success(true)
            } else {
                pendingProjectionResult?.success(false)
            }
            pendingProjectionResult = null
        }
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(overlayEventReceiver)
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
