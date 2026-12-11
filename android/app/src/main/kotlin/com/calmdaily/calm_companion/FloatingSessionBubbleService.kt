package com.calmdaily.calm_companion

import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.annotation.Keep
import kotlin.math.abs

/**
 * Compact pill-shaped floating widget shown while a limited app is open:
 * [App Icon]  [5m]  [Relock (+0.5) | End]
 */
@Keep
class FloatingSessionBubbleService : Service() {
    companion object {
        const val ACTION_SHOW = "com.calmdaily.calm_companion.BUBBLE_SHOW"
        const val ACTION_HIDE = "com.calmdaily.calm_companion.BUBBLE_HIDE"

        const val EXTRA_PACKAGE = "packageName"
        const val EXTRA_METHOD = "method"
        const val EXTRA_TIME_TEXT = "timeText"
        const val EXTRA_ACTION_TEXT = "actionText"

        private const val KEY_PILL_X = "floating_pill_x"
        private const val KEY_PILL_Y = "floating_pill_y"

        @Volatile
        private var isRunning = false

        fun showCompactPill(
            context: Context,
            packageName: String,
            method: String,
            timeText: String,
            actionText: String
        ) {
            if (!Settings.canDrawOverlays(context)) return
            val intent = Intent(context, FloatingSessionBubbleService::class.java).apply {
                action = ACTION_SHOW
                putExtra(EXTRA_PACKAGE, packageName)
                putExtra(EXTRA_METHOD, method)
                putExtra(EXTRA_TIME_TEXT, timeText)
                putExtra(EXTRA_ACTION_TEXT, actionText)
            }
            try {
                context.startService(intent)
            } catch (_: Exception) {
            }
        }

        // Fix pill flicker: send ACTION_HIDE instead of stopService() so show/hide intents
        // serialize cleanly in onStartCommand without racing service teardown vs creation.
        fun hide(context: Context) {
            if (!isRunning) return
            val intent = Intent(context, FloatingSessionBubbleService::class.java).apply {
                action = ACTION_HIDE
            }
            try {
                context.startService(intent)
            } catch (_: Exception) {
                try {
                    context.stopService(Intent(context, FloatingSessionBubbleService::class.java))
                } catch (_: Exception) {
                }
            }
        }
    }

    private var windowManager: WindowManager? = null
    private var rootPill: LinearLayout? = null
    private var iconView: ImageView? = null
    private var timeTv: TextView? = null
    private var actionBtn: TextView? = null
    private var params: WindowManager.LayoutParams? = null

