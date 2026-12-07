package com.calmdaily.calm_companion

import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.Typeface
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
import androidx.annotation.Keep
import java.util.Locale
import kotlin.math.abs

/**
 * Edge-docked slim vertical tab bubble for all 4 Digital Wellbeing limit methods.
 * Flat on the screen-edge side, rounded on the outer side, vertically draggable,
 * and snaps horizontally across the screen midline with persistent position.
 */
@Keep
class FloatingSessionBubbleService : Service() {
    companion object {
        const val ACTION_SHOW = "com.calmdaily.calm_companion.BUBBLE_SHOW"
        const val ACTION_HIDE = "com.calmdaily.calm_companion.BUBBLE_HIDE"

        const val EXTRA_PACKAGE = "packageName"
        const val EXTRA_METHOD = "method"
        const val EXTRA_REMAINING_SEC = "remainingSec"
        const val EXTRA_TOTAL_SEC = "totalSec"
        const val EXTRA_PRIMARY_LABEL = "primaryLabel"
        const val EXTRA_SECONDARY_LABEL = "secondaryLabel"
        const val EXTRA_HINT_LABEL = "hintLabel"
        const val EXTRA_LAUNCH_USED = "launchUsed"
        const val EXTRA_LAUNCH_ALLOWED = "launchAllowed"

        private const val KEY_BUBBLE_SIDE = "bubble_dock_side"
        private const val KEY_BUBBLE_Y = "bubble_dock_y"

        fun showForRule(
            context: Context,
            packageName: String,
            method: String,
            remainingSec: Int,
            totalSec: Int,
            primaryLabel: String,
            secondaryLabel: String = "",
            hintLabel: String = "",
            launchUsed: Int = 0,
            launchAllowed: Int = 0
        ) {
            if (!Settings.canDrawOverlays(context)) return
            val intent = Intent(context, FloatingSessionBubbleService::class.java).apply {
                action = ACTION_SHOW
                putExtra(EXTRA_PACKAGE, packageName)
                putExtra(EXTRA_METHOD, method)
                putExtra(EXTRA_REMAINING_SEC, remainingSec)
                putExtra(EXTRA_TOTAL_SEC, totalSec)
                putExtra(EXTRA_PRIMARY_LABEL, primaryLabel)
                putExtra(EXTRA_SECONDARY_LABEL, secondaryLabel)
                putExtra(EXTRA_HINT_LABEL, hintLabel)
                putExtra(EXTRA_LAUNCH_USED, launchUsed)
                putExtra(EXTRA_LAUNCH_ALLOWED, launchAllowed)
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
    private var rootRow: LinearLayout? = null
    private var tabView: LinearLayout? = null
    private var chevronView: TextView? = null
    private var expandedPanel: LinearLayout? = null
    private var ringView: RingProgressView? = null
    private var dotsRow: LinearLayout? = null
    private var primaryTv: TextView? = null
    private var secondaryTv: TextView? = null
    private var hintTv: TextView? = null
    private var endBtn: Button? = null
    private var params: WindowManager.LayoutParams? = null

    private var isExpanded = false
    private var dockSide = "left" // "left" or "right"
    private var activePackage = ""
    private var activeMethod = "mindfulPause"

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_HIDE || !Settings.canDrawOverlays(this)) {
            removeBubble()
            stopSelf()
            return START_NOT_STICKY
        }

        activePackage = intent?.getStringExtra(EXTRA_PACKAGE) ?: activePackage
        activeMethod = intent?.getStringExtra(EXTRA_METHOD) ?: activeMethod
        val remSec = intent?.getIntExtra(EXTRA_REMAINING_SEC, 0) ?: 0
        val totalSec = intent?.getIntExtra(EXTRA_TOTAL_SEC, 1) ?: 1
        val primary = intent?.getStringExtra(EXTRA_PRIMARY_LABEL) ?: ""
        val secondary = intent?.getStringExtra(EXTRA_SECONDARY_LABEL) ?: ""
        val hint = intent?.getStringExtra(EXTRA_HINT_LABEL) ?: ""
        val launchUsed = intent?.getIntExtra(EXTRA_LAUNCH_USED, 0) ?: 0
        val launchAllowed = intent?.getIntExtra(EXTRA_LAUNCH_ALLOWED, 0) ?: 0

        if (rootRow == null) {
            createBubble()
        }
        bindContent(
            method = activeMethod,
            remSec = remSec,
            totalSec = totalSec,
            primary = primary,
            secondary = secondary,
            hint = hint,
            launchUsed = launchUsed,
            launchAllowed = launchAllowed
        )
        return START_NOT_STICKY
    }

    private fun px(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun createBubble() {
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        dockSide = prefs.getString(KEY_BUBBLE_SIDE, "left") ?: "left"
        val savedY = prefs.getInt(KEY_BUBBLE_Y, px(200))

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
            gravity = Gravity.TOP or if (dockSide == "left") Gravity.LEFT else Gravity.RIGHT
            x = 0
            y = savedY
        }

        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_LTR
        }

        val tab = LinearLayout(this).apply {
            gravity = Gravity.CENTER
            minimumWidth = px(26)
            minimumHeight = px(58)
            setPadding(px(6), px(12), px(6), px(12))
        }
        tabView = tab

        val chevron = TextView(this).apply {
            textSize = 16f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        }
        chevronView = chevron
        tab.addView(chevron)

        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            visibility = View.GONE
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#F0131722"))
                setStroke(px(1), Color.parseColor("#334155"))
                cornerRadius = px(22).toFloat()
            }
            setPadding(px(14), px(12), px(14), px(12))
        }
        expandedPanel = panel

        val ring = RingProgressView(this)
        ringView = ring
        panel.addView(
            ring,
            LinearLayout.LayoutParams(px(64), px(64)).apply { bottomMargin = px(8) }
        )

        val dots = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            visibility = View.GONE
        }
        dotsRow = dots
        panel.addView(
            dots,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = px(8) }
        )

        val pTv = TextView(this).apply {
            textSize = 13f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#F1F5F9"))
            gravity = Gravity.CENTER
        }
        primaryTv = pTv
        panel.addView(pTv)

        val sTv = TextView(this).apply {
            textSize = 11.5f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = Gravity.CENTER
            setPadding(0, px(2), 0, px(4))
        }
        secondaryTv = sTv
        panel.addView(sTv)

        val hTv = TextView(this).apply {
            textSize = 10.5f
            setTextColor(Color.parseColor("#A5B4FC"))
            gravity = Gravity.CENTER
            visibility = View.GONE
            setPadding(0, px(2), 0, px(6))
        }
        hintTv = hTv
        panel.addView(hTv)

        val endButton = Button(this).apply {
            text = "إنهاء الجلسة"
            textSize = 11.5f
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#DC2626"))
                cornerRadius = px(20).toFloat()
            }
            setPadding(px(14), px(4), px(14), px(4))
            visibility = View.GONE
            setOnClickListener {
                val endIntent = Intent(
                    this@FloatingSessionBubbleService,
                    WellbeingMonitorService::class.java
                ).apply {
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
        endBtn = endButton
        panel.addView(endButton)

        rootRow = row
        applyDockSideVisuals()

        val screenWidth = resources.displayMetrics.widthPixels
        val screenHeight = resources.displayMetrics.heightPixels
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f
        var moved = false

        tab.setOnTouchListener { _, event ->
            val lp = params ?: return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialY = lp.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    moved = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - initialTouchX
                    val dy = event.rawY - initialTouchY
                    if (abs(dx) > 10 || abs(dy) > 10) moved = true
                    lp.y = (initialY + dy.toInt()).clampY(px(40), screenHeight - px(140))

                    val desiredSide = if (event.rawX < screenWidth / 2f) "left" else "right"
                    if (desiredSide != dockSide) {
                        dockSide = desiredSide
                        lp.gravity = Gravity.TOP or
                            if (dockSide == "left") Gravity.LEFT else Gravity.RIGHT
                        applyDockSideVisuals()
                    }
                    try {
                        windowManager?.updateViewLayout(row, lp)
                    } catch (_: Exception) {
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved) {
                        isExpanded = !isExpanded
                        expandedPanel?.visibility = if (isExpanded) View.VISIBLE else View.GONE
                        updateChevronText()
                        try {
                            windowManager?.updateViewLayout(row, lp)
                        } catch (_: Exception) {
                        }
                    } else {
                        prefs.edit()
                            .putString(KEY_BUBBLE_SIDE, dockSide)
                            .putInt(KEY_BUBBLE_Y, lp.y)
                            .apply()
                    }
                    true
                }
                else -> false
            }
        }

        try {
            windowManager?.addView(row, params)
        } catch (_: Exception) {
        }
    }

    private fun Int.clampY(minV: Int, maxV: Int): Int =
        if (this < minV) minV else if (this > maxV) maxV else this

    private fun applyDockSideVisuals() {
        val row = rootRow ?: return
        val tab = tabView ?: return
        val panel = expandedPanel ?: return

        val r = px(20).toFloat()
        // Flat against the screen edge side, rounded on the outer side
        val radii = if (dockSide == "left") {
            floatArrayOf(0f, 0f, r, r, r, r, 0f, 0f)
        } else {
            floatArrayOf(r, r, 0f, 0f, 0f, 0f, r, r)
        }
        tab.background = GradientDrawable().apply {
            setColor(Color.parseColor("#D96E5CF6"))
            cornerRadii = radii
        }

        row.removeAllViews()
        val panelLp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            if (dockSide == "left") marginStart = px(6) else marginEnd = px(6)
        }
        val tabLp = LinearLayout.LayoutParams(px(26), px(58))
        if (dockSide == "left") {
            row.addView(tab, tabLp)
            row.addView(panel, panelLp)
        } else {
            row.addView(panel, panelLp)
            row.addView(tab, tabLp)
        }
        updateChevronText()
    }

    private fun updateChevronText() {
        chevronView?.text = if (dockSide == "left") {
            if (isExpanded) "‹" else "›"
        } else {
            if (isExpanded) "›" else "‹"
        }
    }

    private fun bindContent(
        method: String,
        remSec: Int,
        totalSec: Int,
        primary: String,
        secondary: String,
        hint: String,
        launchUsed: Int,
        launchAllowed: Int
    ) {
        primaryTv?.text = primary
        secondaryTv?.text = secondary
        secondaryTv?.visibility = if (secondary.isNotBlank()) View.VISIBLE else View.GONE

        if (method == "launchCount") {
            ringView?.visibility = View.GONE
            dotsRow?.visibility = View.VISIBLE
            dotsRow?.removeAllViews()
            val dotCount = launchAllowed.coerceIn(1, 10)
            val usedMapped = if (launchAllowed > 10) {
                ((launchUsed.toFloat() / launchAllowed.toFloat()) * 10).toInt().coerceIn(0, 10)
            } else {
                launchUsed.coerceIn(0, dotCount)
            }
            for (i in 0 until dotCount) {
                val dot = View(this).apply {
                    background = GradientDrawable().apply {
                        shape = GradientDrawable.OVAL
                        setColor(
                            if (i < usedMapped) {
                                Color.parseColor("#7C6AF2")
                            } else {
                                Color.parseColor("#334155")
                            }
                        )
                    }
                }
                dotsRow?.addView(
                    dot,
                    LinearLayout.LayoutParams(px(9), px(9)).apply {
                        marginStart = px(3)
                        marginEnd = px(3)
                    }
                )
            }
            hintTv?.visibility = View.GONE
            endBtn?.visibility = View.GONE
        } else {
            dotsRow?.visibility = View.GONE
            ringView?.visibility = View.VISIBLE
            val safeTotal = totalSec.coerceAtLeast(1)
            val ratio = (remSec.toFloat() / safeTotal.toFloat()).coerceIn(0f, 1f)
            val mins = remSec / 60
            val secs = remSec % 60
            val label = if (mins >= 60) {
                "${mins / 60}h${mins % 60}m"
            } else {
                String.format(Locale.US, "%02d:%02d", mins, secs)
            }
            ringView?.updateProgress(ratio, label)

            if (method == "mindfulPause") {
                hintTv?.text = hint
                hintTv?.visibility = if (hint.isNotBlank()) View.VISIBLE else View.GONE
                endBtn?.visibility = View.VISIBLE
            } else {
                hintTv?.visibility = View.GONE
                endBtn?.visibility = View.GONE
            }
        }
    }

    private fun removeBubble() {
        rootRow?.let {
            try {
                windowManager?.removeView(it)
            } catch (_: Exception) {
            }
        }
        rootRow = null
    }

    override fun onDestroy() {
        removeBubble()
        super.onDestroy()
    }

    private class RingProgressView(context: Context) : View(context) {
        private var fraction: Float = 1f
        private var centerLabel: String = "00:00"
        private val rect = RectF()

        private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 10f
            color = Color.parseColor("#2A3042")
        }
        private val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 10f
            strokeCap = Paint.Cap.ROUND
            color = Color.parseColor("#8B7CF6")
        }
        private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 28f
            typeface = Typeface.DEFAULT_BOLD
            textAlign = Paint.Align.CENTER
        }

        fun updateProgress(progress: Float, label: String) {
            fraction = progress.coerceIn(0f, 1f)
            centerLabel = label
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val dp = resources.displayMetrics.density
            val stroke = 5f * dp
            trackPaint.strokeWidth = stroke
            arcPaint.strokeWidth = stroke
            textPaint.textSize = 12f * dp

            val pad = stroke / 2f + 2f
            rect.set(pad, pad, width - pad, height - pad)
            canvas.drawArc(rect, 0f, 360f, false, trackPaint)
            canvas.drawArc(rect, -90f, 360f * fraction, false, arcPaint)

            val fm = textPaint.fontMetrics
            val textY = height / 2f - (fm.ascent + fm.descent) / 2f
            canvas.drawText(centerLabel, width / 2f, textY, textPaint)
        }
    }
}
