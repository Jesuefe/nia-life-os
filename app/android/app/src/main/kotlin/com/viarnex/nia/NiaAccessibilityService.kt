package com.viarnex.nia

import android.accessibilityservice.AccessibilityService
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Lets Nia steer the phone: tap buttons, press Back/Home, and finish sending messages
 * (e.g. tap WhatsApp's Send button after Nia opens a chat with the text typed in).
 * The user enables it once under Settings > Accessibility > Nia.
 */
class NiaAccessibilityService : AccessibilityService() {

    companion object {
        @Volatile var instance: NiaAccessibilityService? = null
            private set

        /** Package whose Send button should be tapped as soon as it appears (with deadline). */
        @Volatile private var autoSendPkg: String? = null
        @Volatile private var autoSendUntil = 0L

        fun isEnabled(context: Context): Boolean {
            val flat = Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
            val me = ComponentName(context, NiaAccessibilityService::class.java)
            return flat.split(":").any { ComponentName.unflattenFromString(it) == me }
        }

        fun armAutoSend(pkg: String, timeoutMs: Long = 15000) {
            autoSendPkg = pkg
            autoSendUntil = System.currentTimeMillis() + timeoutMs
        }

        fun global(action: String): Boolean {
            val s = instance ?: return false
            return s.performGlobalAction(
                when (action) {
                    "back" -> GLOBAL_ACTION_BACK
                    "home" -> GLOBAL_ACTION_HOME
                    "recents" -> GLOBAL_ACTION_RECENTS
                    "notifications" -> GLOBAL_ACTION_NOTIFICATIONS
                    "quick_settings" -> GLOBAL_ACTION_QUICK_SETTINGS
                    "lock" -> if (android.os.Build.VERSION.SDK_INT >= 28) GLOBAL_ACTION_LOCK_SCREEN else return false
                    "screenshot" -> if (android.os.Build.VERSION.SDK_INT >= 28) GLOBAL_ACTION_TAKE_SCREENSHOT else return false
                    else -> return false
                }
            )
        }

        /** Taps the first visible element whose text or description contains [label]. */
        fun tapText(label: String): Boolean {
            val root = instance?.rootInActiveWindow ?: return false
            val q = label.trim().lowercase()
            val node = findNode(root) { n ->
                (n.text?.toString()?.lowercase()?.contains(q) == true) ||
                    (n.contentDescription?.toString()?.lowercase()?.contains(q) == true)
            } ?: return false
            return clickUp(node)
        }

        /** Types [text] into the focused (or first) editable field on screen. */
        fun typeText(text: String): Boolean {
            val root = instance?.rootInActiveWindow ?: return false
            val field = root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
                ?: findNode(root) { it.isEditable } ?: return false
            val args = android.os.Bundle().apply {
                putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text)
            }
            return field.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
        }

        /** Visible text on screen (so the AI can "see" what's there). */
        fun screenText(max: Int = 60): List<String> {
            val root = instance?.rootInActiveWindow ?: return emptyList()
            val out = ArrayList<String>()
            fun walk(n: AccessibilityNodeInfo?) {
                if (n == null || out.size >= max) return
                val t = (n.text ?: n.contentDescription)?.toString()?.trim()
                if (!t.isNullOrEmpty() && t.length < 200) out.add(t)
                for (i in 0 until n.childCount) walk(n.getChild(i))
            }
            walk(root)
            return out.distinct()
        }

        private fun findNode(n: AccessibilityNodeInfo?, match: (AccessibilityNodeInfo) -> Boolean): AccessibilityNodeInfo? {
            if (n == null) return null
            if (n.isVisibleToUser && match(n)) return n
            for (i in 0 until n.childCount) findNode(n.getChild(i), match)?.let { return it }
            return null
        }

        private fun clickUp(node: AccessibilityNodeInfo): Boolean {
            var cur: AccessibilityNodeInfo? = node
            while (cur != null) {
                if (cur.isClickable) return cur.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                cur = cur.parent
            }
            return false
        }
    }

    private val main = Handler(Looper.getMainLooper())

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onDestroy() {
        instance = null
        super.onDestroy()
    }

    override fun onInterrupt() {}

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val pkg = autoSendPkg ?: return
        if (System.currentTimeMillis() > autoSendUntil) { autoSendPkg = null; return }
        if (event?.packageName?.toString() != pkg) return
        // give the chat a moment to finish loading the pre-filled text, then tap Send
        main.postDelayed({ trySend(pkg) }, 600)
    }

    private fun trySend(pkg: String) {
        if (autoSendPkg != pkg) return
        val root = rootInActiveWindow ?: return
        val byId = listOf("$pkg:id/send", "$pkg:id/send_btn", "$pkg:id/fab")
            .asSequence()
            .flatMap { id -> root.findAccessibilityNodeInfosByViewId(id).asSequence() }
            .firstOrNull { it.isVisibleToUser && it.isEnabled }
        val target = byId ?: findNode(root) { n ->
            n.isVisibleToUser && n.contentDescription?.toString()?.equals("Send", ignoreCase = true) == true
        }
        if (target != null && clickUp(target)) {
            autoSendPkg = null
        }
    }
}
