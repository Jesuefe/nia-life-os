package com.viarnex.nia

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.BatteryManager
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/** Battery, installed apps and last known location. */
object DeviceInfo {

    fun battery(context: Context): JSONObject {
        val bm = context.getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        val level = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val status = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val plugged = status?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0
        val st = status?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val charging = st == BatteryManager.BATTERY_STATUS_CHARGING || st == BatteryManager.BATTERY_STATUS_FULL
        val tempTenths = status?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0
        return JSONObject().apply {
            put("level", level)
            put("charging", charging)
            put("plugged", when (plugged) {
                BatteryManager.BATTERY_PLUGGED_AC -> "charger"
                BatteryManager.BATTERY_PLUGGED_USB -> "usb"
                BatteryManager.BATTERY_PLUGGED_WIRELESS -> "wireless"
                else -> "none"
            })
            put("temperatureC", tempTenths / 10.0)
        }
    }

    fun launchableApps(context: Context): JSONArray {
        val pm = context.packageManager
        val main = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val out = JSONArray()
        val seen = HashSet<String>()
        @Suppress("DEPRECATION")
        for (ri in pm.queryIntentActivities(main, 0)) {
            val pkg = ri.activityInfo.packageName
            if (!seen.add(pkg) || pkg == context.packageName) continue
            out.put(JSONObject().put("name", ri.loadLabel(pm).toString()).put("package", pkg))
        }
        return out
    }

    /** Opens the best match for [name] (app label or package). Returns the app name opened, or null. */
    fun openApp(context: Context, name: String): String? {
        val q = name.trim().lowercase()
        if (q.isEmpty()) return null
        val apps = launchableApps(context)
        var best: Pair<String, String>? = null
        var bestScore = 0
        for (i in 0 until apps.length()) {
            val o = apps.getJSONObject(i)
            val label = o.getString("name"); val pkg = o.getString("package")
            val l = label.lowercase()
            val score = when {
                l == q -> 100
                l.startsWith(q) -> 80
                l.contains(q) -> 60
                pkg.lowercase().contains(q.replace(" ", "")) -> 40
                else -> 0
            }
            if (score > bestScore) { bestScore = score; best = label to pkg }
        }
        val (label, pkg) = best ?: return null
        val intent = context.packageManager.getLaunchIntentForPackage(pkg) ?: return null
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
        return label
    }

    fun hasLocationPermission(context: Context): Boolean =
        Build.VERSION.SDK_INT < 23 ||
            context.checkSelfPermission(android.Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
            context.checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    @SuppressLint("MissingPermission")
    fun lastLocation(context: Context): JSONObject? {
        if (!hasLocationPermission(context)) return null
        val lm = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val best = lm.getProviders(true)
            .mapNotNull { p -> runCatching { lm.getLastKnownLocation(p) }.getOrNull() }
            .maxByOrNull { it.time } ?: return null
        return JSONObject().put("lat", best.latitude).put("lon", best.longitude).put("time", best.time)
    }
}