    private var activePackage = ""
    private var activeMethod = "mindfulPause"
    private var lastTimeText = ""
    private var lastActionText = ""

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        isRunning = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_HIDE || !Settings.canDrawOverlays(this)) {
            removePill()
            stopSelf()
            return START_NOT_STICKY
        }

        val newPkg = intent?.getStringExtra(EXTRA_PACKAGE) ?: activePackage
        activeMethod = intent?.getStringExtra(EXTRA_METHOD) ?: activeMethod
        val timeText = intent?.getStringExtra(EXTRA_TIME_TEXT) ?: "5m"
        val actionText = intent?.getStringExtra(EXTRA_ACTION_TEXT) ?: "Relock (+0.5)"

        // Update existing view in place without recreating or calling updateViewLayout.
        if (rootPill == null) {
            activePackage = newPkg
            createCompactPill()
        } else {
            if (rootPill?.visibility != View.VISIBLE) {
                rootPill?.visibility = View.VISIBLE
            }
            if (newPkg != activePackage) {
                activePackage = newPkg
                updateAppIcon()
            }
        }

        if (timeText != lastTimeText) {
            lastTimeText = timeText
            timeTv?.text = timeText
        }
        if (actionText != lastActionText) {
            lastActionText = actionText
            actionBtn?.text = actionText
        }
        return START_NOT_STICKY
    }

    private fun px(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun createCompactPill() {
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val savedX = prefs.getInt(KEY_PILL_X, px(16))
        val savedY = prefs.getInt(KEY_PILL_Y, px(140))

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
            gravity = Gravity.TOP or Gravity.LEFT
            x = savedX
            y = savedY
        }

        val pill = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_LTR
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#E61A1C21"))
                setStroke(px(1), Color.parseColor("#2E313A"))
                cornerRadius = px(28).toFloat()
            }
            setPadding(px(10), px(7), px(8), px(7))
        }

        val icon = ImageView(this).apply {
            scaleType = ImageView.ScaleType.FIT_CENTER
        }
        iconView = icon
        pill.addView(
            icon,
            LinearLayout.LayoutParams(px(26), px(26)).apply {
                marginEnd = px(10)
            }
        )
        updateAppIcon()

        val time = TextView(this).apply {
            textSize = 14.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        }
        timeTv = time
        pill.addView(
            time,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginEnd = px(10)
            }
        )

        val btn = TextView(this).apply {
            textSize = 13.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#292C35"))
                cornerRadius = px(22).toFloat()
            }
            setPadding(px(14), px(7), px(14), px(7))
            filterTouchesWhenObscured = true
            setOnClickListener {
                onActionButtonClicked()
            }
        }
        actionBtn = btn
        pill.addView(btn)

        // Make the pill body draggable while leaving actionBtn clickable
        val screenW = resources.displayMetrics.widthPixels
        val screenH = resources.displayMetrics.heightPixels
        var initX = 0
        var initY = 0
        var touchX = 0f
        var touchY = 0f
        var moved = false

        pill.setOnTouchListener { _, event ->
            val lp = params ?: return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initX = lp.x
                    initY = lp.y
                    touchX = event.rawX
                    touchY = event.rawY
                    moved = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - touchX).toInt()
                    val dy = (event.rawY - touchY).toInt()
                    if (abs(dx) > 6 || abs(dy) > 6) moved = true
                    lp.x = (initX + dx).coerceIn(0, (screenW - px(160)).coerceAtLeast(0))
                    lp.y = (initY + dy).coerceIn(px(24), (screenH - px(90)).coerceAtLeast(px(24)))
                    try {
                        windowManager?.updateViewLayout(pill, lp)
                    } catch (_: Exception) {
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (moved) {
                        prefs.edit()
                            .putInt(KEY_PILL_X, lp.x)
                            .putInt(KEY_PILL_Y, lp.y)
                            .apply()
                    }
                    true
                }
                else -> false
            }
        }

        rootPill = pill
        try {
            windowManager?.addView(pill, params)
        } catch (_: Exception) {
        }
    }

    private fun updateAppIcon() {
        val iv = iconView ?: return
        if (activePackage.isBlank()) {
            iv.setImageResource(R.mipmap.ic_launcher)
            return
        }
        try {
            val drawable = packageManager.getApplicationIcon(activePackage)
            iv.setImageDrawable(drawable)
        } catch (_: Exception) {
            iv.setImageResource(R.mipmap.ic_launcher)
        }
    }

    private fun onActionButtonClicked() {
        if (activeMethod == "mindfulPause") {
            val endIntent = Intent(
                this,
                WellbeingMonitorService::class.java
            ).apply {
                action = WellbeingMonitorService.ACTION_END_SESSION
                putExtra(WellbeingMonitorService.EXTRA_SESSION_PKG, activePackage)
            }
            try {
                startService(endIntent)
            } catch (_: Exception) {
            }
        } else {
            val home = Intent(Intent.ACTION_MAIN).apply {
                addCategory(Intent.CATEGORY_HOME)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            try {
                startActivity(home)
            } catch (_: Exception) {
            }
        }
        removePill()
        stopSelf()
    }

    private fun removePill() {
        rootPill?.let {
            try {
                windowManager?.removeView(it)
            } catch (_: Exception) {
            }
        }
        rootPill = null
        lastTimeText = ""
        lastActionText = ""
    }

    override fun onDestroy() {
        isRunning = false
        removePill()
        super.onDestroy()
    }
}
