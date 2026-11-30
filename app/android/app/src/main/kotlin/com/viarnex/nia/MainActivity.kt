package com.viarnex.nia

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.speech.RecognizerIntent
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** Bridge between the Flutter UI and Android's phone-level features. */
class MainActivity : FlutterActivity() {

    companion object {
        private const val REQ_SPEECH = 7101
        private const val REQ_LOCATION = 7102
        private const val REQ_PERMS = 7103
    }

    private var channel: MethodChannel? = null
    private var pendingVoiceCommand: String? = null
    private var pendingPerms: MethodChannel.Result? = null

    private var pendingSpeech: MethodChannel.Result? = null
    private var pendingLocation: MethodChannel.Result? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        tts = TextToSpeech(this) { status -> ttsReady = status == TextToSpeech.SUCCESS }
        pendingVoiceCommand = intent?.getStringExtra(NiaVoiceService.EXTRA_COMMAND)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val cmd = intent.getStringExtra(NiaVoiceService.EXTRA_COMMAND) ?: return
        val ch = channel
        if (ch != null) { ch.invokeMethod("voiceCommand", cmd) } else { pendingVoiceCommand = cmd }
    }

    override fun onDestroy() {
        tts?.shutdown()
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_SPEECH) {
            val text = if (resultCode == RESULT_OK)
                data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull() else null
            pendingSpeech?.success(text)
            pendingSpeech = null
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_PERMS) {
            pendingPerms?.success(grantResults.isNotEmpty() && grantResults.all { it == android.content.pm.PackageManager.PERMISSION_GRANTED })
            pendingPerms = null
        }
        if (requestCode == REQ_LOCATION) {
            pendingLocation?.success(DeviceInfo.hasLocationPermission(this))
            pendingLocation = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, "nia/notifications").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { NotificationStore.sink = events }
            override fun onCancel(arguments: Any?) { NotificationStore.sink = null }
        })

        val ch = MethodChannel(messenger, "nia/device")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                // ---- 1. Notification access ----
                "notificationAccessGranted" -> result.success(notificationAccessGranted())
                "openNotificationAccessSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(true)
                }
                "getRecentNotifications" -> result.success(NotificationStore.all(this))
                "clearNotifications" -> { NotificationStore.clear(this); result.success(true) }

                // ---- 1. Clock ----
                "setTimer" -> result.success(
                    ClockActions.setTimer(
                        this,
                        call.argument<Int>("seconds") ?: 60,
                        call.argument<String>("label"),
                        call.argument<Boolean>("skipUi") ?: true
                    )
                )
                "setAlarm" -> result.success(
                    ClockActions.setAlarm(
                        this,
                        call.argument<Int>("hour") ?: 7,
                        call.argument<Int>("minute") ?: 0,
                        call.argument<String>("label"),
                        call.argument<List<Int>>("days") ?: emptyList(),
                        call.argument<Boolean>("skipUi") ?: true
                    )
                )
                "showAlarms" -> result.success(ClockActions.showAlarms(this))
                "showTimers" -> result.success(ClockActions.showTimers(this))

                // ---- 3. Pop-ups ----
                "overlayGranted" -> result.success(NiaOverlayService.canDraw(this))
                "openOverlaySettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        startActivity(
                            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))
                        )
                    }
                    result.success(true)
                }
                "bubbleVisible" -> result.success(NiaOverlayService.bubbleVisible)
                "showBubble" -> {
                    if (!NiaOverlayService.canDraw(this)) { result.success(false) } else {
                        NiaOverlayService.send(this, Intent(NiaOverlayService.ACTION_SHOW_BUBBLE))
                        result.success(true)
                    }
                }
                "hideBubble" -> {
                    if (NiaOverlayService.bubbleVisible) {
                        NiaOverlayService.send(this, Intent(NiaOverlayService.ACTION_HIDE_BUBBLE))
                    }
                    result.success(true)
                }
                "popup" -> {
                    val title = call.argument<String>("title") ?: "Nia"
                    val body = call.argument<String>("body") ?: ""
                    if (NiaOverlayService.canDraw(this)) {
                        NiaOverlayService.send(this, Intent(NiaOverlayService.ACTION_POPUP).apply {
                            putExtra(NiaOverlayService.EXTRA_TITLE, title)
                            putExtra(NiaOverlayService.EXTRA_BODY, body)
                            putExtra(NiaOverlayService.EXTRA_SECONDS, call.argument<Int>("seconds") ?: 6)
                        })
                        result.success("overlay")
                    } else {
                        Notifier.showHeadsUp(this, title, body)
                        result.success("notification")
                    }
                }

                // ---- 2. Local heads-up alert (also used for foreground pushes) ----
                "showHeadsUp" -> {
                    Notifier.showHeadsUp(this, call.argument<String>("title") ?: "Nia", call.argument<String>("body") ?: "")
                    result.success(true)
                }
                // ---- Device info ----
                "battery" -> result.success(DeviceInfo.battery(this).toString())
                "listApps" -> result.success(DeviceInfo.launchableApps(this).toString())
                "openApp" -> result.success(DeviceInfo.openApp(this, call.argument<String>("name") ?: ""))
                "openUrl" -> {
                    val ok = runCatching {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url") ?: "")))
                    }.isSuccess
                    result.success(ok)
                }
                "locationGranted" -> result.success(DeviceInfo.hasLocationPermission(this))
                "requestLocation" -> {
                    if (DeviceInfo.hasLocationPermission(this) || Build.VERSION.SDK_INT < 23) {
                        result.success(true)
                    } else {
                        pendingLocation?.success(false)
                        pendingLocation = result
                        requestPermissions(
                            arrayOf(android.Manifest.permission.ACCESS_COARSE_LOCATION, android.Manifest.permission.ACCESS_FINE_LOCATION),
                            REQ_LOCATION
                        )
                    }
                }
                "lastLocation" -> result.success(DeviceInfo.lastLocation(this)?.toString())
                "openAppSettings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                    result.success(true)
                }

                // ---- Voice ----
                "listen" -> {
                    val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                        putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                        putExtra(RecognizerIntent.EXTRA_PROMPT, "Talk to Nia")
                    }
                    try {
                        pendingSpeech?.success(null)
                        pendingSpeech = result
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_SPEECH)
                    } catch (e: Exception) {
                        pendingSpeech = null
                        result.error("no_speech", "Speech recognition is not available on this phone", null)
                    }
                }
                "speak" -> {
                    val text = call.argument<String>("text") ?: ""
                    if (ttsReady) tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "nia")
                    result.success(ttsReady)
                }
                "stopSpeaking" -> { tts?.stop(); result.success(true) }

                // ---- Messaging replies ----
                "replyableChats" -> {
                    val arr = org.json.JSONArray()
                    for (r in ReplyStore.list()) {
                        arr.put(org.json.JSONObject().put("app", r.app).put("package", r.pkg)
                            .put("title", r.title).put("text", r.text).put("time", r.time))
                    }
                    result.success(arr.toString())
                }
                "reply" -> result.success(
                    ReplyStore.reply(
                        this,
                        call.argument<String>("app"),
                        call.argument<String>("contact") ?: "",
                        call.argument<String>("text") ?: ""
                    )
                )

                // ---- Calls, contacts, WhatsApp ----
                "hasPermission" -> result.success(Comms.has(this, call.argument<String>("perm") ?: ""))
                "requestPermissions" -> {
                    val perms = call.argument<List<String>>("perms") ?: emptyList()
                    val missing = perms.filter { !Comms.has(this, it) }
                    if (missing.isEmpty() || Build.VERSION.SDK_INT < 23) result.success(true) else {
                        pendingPerms?.success(false)
                        pendingPerms = result
                        requestPermissions(missing.toTypedArray(), REQ_PERMS)
                    }
                }
                "findContacts" -> result.success(Comms.findContacts(this, call.argument<String>("query") ?: "").toString())
                "call" -> result.success(Comms.call(this, call.argument<String>("who") ?: "").toString())
                "whatsapp" -> result.success(
                    Comms.whatsapp(this, call.argument<String>("who") ?: "", call.argument<String>("text") ?: "",
                        call.argument<Boolean>("autoSend") ?: true).toString()
                )
                "sms" -> result.success(Comms.sms(this, call.argument<String>("who") ?: "", call.argument<String>("text") ?: "").toString())

                // ---- Steering (accessibility) ----
                "accessibilityEnabled" -> result.success(NiaAccessibilityService.isEnabled(this))
                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(true)
                }
                "globalAction" -> result.success(NiaAccessibilityService.global(call.argument<String>("action") ?: ""))
                "tapText" -> result.success(NiaAccessibilityService.tapText(call.argument<String>("text") ?: ""))
                "typeText" -> result.success(NiaAccessibilityService.typeText(call.argument<String>("text") ?: ""))
                "screenText" -> result.success(org.json.JSONArray(NiaAccessibilityService.screenText()).toString())

                // ---- Hands-free ----
                "voiceRunning" -> result.success(NiaVoiceService.running)
                "startVoice" -> {
                    if (!Comms.has(this, android.Manifest.permission.RECORD_AUDIO)) result.success(false) else {
                        NiaVoiceService.start(this); result.success(true)
                    }
                }
                "stopVoice" -> { NiaVoiceService.stop(this); result.success(true) }
                "takeVoiceCommand" -> { result.success(pendingVoiceCommand); pendingVoiceCommand = null }

                else -> result.notImplemented()
            }
        }
    }

    private fun notificationAccessGranted(): Boolean {
        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: return false
        val me = ComponentName(this, NiaNotificationListener::class.java)
        return flat.split(":").any { ComponentName.unflattenFromString(it) == me }
    }
}
