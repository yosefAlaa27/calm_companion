package com.calmdaily.calm_companion

import android.animation.ObjectAnimator
import android.animation.PropertyValuesHolder
import android.animation.ValueAnimator
import android.content.Context
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.CountDownTimer
import android.provider.Settings
import android.util.Log
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.view.animation.AccelerateDecelerateInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONObject
import java.util.Locale

/**
 * Full-screen native blocking & Mindful Pause overlay drawn directly via
 * [WindowManager] using `TYPE_APPLICATION_OVERLAY` (when granted) and
 * `TYPE_ACCESSIBILITY_OVERLAY` (requiring zero extra permission when bound).
 *
 * Uses [ContextThemeWrapper] and plain [TextView] action buttons (instead of
 * `android.widget.Button`) so view inflation never throws on raw
 * `AccessibilityService` themes on Android 10–15 devices. Zero vibration.
 */
class WellbeingBlockWindowController(
    private val context: Context,
    private val onGoHome: (targetKey: String, isWebsite: Boolean) -> Unit,
    private val onSessionEntered: (targetKey: String) -> Unit,
    private val onClosed: (targetKey: String) -> Unit
) {
    companion object {
        private const val TAG = "MizanBlockOverlay"
    }

    private val uiContext: Context =
        ContextThemeWrapper(context, android.R.style.Theme_Material_NoActionBar)
    private val serviceWindowManager =
        context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val appWindowManager =
        context.applicationContext.getSystemService(Context.WINDOW_SERVICE) as WindowManager

    private var activeWindowManager: WindowManager? = null
    private var rootContainer: FrameLayout? = null
    private var timer: CountDownTimer? = null
    private var breathingAnim: ObjectAnimator? = null
    private var activeTargetKey: String = ""

    val isShowing: Boolean
        get() = rootContainer != null

    val currentTargetKey: String
        get() = activeTargetKey

    fun show(
        mode: String,
        targetKey: String,
        displayName: String,
        isArabic: Boolean,
        unlockText: String = "",
        unlockAtMs: Long = 0L,
        pauseSeconds: Int = 5,
        sessionMinutes: Int = 5,
        sessionsPerDay: Int = 10,
        sessionsUsed: Double = 0.0,
        motivationalText: String = "",
        isFocusLock: Boolean = false,
        attemptCount: Int = 0,
        isStrictBlock: Boolean = false
    ): Boolean {
        if (rootContainer != null && activeTargetKey == targetKey) {
            return true
        }
        val oldView = rootContainer
        val prevWm = activeWindowManager
        val prevTimer = timer
        val prevAnim = breathingAnim
        timer = null
        breathingAnim = null

        return try {
            val isWebsite = targetKey.startsWith("web:")
            val dp = context.resources.displayMetrics.density
            fun px(v: Int): Int = (v * dp).toInt()

            val wrapper = object : FrameLayout(uiContext) {
                override fun dispatchKeyEvent(event: KeyEvent): Boolean {
                    if (event.keyCode == KeyEvent.KEYCODE_BACK &&
                        event.action == KeyEvent.ACTION_UP
                    ) {
                        handleExit(targetKey, isWebsite)
                        return true
                    }
                    return super.dispatchKeyEvent(event)
                }
            }.apply {
                setBackgroundColor(Color.parseColor("#0D1017"))
                isFocusable = true
                isFocusableInTouchMode = true
                layoutDirection =
                    if (isArabic) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
                setOnApplyWindowInsetsListener { v, insets ->
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                            val bars = insets.getInsets(WindowInsets.Type.systemBars())
                            v.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                        } else {
                            @Suppress("DEPRECATION")
                            val top = insets.systemWindowInsetTop
                            @Suppress("DEPRECATION")
                            val bottom = insets.systemWindowInsetBottom
                            v.setPadding(0, top, 0, bottom)
                        }
                    } catch (t: Throwable) {
                        Log.w(TAG, "WindowInsets application skipped", t)
                    }
                    insets
                }
            }

            val isLandscape =
                context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
            val outerCol = LinearLayout(uiContext).apply {
                orientation = LinearLayout.VERTICAL
                layoutDirection =
                    if (isArabic) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
            }

            val scrollView = ScrollView(uiContext).apply {
                isFillViewport = true
                isVerticalScrollBarEnabled = false
            }

            val content = LinearLayout(uiContext).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                val vPad = if (isLandscape) px(14) else px(28)
                val hPad = if (isLandscape) px(32) else px(28)
                setPadding(hPad, vPad, hPad, vPad)
                layoutDirection =
                    if (isArabic) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
            }

            val footer = LinearLayout(uiContext).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                val hPad = if (isLandscape) px(32) else px(28)
                val topPad = if (isLandscape) px(8) else px(12)
                val bottomPad = if (isLandscape) px(14) else px(24)
                setPadding(hPad, topPad, hPad, bottomPad)
                layoutDirection =
                    if (isArabic) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
            }

            if (mode == "pause") {
                buildMindfulPauseContent(
                    root = content,
                    footer = footer,
                    targetKey = targetKey,
                    isWebsite = isWebsite,
                    displayName = displayName,
                    isArabic = isArabic,
                    pauseSeconds = pauseSeconds.coerceAtLeast(1),
                    sessionMinutes = sessionMinutes.coerceAtLeast(1),
                    sessionsPerDay = sessionsPerDay.coerceAtLeast(1),
                    sessionsUsed = sessionsUsed.coerceAtLeast(0.0),
                    motivationalText = motivationalText.trim(),
                    px = ::px
                )
            } else {
                buildBlockContent(
                    root = content,
                    footer = footer,
                    targetKey = targetKey,
                    isWebsite = isWebsite,
                    displayName = displayName,
                    isArabic = isArabic,
                    isFocusLock = isFocusLock,
                    unlockText = unlockText,
                    unlockAtMs = unlockAtMs,
                    motivationalText = motivationalText.trim(),
                    attemptCount = attemptCount,
                    isStrictBlock = isStrictBlock,
                    px = ::px
                )
            }

            scrollView.addView(
                content,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.WRAP_CONTENT,
                    Gravity.CENTER
                )
            )
            outerCol.addView(
                scrollView,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    0,
                    1f
                )
            )
            outerCol.addView(
                footer,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                )
            )
            wrapper.addView(
                outerCol,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.MATCH_PARENT
                )
            )

            val attachedWm = attachWindow(wrapper)
            if (attachedWm == null) {
                timer?.cancel()
                breathingAnim?.cancel()
                timer = prevTimer
                breathingAnim = prevAnim
                return false
            }

            // Zero-flicker replacement: remove the previous overlay only AFTER the new
            // overlay window is already attached above it.
            prevTimer?.cancel()
            prevAnim?.cancel()
            activeWindowManager = attachedWm
            rootContainer = wrapper
            activeTargetKey = targetKey
            wrapper.requestFocus()
            if (oldView != null && oldView !== wrapper) {
                val removeWm = prevWm ?: attachedWm
                try {
                    removeWm.removeViewImmediate(oldView)
                } catch (_: Throwable) {
                    try {
                        removeWm.removeView(oldView)
                    } catch (_: Throwable) {
                    }
                }
            }
            Log.i(TAG, "Overlay displayed (mode=$mode, targetKey=$targetKey, strict=$isStrictBlock)")
            true
        } catch (t: Throwable) {
            Log.e(TAG, "show() failed for targetKey=$targetKey", t)
            timer?.cancel()
            breathingAnim?.cancel()
            timer = prevTimer
            breathingAnim = prevAnim
            false
        }
    }

    private fun attachWindow(view: View): WindowManager? {
        val candidates = mutableListOf<Pair<Int, WindowManager>>()
        val canDraw = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(context)
        } else {
            true
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
            candidates.add(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY to serviceWindowManager)
        }
        if (canDraw) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                candidates.add(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY to appWindowManager)
            } else {
                @Suppress("DEPRECATION")
                candidates.add(WindowManager.LayoutParams.TYPE_PHONE to appWindowManager)
            }
        }

        for ((winType, wm) in candidates) {
            val params = WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.MATCH_PARENT,
                winType,
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.CENTER
                screenOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    layoutInDisplayCutoutMode =
                        WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                }
            }
            try {
                wm.addView(view, params)
                Log.i(TAG, "windowManager.addView succeeded (winType=$winType)")
                return wm
            } catch (t: Throwable) {
                Log.e(TAG, "addView failed for winType=$winType", t)
            }
        }
        Log.e(TAG, "All overlay window types failed (canDraw=$canDraw)")
        return null
    }

    private fun buildActionButton(
        label: String,
        bgColor: Int,
        textColor: Int,
        strokeColor: Int? = null,
        px: (Int) -> Int,
        onClick: () -> Unit
    ): TextView {
        return TextView(uiContext).apply {
            text = label
            textSize = 16f
            setTypeface(null, Typeface.BOLD)
            setTextColor(textColor)
            gravity = Gravity.CENTER
            isClickable = true
            isFocusable = true
            background = GradientDrawable().apply {
                setColor(bgColor)
                if (strokeColor != null) {
                    setStroke(px(1), strokeColor)
                }
                cornerRadius = px(28).toFloat()
            }
            setPadding(px(24), px(16), px(24), px(16))
            setOnClickListener { onClick() }
        }
    }

    private fun buildBlockContent(
        root: LinearLayout,
        footer: LinearLayout,
        targetKey: String,
        isWebsite: Boolean,
        displayName: String,
        isArabic: Boolean,
        isFocusLock: Boolean,
        unlockText: String,
        unlockAtMs: Long,
        motivationalText: String,
        attemptCount: Int,
        isStrictBlock: Boolean,
        px: (Int) -> Int
    ) {
        val iconFrame = FrameLayout(uiContext).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#1D2233"))
                setStroke(
                    px(2),
                    if (isStrictBlock) Color.parseColor("#F59E0B") else Color.parseColor("#4F46E5")
                )
            }
            setPadding(px(18), px(18), px(18), px(18))
        }
        val appDrawable = if (!isWebsite && targetKey.isNotEmpty()) {
            try {
                context.packageManager.getApplicationIcon(targetKey)
            } catch (_: Exception) {
                null
            }
        } else {
            null
        }
        if (appDrawable != null) {
            val iconImg = ImageView(uiContext).apply {
                setImageDrawable(appDrawable)
                scaleType = ImageView.ScaleType.FIT_CENTER
            }
            iconFrame.addView(iconImg, FrameLayout.LayoutParams(px(54), px(54), Gravity.CENTER))
        } else {
            val glyph = TextView(uiContext).apply {
                text = if (isWebsite) "WWW" else "LOCK"
                textSize = 14f
                setTypeface(null, Typeface.BOLD)
                setTextColor(Color.parseColor("#C7D2FE"))
                gravity = Gravity.CENTER
            }
            iconFrame.addView(glyph, FrameLayout.LayoutParams(px(58), px(58), Gravity.CENTER))
        }
        root.addView(
            iconFrame,
            LinearLayout.LayoutParams(px(92), px(92)).apply { bottomMargin = px(20) }
        )

        if (isStrictBlock) {
            val strictBadge = TextView(uiContext).apply {
                text = if (isArabic) "الحظر الصارم نشط" else "Strict Block Active"
                textSize = 12f
                setTypeface(null, Typeface.BOLD)
                setTextColor(Color.parseColor("#FDE68A"))
                gravity = Gravity.CENTER
                setPadding(px(14), px(5), px(14), px(5))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#2B2415"))
                    setStroke(px(1), Color.parseColor("#785A1D"))
                    cornerRadius = px(16).toFloat()
                }
            }
            root.addView(
                strictBadge,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { bottomMargin = px(12) }
            )
        }

        val title = TextView(uiContext).apply {
            text = when {
                isWebsite && isArabic -> "موقع «$displayName» محظور الآن"
                isWebsite -> "«$displayName» is blocked"
                isFocusLock && isArabic -> "تطبيق «$displayName» مقفل الآن"
                isFocusLock -> "«$displayName» is locked"
                isArabic -> "تم حظر «$displayName»"
                else -> "«$displayName» is blocked"
            }
            textSize = 22f
            setTextColor(Color.parseColor("#F1F5F9"))
            setTypeface(null, Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(12))
        }
        root.addView(title)

        val defaultUnlock = if (isArabic) "هذا التطبيق محظور حاليًا" else "Blocked right now"
        val unlockTv = TextView(uiContext).apply {
            text = if (unlockText.isNotBlank()) unlockText else defaultUnlock
            textSize = 15f
            setTextColor(Color.parseColor("#CBD5E1"))
            gravity = Gravity.CENTER
            setPadding(px(18), px(10), px(18), px(10))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#171C28"))
                setStroke(px(1), Color.parseColor("#2A3245"))
                cornerRadius = px(20).toFloat()
            }
        }
        root.addView(
            unlockTv,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = if (attemptCount > 0 || motivationalText.isNotEmpty()) px(12) else px(32)
            }
        )

        if (attemptCount > 0) {
            val attemptsTv = TextView(uiContext).apply {
                text = if (isArabic) {
                    "محاولات الفتح اليوم: $attemptCount"
                } else {
                    "Attempts today: $attemptCount"
                }
                textSize = 13f
                setTextColor(Color.parseColor("#94A3B8"))
                gravity = Gravity.CENTER
                setPadding(px(14), px(6), px(14), px(6))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#121722"))
                    cornerRadius = px(16).toFloat()
                }
            }
            root.addView(
                attemptsTv,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { bottomMargin = if (motivationalText.isNotEmpty()) px(16) else px(28) }
            )
        }

        if (motivationalText.isNotEmpty()) {
            val quoteTv = TextView(uiContext).apply {
                text = motivationalText
                textSize = 15f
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
                    unlockTv.text = if (isArabic) {
                        when {
                            h > 0 -> "يُفتح بعد $h س $m د"
                            m > 0 -> "يُفتح بعد $m د $s ث"
                            else -> "يُفتح بعد $s ث"
                        }
                    } else {
                        when {
                            h > 0 -> "Unlocks in ${h}h ${m}m"
                            m > 0 -> "Unlocks in ${m}m ${s}s"
                            else -> "Unlocks in ${s}s"
                        }
                    }
                }

                override fun onFinish() {
                    dismiss()
                }
            }.start()
        }

        val homeBtn = buildActionButton(
            label = if (isArabic) "العودة إلى الرئيسية" else "Return to Home",
            bgColor = Color.parseColor("#7C6AF2"),
            textColor = Color.WHITE,
            px = px,
            onClick = { handleExit(targetKey, isWebsite) }
        )
        footer.addView(
            homeBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )
    }

    private fun buildMindfulPauseContent(
        root: LinearLayout,
        footer: LinearLayout,
        targetKey: String,
        isWebsite: Boolean,
        displayName: String,
        isArabic: Boolean,
        pauseSeconds: Int,
        sessionMinutes: Int,
        sessionsPerDay: Int,
        sessionsUsed: Double,
        motivationalText: String,
        px: (Int) -> Int
    ) {
        val title = TextView(uiContext).apply {
            text = if (isArabic) {
                "خذ نفسًا قبل فتح «$displayName»"
            } else {
                "Take a breath before opening «$displayName»"
            }
            textSize = 20f
            setTextColor(Color.parseColor("#F1F5F9"))
            setTypeface(null, Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(8))
        }
        root.addView(title)

        if (motivationalText.isNotEmpty()) {
            val quoteTv = TextView(uiContext).apply {
                text = motivationalText
                textSize = 14.5f
                setTextColor(Color.parseColor("#CBD5E1"))
                gravity = Gravity.CENTER
                setPadding(px(14), px(6), px(14), px(10))
            }
            root.addView(quoteTv)
        }

        val remainingSessions = (sessionsPerDay.toDouble() - sessionsUsed).coerceAtLeast(0.0)
        val remFormatted =
            if (kotlin.math.abs(remainingSessions - remainingSessions.toInt()) < 0.05) {
                "${remainingSessions.toInt()}"
            } else {
                String.format(Locale.US, "%.1f", remainingSessions)
            }
        val quietSessions = TextView(uiContext).apply {
            text = if (isArabic) {
                "$remFormatted/$sessionsPerDay متبقية · $sessionMinutes د"
            } else {
                "$remFormatted/$sessionsPerDay left · ${sessionMinutes}m"
            }
            textSize = 13.5f
            setTextColor(Color.parseColor("#CBD5E1"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(10))
        }
        root.addView(quietSessions)

        val dotsRow = LinearLayout(uiContext).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutDirection = View.LAYOUT_DIRECTION_LTR
        }
        val dotCount = sessionsPerDay.coerceAtMost(12)
        val fullCount = remainingSessions.toInt().coerceIn(0, dotCount)
        val hasHalf = (remainingSessions - fullCount) >= 0.25 && fullCount < dotCount
        for (i in 0 until dotCount) {
            val fillType = when {
                i < fullCount -> 2
                i == fullCount && hasHalf -> 1
                else -> 0
            }
            dotsRow.addView(
                SessionDotView(uiContext, fillType),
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
            ).apply { bottomMargin = px(20) }
        )

        val circleHost = FrameLayout(uiContext).apply { clipChildren = false }
        val haloView = View(uiContext).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#338A76F9"))
                setStroke(px(2), Color.parseColor("#6E5AE6"))
            }
        }
        val innerCircle = View(uiContext).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#1D1B30"))
                setStroke(px(2), Color.parseColor("#9D8BF8"))
            }
        }
        val countdownTv = TextView(uiContext).apply {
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
            LinearLayout.LayoutParams(px(196), px(196)).apply { bottomMargin = px(18) }
        )

        val breathHint = TextView(uiContext).apply {
            text = if (isArabic) "شهيق هادئ... وزفير بطيء" else "Breathe in slowly... and out"
            textSize = 14f
            setTextColor(Color.parseColor("#A5B4FC"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(24))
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

        var enterEnabled = false
        val enterBtn = buildActionButton(
            label = if (isArabic) "دخول ($pauseSeconds)" else "Enter ($pauseSeconds)",
            bgColor = Color.parseColor("#232838"),
            textColor = Color.parseColor("#94A3B8"),
            px = px,
            onClick = {
                if (enterEnabled) {
                    recordMindfulSessionAndDismiss(targetKey, sessionMinutes)
                }
            }
        ).apply {
            isEnabled = false
        }
        footer.addView(
            enterBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = px(10) }
        )

        val exitBtn = buildActionButton(
            label = if (isArabic) "خروج" else "Exit",
            bgColor = Color.parseColor("#181C26"),
            textColor = Color.parseColor("#E2E8F0"),
            strokeColor = Color.parseColor("#2E3446"),
            px = px,
            onClick = { handleExit(targetKey, isWebsite) }
        )
        footer.addView(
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
                enterBtn.text = if (isArabic) "دخول ($secs)" else "Enter ($secs)"
            }

            override fun onFinish() {
                enterEnabled = true
                countdownTv.text = "✓"
                breathHint.text = if (isArabic) {
                    "هل ما زلت ترغب في المتابعة؟"
                } else {
                    "Do you still want to continue?"
                }
                enterBtn.text = if (isArabic) "دخول الجلسة" else "Enter Session"
                enterBtn.isEnabled = true
                enterBtn.setTextColor(Color.WHITE)
                enterBtn.background = GradientDrawable().apply {
                    setColor(Color.parseColor("#7C6AF2"))
                    cornerRadius = px(28).toFloat()
                }
            }
        }.start()
    }

    private fun recordMindfulSessionAndDismiss(targetKey: String, sessionMinutes: Int) {
        val prefs = context.getSharedPreferences(
            WellbeingMonitorService.PREFS_NAME,
            Context.MODE_PRIVATE
        )
        val today = WellbeingMonitorService.todayKey()
        val rawState = prefs.getString("state_v3_$targetKey", null)
        val obj = try {
            if (rawState != null) JSONObject(rawState) else JSONObject()
        } catch (_: Exception) {
            JSONObject()
        }
        val prevDate = obj.optString("sessionDateKey", "")
        val used = if (prevDate == today) obj.optDouble("sessionsUsedToday", 0.0) else 0.0
        val remSec = (sessionMinutes * 60).coerceAtLeast(1)

        obj.put("sessionDateKey", today)
        obj.put("sessionsUsedToday", used + 1.0)
        obj.put("activeSessionRemainingSec", remSec)
        obj.put("activeSessionTotalSec", remSec)
        obj.put("activeSessionElapsedSec", 0)
        obj.put("activeSessionReserved", 1.0)
        obj.put("lastLeftSessionMs", 0L)

        prefs.edit()
            .putString("state_v3_$targetKey", obj.toString())
            .putLong("pass_until_$targetKey", System.currentTimeMillis() + 5_000L)
            .apply()

        dismissInternal(notifyClosed = false)
        onSessionEntered(targetKey)
    }

    private fun handleExit(targetKey: String, isWebsite: Boolean) {
        val prefs = context.getSharedPreferences(
            WellbeingMonitorService.PREFS_NAME,
            Context.MODE_PRIVATE
        )
        val now = System.currentTimeMillis()
        prefs.edit()
            .putLong("dismiss_cooldown_any_until", now + 1_200L)
            .putLong("dismiss_cooldown_until_$targetKey", now + 1_500L)
            .apply()

        dismissInternal(notifyClosed = false)
        onGoHome(targetKey, isWebsite)
    }

    fun dismiss() {
        dismissInternal(notifyClosed = true)
    }

    private fun dismissInternal(notifyClosed: Boolean) {
        timer?.cancel()
        timer = null
        breathingAnim?.cancel()
        breathingAnim = null
        val prevTarget = activeTargetKey
        val view = rootContainer
        val wm = activeWindowManager ?: serviceWindowManager
        rootContainer = null
        activeWindowManager = null
        activeTargetKey = ""
        if (view != null) {
            try {
                wm.removeViewImmediate(view)
            } catch (_: Throwable) {
                try {
                    wm.removeView(view)
                } catch (_: Throwable) {
                }
            }
        }
        if (notifyClosed && prevTarget.isNotEmpty()) {
            onClosed(prevTarget)
        }
    }

    private class SessionDotView(
        context: Context,
        private val fillType: Int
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
