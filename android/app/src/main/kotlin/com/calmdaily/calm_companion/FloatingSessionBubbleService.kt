package com.calmdaily.calm_companion

import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/**
 * Edge-docked draggable session indicator bubble shown over a Mindful Pause
 * app while a session is active and SYSTEM_ALERT_WINDOW is granted.
 */
class FloatingSessionBubbleService : Service() {
    companion object {
        const val ACTION_SHOW = "com.calmdaily.calm_companion.BUBBLE_SHOW"
        const val ACTION_HIDE = "com.calmdaily.calm_companion.BUBBLE_HIDE"
        const val EXTRA_PACKAGE = "packageName"
        const val EXTRA_REMAINING_SEC = "remainingSec"
        const val EXTRA_REMAINING_SESSIONS = "remainingSessions"

        fun show(
            context: Context,
            packageName: String,
            remainingSec: Int,
            remainingSessions: String
        ) {
            if (!Settings.canDrawOverlays(context)) return
            val intent = Intent(context, FloatingSessionBubbleService::class.java).apply {
                action = ACTION_SHOW
                putExtra(EXTRA_PACKAGE, packageName)
                putExtra(EXTRA_REMAINING_SEC, remainingSec)
                putExtra(EXTRA_REMAINING_SESSIONS, remainingSessions)
            }
            try {
                context.startService(intent)
            } catch (_: Exception) {
            }
        }

        fun hide(context: Context) {
            try {
                context.stopService(Intent(context, FloatingSessionBubbleService::class.java))
            } catch (_: Exception) {
            }
        }
    }

    private var windowManager: WindowManager? = null
    private var rootView: LinearLayout? = null
    private var expandedPanel: LinearLayout? = null
    private var arrowView: TextView? = null
    private var timerText: TextView? = null
    private var sessionsText: TextView? = null
    private var params: WindowManager.LayoutParams? = null
    private var isExpanded = false
    private var activePackage = ""

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_HIDE || !Settings.canDrawOverlays(this)) {
            removeBubble()
            stopSelf()
            return START_NOT_STICKY
        }

        activePackage = intent?.getStringExtra(EXTRA_PACKAGE) ?: activePackage
        val remSec = intent?.getIntExtra(EXTRA_REMAINING_SEC, 0) ?: 0
        val remSessions = intent?.getStringExtra(EXTRA_REMAINING_SESSIONS) ?: ""

        if (rootView == null) {
            createBubble()
        }
        val mins = remSec / 60
        val secs = remSec % 60
        timerText?.text = String.format("%02d:%02d", mins, secs)
        sessionsText?.text = remSessions
        return START_NOT_STICKY
    }

    private fun createBubble() {
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val dp = resources.displayMetrics.density
        fun px(v: Int): Int = (v * dp).toInt()

        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.END
            x = 0
            y = px(180)
        }

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#E61C1B29"))
                cornerRadius = px(26).toFloat()
            }
            setPadding(px(10), px(8), px(10), px(8))
        }

        val arrow = TextView(this).apply {
            text = "◀"
            textSize = 14f
            setTextColor(Color.WHITE)
            setPadding(px(4), px(4), px(4), px(4))
        }
        arrowView = arrow

        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            visibility = View.GONE
            setPadding(px(10), px(4), px(6), px(4))
        }

        val timeTv = TextView(this).apply {
            textSize = 16f
            setTextColor(Color.parseColor("#B388FF"))
            gravity = Gravity.CENTER
        }
        timerText = timeTv

        val sessTv = TextView(this).apply {
            textSize = 11f
            setTextColor(Color.parseColor("#CBD5E1"))
            gravity = Gravity.CENTER
        }
        sessionsText = sessTv

        val endBtn = Button(this).apply {
            text = "End"
            textSize = 11f
            setAllCaps(false)
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#D91E18"))
                cornerRadius = px(18).toFloat()
            }
            setPadding(px(10), px(2), px(10), px(2))
            setOnClickListener {
                val endIntent = Intent(this@FloatingSessionBubbleService, WellbeingMonitorService::class.java).apply {
                    action = WellbeingMonitorService.ACTION_END_SESSION
                    putExtra(WellbeingMonitorService.EXTRA_SESSION_PKG, activePackage)
                }
                try {
                    startService(endIntent)
                } catch (_: Exception) {
                }
                removeBubble()
                stopSelf()
            }
        }

        panel.addView(timeTv)
        panel.addView(sessTv)
        panel.addView(endBtn)
        expandedPanel = panel

        container.addView(arrow)
        container.addView(panel)

        var initialY = 0
        var initialTouchY = 0f
        var moved = false
        container.setOnTouchListener { _, event ->
            val lp = params ?: return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialY = lp.y
                    initialTouchY = event.rawY
                    moved = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dy = (event.rawY - initialTouchY).toInt()
                    if (kotlin.math.abs(dy) > 8) moved = true
                    lp.y = initialY + dy
                    windowManager?.updateViewLayout(container, lp)
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved) {
                        isExpanded = !isExpanded
                        expandedPanel?.visibility = if (isExpanded) View.VISIBLE else View.GONE
                        arrowView?.text = if (isExpanded) "▶" else "◀"
                        windowManager?.updateViewLayout(container, lp)
                    }
                    true
                }
                else -> false
            }
        }

        rootView = container
        try {
            windowManager?.addView(container, params)
        } catch (_: Exception) {
        }
    }

    private fun removeBubble() {
        rootView?.let {
            try {
                windowManager?.removeView(it)
            } catch (_: Exception) {
            }
        }
        rootView = null
    }

    override fun onDestroy() {
        removeBubble()
        super.onDestroy()
    }
}
