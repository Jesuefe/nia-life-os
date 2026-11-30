package com.viarnex.nia

import android.annotation.SuppressLint
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.abs

/**
 * Feature 3 — pop-ups on the phone.
 *  - A floating Nia bubble that stays on top of every app (drag it, tap it to open Nia).
 *  - Pop-up cards that slide in at the top of the screen over whatever app is open.
 * Requires "Display over other apps" (SYSTEM_ALERT_WINDOW).
 */
class NiaOverlayService : Service() {

    companion object {
        const val ACTION_SHOW_BUBBLE = "nia.overlay.SHOW_BUBBLE"
        const val ACTION_HIDE_BUBBLE = "nia.overlay.HIDE_BUBBLE"
        const val ACTION_POPUP = "nia.overlay.POPUP"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_SECONDS = "seconds"
        private const val FG_ID = 4201

        // Brand placeholders until the new identity is picked
        private val INK = Color.parseColor("#1F1B16")
        private val CREAM = Color.parseColor("#FBF6EE")
        private val ACCENT = Color.parseColor("#E2724A")

        @Volatile var bubbleVisible = false
            private set

        fun canDraw(context: Context): Boolean =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(context)

        fun send(context: Context, intent: Intent) {
            intent.setClass(context, NiaOverlayService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(intent)
            else context.startService(intent)
        }
    }

    private lateinit var wm: WindowManager
    private val main = Handler(Looper.getMainLooper())
    private var bubble: View? = null
    private var card: View? = null
    private var hideCard: Runnable? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        goForeground()
        if (!canDraw(this)) { stopIfIdle(); return START_NOT_STICKY }
        when (intent?.action) {
            ACTION_SHOW_BUBBLE -> showBubble()
            ACTION_HIDE_BUBBLE -> removeBubble()
            ACTION_POPUP -> showCard(
                intent.getStringExtra(EXTRA_TITLE) ?: "Nia",
                intent.getStringExtra(EXTRA_BODY) ?: "",
                intent.getIntExtra(EXTRA_SECONDS, 6)
            )
        }
        stopIfIdle()
        return START_NOT_STICKY
    }

    private fun goForeground() {
        val n = Notifier.bubbleNotification(this)
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(FG_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(FG_ID, n)
        }
    }

    private fun overlayType(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun openApp() {
        startActivity(Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        })
    }

    // ---------- Floating bubble ----------

    @SuppressLint("ClickableViewAccessibility")
    private fun showBubble() {
        if (bubble != null) return
        val size = dp(58)
        val view = TextView(this).apply {
            text = "N"
            gravity = Gravity.CENTER
            setTextColor(CREAM)
            textSize = 24f
            typeface = Typeface.create("serif", Typeface.BOLD)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(INK)
                setStroke(dp(3), ACCENT)
            }
            elevation = dp(6).toFloat()
        }
        val lp = WindowManager.LayoutParams(
            size, size, overlayType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = resources.displayMetrics.widthPixels - size - dp(12)
            y = resources.displayMetrics.heightPixels / 3
        }

        var startX = 0; var startY = 0; var touchX = 0f; var touchY = 0f; var moved = false
        view.setOnTouchListener { v, e ->
            when (e.action) {
                MotionEvent.ACTION_DOWN -> {
                    startX = lp.x; startY = lp.y; touchX = e.rawX; touchY = e.rawY; moved = false; true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (e.rawX - touchX).toInt(); val dy = (e.rawY - touchY).toInt()
                    if (abs(dx) > dp(4) || abs(dy) > dp(4)) moved = true
                    lp.x = startX + dx; lp.y = startY + dy
                    wm.updateViewLayout(v, lp); true
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved) openApp() else {
                        // snap to nearest edge
                        val w = resources.displayMetrics.widthPixels
                        lp.x = if (lp.x + size / 2 < w / 2) dp(8) else w - size - dp(8)
                        wm.updateViewLayout(v, lp)
                    }
                    true
                }
                else -> false
            }
        }
        wm.addView(view, lp)
        bubble = view
        bubbleVisible = true
    }

    private fun removeBubble() {
        bubble?.let { runCatching { wm.removeView(it) } }
        bubble = null
        bubbleVisible = false
    }

    // ---------- Pop-up card ----------

    private fun showCard(title: String, body: String, seconds: Int) {
        removeCard()
        val view = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(18), dp(14), dp(18), dp(14))
            background = GradientDrawable().apply {
                cornerRadius = dp(20).toFloat()
                setColor(CREAM)
                setStroke(dp(1), ACCENT)
            }
            elevation = dp(10).toFloat()
            addView(TextView(context).apply {
                text = "Nia · $title"
                setTextColor(INK)
                textSize = 15f
                typeface = Typeface.DEFAULT_BOLD
            })
            if (body.isNotBlank()) addView(TextView(context).apply {
                text = body
                setTextColor(INK)
                textSize = 14f
                setPadding(0, dp(4), 0, 0)
            })
            setOnClickListener { removeCard(); openApp(); stopIfIdle() }
        }
        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP
            y = dp(36)
            horizontalMargin = 0.04f
        }
        view.alpha = 0f
        view.translationY = -dp(40).toFloat()
        wm.addView(view, lp)
        view.animate().alpha(1f).translationY(0f).setDuration(220).start()
        card = view
        hideCard = Runnable { removeCard(); stopIfIdle() }.also {
            main.postDelayed(it, seconds.coerceIn(2, 30) * 1000L)
        }
    }

    private fun removeCard() {
        hideCard?.let { main.removeCallbacks(it) }
        hideCard = null
        card?.let { runCatching { wm.removeView(it) } }
        card = null
    }

    private fun stopIfIdle() {
        if (bubble == null && card == null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) stopForeground(STOP_FOREGROUND_REMOVE)
            else @Suppress("DEPRECATION") stopForeground(true)
            stopSelf()
        }
    }

    override fun onDestroy() {
        removeCard()
        removeBubble()
        super.onDestroy()
    }
}
