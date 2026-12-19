package com.calmdaily.calm_companion

import android.animation.ObjectAnimator
import android.animation.PropertyValuesHolder
import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.CountDownTimer
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.animation.AccelerateDecelerateInterpolator
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONObject
import java.util.Locale

class WellbeingOverlayActivity : Activity() {
    companion object {
        const val EXTRA_MODE = "mode"
        const val EXTRA_PACKAGE = "packageName"
        const val EXTRA_APP_NAME = "appName"
        const val EXTRA_CAN_EXTEND = "canExtend"
        const val EXTRA_IS_FOCUS_LOCK = "isFocusLock"
        const val EXTRA_PAUSE_SECONDS = "pauseSeconds"
        const val EXTRA_SESSION_MINUTES = "sessionMinutes"
        const val EXTRA_SESSIONS_PER_DAY = "sessionsPerDay"
        const val EXTRA_SESSIONS_USED = "sessionsUsed"
        const val EXTRA_UNLOCK_TEXT = "unlockText"
        const val EXTRA_UNLOCK_AT_MS = "unlockAtMs"
        const val EXTRA_SESSION_COST = "sessionCost"
        const val EXTRA_MOTIVATIONAL_TEXT = "motivationalText"

        @Volatile
        var isCurrentlyVisible: Boolean = false
    }

