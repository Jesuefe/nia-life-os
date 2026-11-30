package com.viarnex.nia

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** Bridge between the Flutter UI and Android's phone-level features. */
class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, "nia/notifications").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { NotificationStore.sink = events }
            override fun onCancel(arguments: Any?) { NotificationStore.sink = null }
        })

        MethodChannel(messenger, "nia/device").setMethodCallHandler { call, result ->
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
