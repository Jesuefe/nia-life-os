package com.viarnex.nia

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import org.json.JSONArray
import org.json.JSONObject

/** Contacts lookup, phone calls, WhatsApp and SMS. */
object Comms {

    fun has(context: Context, perm: String) =
        Build.VERSION.SDK_INT < 23 || context.checkSelfPermission(perm) == PackageManager.PERMISSION_GRANTED

    /** Contacts whose name contains [query] (also matches nicknames like "mom" in "Mom ❤️"). */
    fun findContacts(context: Context, query: String, limit: Int = 5): JSONArray {
        val out = JSONArray()
        if (!has(context, android.Manifest.permission.READ_CONTACTS)) return out
        val q = query.trim()
        if (q.isEmpty()) return out
        val cursor = context.contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            arrayOf(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER
            ),
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} LIKE ?",
            arrayOf("%$q%"),
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} ASC"
        ) ?: return out
        val seen = HashSet<String>()
        cursor.use {
            while (it.moveToNext() && out.length() < limit) {
                val name = it.getString(0) ?: continue
                val number = it.getString(1) ?: continue
                val digits = number.filter { c -> c.isDigit() || c == '+' }
                if (!seen.add(name.lowercase())) continue
                out.put(JSONObject().put("name", name).put("number", digits))
            }
        }
        return out
    }

    /** Resolves a name or number to a dialable number. */
    fun resolveNumber(context: Context, who: String): Pair<String, String>? {
        val raw = who.trim()
        val digits = raw.filter { it.isDigit() || it == '+' }
        if (digits.length >= 6 && digits.length >= raw.replace(" ", "").length - 2) return raw to digits
        val c = findContacts(context, raw, 1)
        if (c.length() == 0) return null
        val o = c.getJSONObject(0)
        return o.getString("name") to o.getString("number")
    }

    /** Dials immediately when CALL_PHONE is granted, otherwise opens the dialer pre-filled. */
    fun call(activity: Activity, who: String): JSONObject {
        val (name, number) = resolveNumber(activity, who)
            ?: return JSONObject().put("ok", false).put("error", "No contact named \"$who\" (or contacts permission is off)")
        val direct = has(activity, android.Manifest.permission.CALL_PHONE)
        val intent = Intent(if (direct) Intent.ACTION_CALL else Intent.ACTION_DIAL, Uri.parse("tel:" + Uri.encode(number)))
        return try {
            activity.startActivity(intent)
            JSONObject().put("ok", true).put("name", name).put("number", number).put("dialed", direct)
        } catch (e: Exception) {
            JSONObject().put("ok", false).put("error", e.message ?: "call failed")
        }
    }

    /**
     * Opens a WhatsApp chat with [who] with [text] typed in. If the accessibility service is on
     * and [autoSend] is true, Nia taps Send by itself.
     */
    fun whatsapp(activity: Activity, who: String, text: String, autoSend: Boolean): JSONObject {
        val (name, number) = resolveNumber(activity, who)
            ?: return JSONObject().put("ok", false).put("error", "No contact named \"$who\" with a phone number")
        val intlNumber = number.removePrefix("+").let { if (it.startsWith("00")) it.substring(2) else it }
        val pkg = listOf("com.whatsapp", "com.whatsapp.w4b").firstOrNull { isInstalled(activity, it) }
            ?: return JSONObject().put("ok", false).put("error", "WhatsApp is not installed")
        val uri = Uri.parse("https://api.whatsapp.com/send?phone=$intlNumber&text=" + Uri.encode(text))
        val sending = autoSend && NiaAccessibilityService.isEnabled(activity)
        if (sending) NiaAccessibilityService.armAutoSend(pkg)
        return try {
            activity.startActivity(Intent(Intent.ACTION_VIEW, uri).setPackage(pkg).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            JSONObject().put("ok", true).put("name", name).put("autoSend", sending)
                .put("note", if (sending) "Nia will tap Send" else "Chat opened with the message typed; user taps Send")
        } catch (e: Exception) {
            JSONObject().put("ok", false).put("error", e.message ?: "could not open WhatsApp")
        }
    }

    /** Opens the SMS app with the message ready. */
    fun sms(activity: Activity, who: String, text: String): JSONObject {
        val (name, number) = resolveNumber(activity, who)
            ?: return JSONObject().put("ok", false).put("error", "No contact named \"$who\"")
        val intent = Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:" + Uri.encode(number))).putExtra("sms_body", text)
        return try {
            activity.startActivity(intent)
            JSONObject().put("ok", true).put("name", name)
        } catch (e: Exception) {
            JSONObject().put("ok", false).put("error", e.message ?: "no SMS app")
        }
    }

    private fun isInstalled(context: Context, pkg: String) = try {
        context.packageManager.getPackageInfo(pkg, 0); true
    } catch (e: Exception) { false }
}