    private var timer: CountDownTimer? = null
    private var breathingAnim: ObjectAnimator? = null
    private var targetPkg: String = ""
    private var mode: String = "pause"
    private var completedEnterSession: Boolean = false
    private var notifiedClosed: Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        renderFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            setIntent(intent)
            renderFromIntent(intent)
        }
    }

    private fun renderFromIntent(intent: Intent) {
        timer?.cancel()
        breathingAnim?.cancel()

        mode = intent.getStringExtra(EXTRA_MODE) ?: "pause"
        targetPkg = intent.getStringExtra(EXTRA_PACKAGE) ?: ""
        completedEnterSession = false
        notifiedClosed = false
        WellbeingMonitorService.notifyOverlayActive(
            context = this,
            active = true,
            targetPkg = targetPkg,
            enteredSession = false
        )
        val appName = intent.getStringExtra(EXTRA_APP_NAME) ?: targetPkg
        val canExtend = intent.getBooleanExtra(EXTRA_CAN_EXTEND, false)
        val isFocusLock = intent.getBooleanExtra(EXTRA_IS_FOCUS_LOCK, false)
        val pauseSeconds = intent.getIntExtra(EXTRA_PAUSE_SECONDS, 5).coerceAtLeast(1)
        val sessionMinutes = intent.getIntExtra(EXTRA_SESSION_MINUTES, 5).coerceAtLeast(1)
        val sessionsPerDay = intent.getIntExtra(EXTRA_SESSIONS_PER_DAY, 10).coerceAtLeast(1)
        val sessionsUsed = intent.getDoubleExtra(EXTRA_SESSIONS_USED, 0.0).coerceAtLeast(0.0)
        val sessionCost = intent.getDoubleExtra(EXTRA_SESSION_COST, 1.0).coerceIn(0.1, 1.0)
        val unlockText = intent.getStringExtra(EXTRA_UNLOCK_TEXT) ?: "تفتح غدًا"
        val unlockAtMs = intent.getLongExtra(EXTRA_UNLOCK_AT_MS, 0L)
        val motivationalText = intent.getStringExtra(EXTRA_MOTIVATIONAL_TEXT)?.trim().orEmpty()

        val dp = resources.displayMetrics.density
        fun px(v: Int): Int = (v * dp).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            fitsSystemWindows = true
            setBackgroundColor(Color.parseColor("#0D1017"))
            setPadding(px(28), px(36), px(28), px(36))
            layoutDirection = View.LAYOUT_DIRECTION_RTL
        }

        if (mode == "pause") {
            renderMindfulPauseScreen(
                root = root,
                appName = appName,
                pauseSeconds = pauseSeconds,
                sessionMinutes = sessionMinutes,
                sessionsPerDay = sessionsPerDay,
                sessionsUsed = sessionsUsed,
                sessionCost = sessionCost,
                motivationalText = motivationalText,
                px = ::px
            )
        } else {
            renderCalmBlockScreen(
                root = root,
                appName = appName,
                isFocusLock = isFocusLock,
                canExtend = canExtend,
                unlockText = unlockText,
                unlockAtMs = unlockAtMs,
                motivationalText = motivationalText,
                px = ::px
            )
        }

        val scrollView = ScrollView(this).apply {
            isFillViewport = true
            setBackgroundColor(Color.parseColor("#0D1017"))
            addView(
                root,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.WRAP_CONTENT
                )
            )
        }
        setContentView(scrollView)
    }

    private fun renderCalmBlockScreen(
        root: LinearLayout,
        appName: String,
        isFocusLock: Boolean,
        canExtend: Boolean,
        unlockText: String,
        unlockAtMs: Long,
        motivationalText: String,
        px: (Int) -> Int
    ) {
        val iconFrame = FrameLayout(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#1D2233"))
                setStroke(px(2), Color.parseColor("#3B355C"))
            }
            setPadding(px(18), px(18), px(18), px(18))
        }
        val appDrawable = try {
            if (targetPkg.isNotEmpty()) packageManager.getApplicationIcon(targetPkg) else null
        } catch (_: Exception) {
            null
        }
        if (appDrawable != null) {
            val iconImg = ImageView(this).apply {
                setImageDrawable(appDrawable)
                scaleType = ImageView.ScaleType.FIT_CENTER
            }
            iconFrame.addView(iconImg, FrameLayout.LayoutParams(px(54), px(54), Gravity.CENTER))
        } else {
            val fallbackEmoji = TextView(this).apply {
                text = "🔒"
                textSize = 32f
                gravity = Gravity.CENTER
            }
            iconFrame.addView(fallbackEmoji, FrameLayout.LayoutParams(px(54), px(54), Gravity.CENTER))
        }
        root.addView(
            iconFrame,
            LinearLayout.LayoutParams(px(92), px(92)).apply { bottomMargin = px(24) }
        )

        val title = TextView(this).apply {
            text = if (isFocusLock) {
                "تطبيق «$appName» مقفل الآن"
            } else {
                "انتهى الوقت المحدد لـ «$appName»"
            }
            textSize = 23f
            setTextColor(Color.parseColor("#F1F5F9"))
            setTypeface(null, Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(12))
        }
        root.addView(title)

        val unlockTv = TextView(this).apply {
            text = if (isFocusLock) {
                "جلسة التركيز قيد التشغيل. ركّز على ما يهمك الآن."
            } else {
                unlockText
            }
            textSize = 15f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = Gravity.CENTER
            setPadding(px(16), px(10), px(16), px(10))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#171C28"))
                cornerRadius = px(20).toFloat()
            }
        }
        root.addView(
            unlockTv,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = if (motivationalText.isNotEmpty()) px(18) else px(32) }
        )

        if (motivationalText.isNotEmpty()) {
            val quoteTv = TextView(this).apply {
                text = motivationalText
                textSize = 15.5f
                setTextColor(Color.parseColor("#CBD5E1"))
                gravity = Gravity.CENTER
                setPadding(px(18), px(12), px(18), px(12))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#141926"))
                    cornerRadius = px(18).toFloat()
                }
            }
            root.addView(
                quoteTv,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { bottomMargin = px(28) }
            )
        }

        if (!isFocusLock && unlockAtMs > System.currentTimeMillis()) {
            val remaining = unlockAtMs - System.currentTimeMillis()
            timer = object : CountDownTimer(remaining, 1000L) {
                override fun onTick(millisUntilFinished: Long) {
                    val totalSecs = ((millisUntilFinished + 999) / 1000).toInt()
                    val h = totalSecs / 3600
                    val m = (totalSecs % 3600) / 60
                    val s = totalSecs % 60
                    unlockTv.text = when {
                        h > 0 -> "يُفتح بعد $h س $m د"
                        m > 0 -> "يُفتح بعد $m د $s ث"
                        else -> "يُفتح بعد $s ث"
                    }
                }

                override fun onFinish() {
                    finish()
                }
            }.start()
        }

        if (canExtend) {
            val extendBtn = Button(this).apply {
                text = "تمديد 5 دقائق (مرة واحدة اليوم)"
                textSize = 15f
                isAllCaps = false
                setTextColor(Color.parseColor("#E2E8F0"))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#1E293B"))
                    cornerRadius = px(28).toFloat()
                }
                setPadding(px(24), px(14), px(24), px(14))
                setOnClickListener {
                    val prefs = getSharedPreferences(
                        WellbeingMonitorService.PREFS_NAME,
                        Context.MODE_PRIVATE
                    )
                    prefs.edit()
                        .putString("ext_used_$targetPkg", WellbeingMonitorService.todayKey())
                        .apply()
                    finish()
                }
            }
            root.addView(
                extendBtn,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { bottomMargin = px(12) }
            )
        }

        val homeBtn = Button(this).apply {
            text = "العودة إلى الرئيسية"
            textSize = 16f
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#7C6AF2"))
                cornerRadius = px(28).toFloat()
            }
            setPadding(px(24), px(16), px(24), px(16))
            setOnClickListener { goHomeAndFinish() }
        }
        root.addView(
            homeBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )
    }

    private fun renderMindfulPauseScreen(
        root: LinearLayout,
        appName: String,
        pauseSeconds: Int,
        sessionMinutes: Int,
        sessionsPerDay: Int,
        sessionsUsed: Double,
        sessionCost: Double,
        motivationalText: String,
        px: (Int) -> Int
    ) {
        val title = TextView(this).apply {
            text = "خذ نفسًا قبل فتح «$appName»"
            textSize = 21f
            setTextColor(Color.parseColor("#F1F5F9"))
            setTypeface(null, Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(8))
        }
        root.addView(title)

        if (motivationalText.isNotEmpty()) {
            val quoteTv = TextView(this).apply {
                text = motivationalText
                textSize = 14.5f
                setTextColor(Color.parseColor("#CBD5E1"))
                gravity = Gravity.CENTER
                setPadding(px(14), px(6), px(14), px(10))
            }
            root.addView(quoteTv)
        }

        val remainingSessions = (sessionsPerDay.toDouble() - sessionsUsed).coerceAtLeast(0.0)
        val remFormatted = if (kotlin.math.abs(remainingSessions - remainingSessions.toInt()) < 0.05) {
            "${remainingSessions.toInt()}"
        } else {
            String.format(Locale.US, "%.1f", remainingSessions)
        }
        val effectiveSessionMin = ((sessionMinutes * sessionCost)).let {
            if (it < 1.0) 1 else it.toInt()
        }
        val quietSessions = TextView(this).apply {
            text = "$remFormatted/$sessionsPerDay left · ${effectiveSessionMin}m"
            textSize = 13.5f
            setTextColor(Color.parseColor("#CBD5E1"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(10))
        }
        root.addView(quietSessions)

        val dotsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutDirection = View.LAYOUT_DIRECTION_LTR
        }
        val dotCount = sessionsPerDay.coerceAtMost(12)
        val fullCount = remainingSessions.toInt().coerceIn(0, dotCount)
        val hasHalf = (remainingSessions - fullCount) >= 0.25 && fullCount < dotCount
        for (i in 0 until dotCount) {
            val fillType = when {
                i < fullCount -> 2 // full
                i == fullCount && hasHalf -> 1 // half
                else -> 0 // empty
            }
            dotsRow.addView(
                SessionDotView(this, fillType),
                LinearLayout.LayoutParams(px(10), px(10)).apply {
                    marginStart = px(3)
                    marginEnd = px(3)
                }
            )
        }
        root.addView(
            dotsRow,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = px(22) }
        )

        val circleHost = FrameLayout(this).apply {
            clipChildren = false
        }
        val haloView = View(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#338A76F9"))
                setStroke(px(2), Color.parseColor("#6E5AE6"))
            }
        }
        val innerCircle = View(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#1D1B30"))
                setStroke(px(2), Color.parseColor("#9D8BF8"))
            }
        }
        val countdownTv = TextView(this).apply {
            text = pauseSeconds.toString()
            textSize = 40f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#EDE9FE"))
            gravity = Gravity.CENTER
        }
        circleHost.addView(haloView, FrameLayout.LayoutParams(px(172), px(172), Gravity.CENTER))
        circleHost.addView(innerCircle, FrameLayout.LayoutParams(px(126), px(126), Gravity.CENTER))
        circleHost.addView(countdownTv, FrameLayout.LayoutParams(px(126), px(126), Gravity.CENTER))

        root.addView(
            circleHost,
            LinearLayout.LayoutParams(px(196), px(196)).apply { bottomMargin = px(20) }
        )

        val breathHint = TextView(this).apply {
            text = "شهيق هادئ... وزفير بطيء"
            textSize = 14f
            setTextColor(Color.parseColor("#A5B4FC"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(28))
        }
        root.addView(breathHint)

        breathingAnim = ObjectAnimator.ofPropertyValuesHolder(
            haloView,
            PropertyValuesHolder.ofFloat(View.SCALE_X, 0.92f, 1.16f),
            PropertyValuesHolder.ofFloat(View.SCALE_Y, 0.92f, 1.16f)
        ).apply {
            duration = 2800L
            repeatMode = ValueAnimator.REVERSE
            repeatCount = ValueAnimator.INFINITE
            interpolator = AccelerateDecelerateInterpolator()
            start()
        }

        val enterBtn = Button(this).apply {
            text = "دخول ($pauseSeconds)"
            isEnabled = false
            isAllCaps = false
            textSize = 16f
            setTextColor(Color.parseColor("#94A3B8"))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#232838"))
                cornerRadius = px(28).toFloat()
            }
            setPadding(px(24), px(15), px(24), px(15))
        }
        root.addView(
            enterBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = px(12) }
        )

        enterBtn.setOnClickListener {
            startMindfulSessionAndFinish(
                sessionMinutes = sessionMinutes,
                sessionsPerDay = sessionsPerDay,
                sessionCost = sessionCost
            )
        }

        val exitBtn = Button(this).apply {
            text = "خروج"
            isAllCaps = false
            textSize = 16f
            setTextColor(Color.parseColor("#E2E8F0"))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#181C26"))
                cornerRadius = px(28).toFloat()
            }
            setPadding(px(24), px(15), px(24), px(15))
            setOnClickListener { goHomeAndFinish() }
        }
        root.addView(
            exitBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )

        timer = object : CountDownTimer(pauseSeconds * 1000L, 1000L) {
            override fun onTick(millisUntilFinished: Long) {
                val secs = ((millisUntilFinished + 999) / 1000).toInt()
                countdownTv.text = secs.toString()
                enterBtn.text = "دخول ($secs)"
            }

            override fun onFinish() {
                countdownTv.text = "✓"
                breathHint.text = "هل ما زلت ترغب في المتابعة؟"
                enterBtn.text = "دخول الجلسة"
                enterBtn.isEnabled = true
                enterBtn.setTextColor(Color.WHITE)
                enterBtn.background = GradientDrawable().apply {
                    setColor(Color.parseColor("#7C6AF2"))
                    cornerRadius = px(28).toFloat()
                }
            }
        }.start()
    }

    private fun startMindfulSessionAndFinish(
        sessionMinutes: Int,
        sessionsPerDay: Int,
        sessionCost: Double
    ) {
        val prefs = getSharedPreferences(
            WellbeingMonitorService.PREFS_NAME,
            Context.MODE_PRIVATE
        )
        val today = WellbeingMonitorService.todayKey()
        val rawState = prefs.getString("state_v3_$targetPkg", null)
        val obj = try {
            if (rawState != null) JSONObject(rawState) else JSONObject()
        } catch (_: Exception) {
            JSONObject()
        }
        val prevDate = obj.optString("sessionDateKey", "")
        val used = if (prevDate == today) obj.optDouble("sessionsUsedToday", 0.0) else 0.0
        val newUsed = used + sessionCost
        val remSec = (sessionMinutes * 60 * sessionCost).toInt().coerceAtLeast(1)

        obj.put("sessionDateKey", today)
        obj.put("sessionsUsedToday", newUsed)
        obj.put("activeSessionRemainingSec", remSec)
        obj.put("activeSessionTotalSec", remSec)
        obj.put("activeSessionElapsedSec", 0)
        obj.put("activeSessionReserved", sessionCost)
        obj.put("lastLeftSessionMs", 0L)

        prefs.edit()
            .putString("state_v3_$targetPkg", obj.toString())
            .putLong("pass_until_$targetPkg", System.currentTimeMillis() + 5_000L)
            .apply()

        // Single-owner handoff: notify WellbeingMonitorService so FloatingPillController
        // exits BLOCKED_FULLSCREEN and shows the docked pill cleanly with zero race.
        completedEnterSession = true
        notifiedClosed = true
        WellbeingMonitorService.notifyOverlayActive(
            context = this,
            active = false,
            targetPkg = targetPkg,
            enteredSession = true
        )
        finish()
    }

    private fun goHomeAndFinish() {
        // Record post-dismiss cooldown BEFORE launching Home so brief re-exposure of the
        // blocked app during launcher transition can NEVER pop the block screen a second time.
        try {
            val prefs = getSharedPreferences(
                WellbeingMonitorService.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            val now = System.currentTimeMillis()
            prefs.edit()
                .putLong("dismiss_cooldown_any_until", now + 2_200L)
                .apply {
                    if (targetPkg.isNotEmpty()) {
                        putLong("dismiss_cooldown_until_$targetPkg", now + 3_200L)
                    }
                }
                .apply()
        } catch (_: Exception) {
        }
        isCurrentlyVisible = false
        if (!notifiedClosed) {
            notifiedClosed = true
            WellbeingMonitorService.notifyOverlayActive(
                context = this,
                active = false,
                targetPkg = targetPkg,
                enteredSession = false
            )
        }
        val wentHomeViaA11y = MizanAccessibilityService.performHomeIfConnected()
        if (!wentHomeViaA11y) {
            val homeIntent = Intent(Intent.ACTION_MAIN).apply {
                addCategory(Intent.CATEGORY_HOME)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED
            }
            try {
                startActivity(homeIntent)
            } catch (_: Exception) {
            }
        }
        try {
            finishAndRemoveTask()
        } catch (_: Exception) {
            finish()
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        goHomeAndFinish()
    }

    override fun onResume() {
        super.onResume()
        isCurrentlyVisible = true
        if (!notifiedClosed) {
            WellbeingMonitorService.notifyOverlayActive(
                context = this,
                active = true,
                targetPkg = targetPkg,
                enteredSession = false
            )
        }
    }

    override fun onStop() {
        super.onStop()
        isCurrentlyVisible = false
        // If user pressed system Home/Recents while overlay was open, exit BLOCKED_FULLSCREEN
        // so the monitor can never get stuck thinking the overlay is still covering the screen.
        if (!isChangingConfigurations && !notifiedClosed) {
            notifiedClosed = true
            WellbeingMonitorService.notifyOverlayActive(
                context = this,
                active = false,
                targetPkg = targetPkg,
                enteredSession = completedEnterSession
            )
            finish()
        }
    }

    override fun onDestroy() {
        isCurrentlyVisible = false
        timer?.cancel()
        breathingAnim?.cancel()
        if (!notifiedClosed) {
            notifiedClosed = true
            WellbeingMonitorService.notifyOverlayActive(
                context = this,
                active = false,
                targetPkg = targetPkg,
                enteredSession = completedEnterSession
            )
        }
        super.onDestroy()
    }

    private class SessionDotView(
        context: Context,
        private val fillType: Int // 0 = empty, 1 = half, 2 = full
    ) : View(context) {
        private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = Color.WHITE
        }
        private val dimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = Color.parseColor("#33FFFFFF")
        }
        private val oval = RectF()

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val w = width.toFloat()
            val h = height.toFloat()
            oval.set(0f, 0f, w, h)
            when (fillType) {
                2 -> canvas.drawOval(oval, fillPaint)
                1 -> {
                    canvas.drawOval(oval, dimPaint)
                    canvas.drawArc(oval, 90f, 180f, true, fillPaint)
                }
                else -> canvas.drawOval(oval, dimPaint)
            }
        }
    }
}
