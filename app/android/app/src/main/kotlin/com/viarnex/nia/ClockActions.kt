package com.viarnex.nia

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.AlarmClock

/**
 * Feature 1 — phone access: drives the phone's own Clock app.
 * Timers and alarms created here show up in Clock exactly as if the user set them.
 */
object ClockActions {

    fun setTimer(activity: Activity, seconds: Int, label: String?, skipUi: Boolean): Boolean =
        launch(activity, Intent(AlarmClock.ACTION_SET_TIMER).apply {
            putExtra(AlarmClock.EXTRA_LENGTH, seconds)
            if (!label.isNullOrBlank()) putExtra(AlarmClock.EXTRA_MESSAGE, label)
            putExtra(AlarmClock.EXTRA_SKIP_UI, skipUi)
        })

    /** days: 1=Sunday..7=Saturday (java.util.Calendar constants); empty = one-time alarm. */
    fun setAlarm(activity: Activity, hour: Int, minute: Int, label: String?, days: List<Int>, skipUi: Boolean): Boolean =
        launch(activity, Intent(AlarmClock.ACTION_SET_ALARM).apply {
            putExtra(AlarmClock.EXTRA_HOUR, hour)
            putExtra(AlarmClock.EXTRA_MINUTES, minute)
            if (!label.isNullOrBlank()) putExtra(AlarmClock.EXTRA_MESSAGE, label)
            if (days.isNotEmpty()) putExtra(AlarmClock.EXTRA_DAYS, ArrayList(days))
            putExtra(AlarmClock.EXTRA_SKIP_UI, skipUi)
        })

    fun showAlarms(activity: Activity): Boolean =
        launch(activity, Intent(AlarmClock.ACTION_SHOW_ALARMS))

    fun showTimers(activity: Activity): Boolean =
        launch(activity, Intent(AlarmClock.ACTION_SHOW_TIMERS))

    private fun launch(activity: Activity, intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) {
        false
    }
}
