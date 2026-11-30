package com.viarnex.nia

import android.content.Context
import io.flutter.plugin.common.EventChannel
import org.json.JSONArray
import org.json.JSONObject

/** Keeps the last notifications Nia has seen, so the app can show them even if it was closed. */
object NotificationStore {
    private const val PREFS = "nia_notifications"
    private const val KEY = "items"
    private const val MAX = 200

    /** Live stream into Flutter while the app is open. */
    @Volatile var sink: EventChannel.EventSink? = null

    @Synchronized
    fun add(context: Context, item: JSONObject) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val current = JSONArray(prefs.getString(KEY, "[]"))
        val next = JSONArray().put(item)
        for (i in 0 until minOf(current.length(), MAX - 1)) next.put(current.get(i))
        prefs.edit().putString(KEY, next.toString()).apply()
    }

    @Synchronized
    fun all(context: Context): String =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]") ?: "[]"

    @Synchronized
    fun clear(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(KEY).apply()
    }
}
