package com.viarnex.nia

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/** Notification channels + heads-up ("pop-up at the top of the screen") alerts. */
object Notifier {
    const val CHANNEL_ALERTS = "nia_alerts"     // high importance -> heads-up pop-up
    const val CHANNEL_BUBBLE = "nia_bubble"     // quiet, for the bubble's ongoing notification

    fun createChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ALERTS, "Nia alerts", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Reminders, nudges and messages from Nia"
                enableVibration(true)
            }
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_BUBBLE, "Nia bubble", NotificationManager.IMPORTANCE_MIN).apply {
                description = "Shown while the floating Nia bubble is on"
            }
        )
    }

    fun openAppIntent(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        return PendingIntent.getActivity(
            context, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun builder(context: Context, channel: String): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(context, channel)
        else @Suppress("DEPRECATION") Notification.Builder(context)

    fun showHeadsUp(context: Context, title: String, body: String, id: Int = (System.currentTimeMillis() % 100000).toInt()) {
        val n = builder(context, CHANNEL_ALERTS)
            .setSmallIcon(context.applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(openAppIntent(context))
            .apply {
                @Suppress("DEPRECATION")
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) setPriority(Notification.PRIORITY_HIGH)
                setDefaults(Notification.DEFAULT_ALL)
            }
            .build()
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(id, n)
    }

    fun voiceNotification(context: Context): Notification =
        builder(context, CHANNEL_BUBBLE)
            .setSmallIcon(context.applicationInfo.icon)
            .setContentTitle("Nia is listening")
            .setContentText("Say \"Nia\" followed by what you need")
            .setOngoing(true)
            .setContentIntent(openAppIntent(context))
            .build()

    fun bubbleNotification(context: Context): Notification =
        builder(context, CHANNEL_BUBBLE)
            .setSmallIcon(context.applicationInfo.icon)
            .setContentTitle("Nia is on your screen")
            .setContentText("Tap to open Nia")
            .setOngoing(true)
            .setContentIntent(openAppIntent(context))
            .build()
}
