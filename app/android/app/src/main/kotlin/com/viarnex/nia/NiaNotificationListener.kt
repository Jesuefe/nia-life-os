package com.viarnex.nia

import android.app.Notification
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject

/**
 * Feature 1 — phone access.
 * Android calls this for every notification posted by any app (WhatsApp, Gmail, bank, etc.)
 * once the user enables Nia under Settings > Notification access.
 */
class NiaNotificationListener : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (sbn.packageName == packageName) return
        val n = sbn.notification
        // Skip ongoing/system noise (music players, downloads, "USB charging"...)
        if (n.flags and Notification.FLAG_ONGOING_EVENT != 0) return
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return

        val extras = n.extras
        val title = (extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)
            ?: extras.getCharSequence(Notification.EXTRA_TITLE))?.toString().orEmpty()
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
        if (title.isBlank() && text.isBlank()) return

        val appName = try {
            val info = packageManager.getApplicationInfo(sbn.packageName, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (e: Exception) {
            sbn.packageName
        }

        val replyAction = ReplyStore.findReplyAction(n)
        if (replyAction != null && title.isNotBlank()) {
            ReplyStore.put(
                ReplyStore.Replyable(sbn.key, sbn.packageName, appName, title, text, sbn.postTime, replyAction)
            )
        }

        val item = JSONObject().apply {
            put("key", sbn.key)
            put("package", sbn.packageName)
            put("app", appName)
            put("title", title)
            put("text", text)
            put("category", n.category ?: "")
            put("time", sbn.postTime)
            put("replyable", replyAction != null)
        }

        NotificationStore.add(this, item)
        NotificationStore.sink?.let { s ->
            Handler(Looper.getMainLooper()).post { s.success(item.toString()) }
        }
    }
}
