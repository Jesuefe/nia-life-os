package com.viarnex.nia

import android.app.Notification
import android.app.RemoteInput
import android.content.Context
import android.content.Intent
import android.os.Bundle

/**
 * Keeps the "Reply" action of recent chat notifications (WhatsApp, Telegram, SMS...)
 * so Nia can answer a message the same way the notification's inline reply box does.
 */
object ReplyStore {
    data class Replyable(
        val key: String,
        val pkg: String,
        val app: String,
        val title: String,
        val text: String,
        val time: Long,
        val action: Notification.Action
    )

    private val items = LinkedHashMap<String, Replyable>()
    private const val MAX = 60

    fun findReplyAction(n: Notification): Notification.Action? =
        n.actions?.firstOrNull { a ->
            a.remoteInputs?.any { it.allowFreeFormInput } == true
        }

    @Synchronized
    fun put(r: Replyable) {
        // one entry per conversation (package + title), newest wins
        val convo = "${r.pkg}|${r.title.lowercase()}"
        items.remove(convo)
        items[convo] = r
        while (items.size > MAX) items.remove(items.keys.first())
    }

    @Synchronized
    fun list(): List<Replyable> = items.values.sortedByDescending { it.time }

    /**
     * Sends [message] to the newest conversation whose title contains [contact]
     * (and whose app name/package contains [app], if given).
     * Returns the conversation title it replied to, or null.
     */
    @Synchronized
    fun reply(context: Context, app: String?, contact: String, message: String): String? {
        val c = contact.trim().lowercase()
        val a = app?.trim()?.lowercase().orEmpty()
        val target = list().firstOrNull { r ->
            r.title.lowercase().contains(c) &&
                (a.isEmpty() || r.app.lowercase().contains(a) || r.pkg.lowercase().contains(a))
        } ?: return null

        val inputs = target.action.remoteInputs ?: return null
        val intent = Intent()
        val results = Bundle()
        for (ri in inputs) results.putCharSequence(ri.resultKey, message)
        RemoteInput.addResultsToIntent(inputs, intent, results)
        return try {
            target.action.actionIntent.send(context, 0, intent)
            target.title
        } catch (e: Exception) {
            null
        }
    }
}
