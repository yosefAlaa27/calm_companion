package com.calmdaily.calm_companion

import android.content.Context
import android.content.SharedPreferences
import android.content.pm.ApplicationInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.abs

/**
 * Explicit overlay visibility/interaction state machine.
 * Only [FloatingPillController] (owned exclusively by [MizanAccessibilityService])
 * may create, update, or remove the WindowManager pill view.
 */
enum class PillOverlayState {
    HIDDEN,
    DOCKED_COLLAPSED,
    EXPANDED,
    BLOCKED_FULLSCREEN
}

object MizanPillLogger {
    const val TAG = "MizanPill"

    private fun isEnabled(context: Context?): Boolean {
        val flags = context?.applicationInfo?.flags ?: 0
        return (flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
    }

    fun d(context: Context?, message: String) {
        if (isEnabled(context)) {
            Log.d(TAG, message)
        }
    }

    fun w(context: Context?, message: String, error: Throwable? = null) {
        if (error != null) {
            Log.w(TAG, message, error)
        } else {
            Log.w(TAG, message)
        }
    }

    fun e(message: String, error: Throwable? = null) {
        if (error != null) {
            Log.e(TAG, message, error)
        } else {
            Log.e(TAG, message)
        }
    }
}

/**
 * Compact dark floating session pill rendered directly via [WindowManager]
 * using `TYPE_ACCESSIBILITY_OVERLAY` (preferred when bound to [MizanAccessibilityService],
 * requiring no extra permission) with `TYPE_APPLICATION_OVERLAY` fallback.
 *
 * Design:
 * - Zero app/browser icons, zero emojis.
 * - Shows ONLY:
 *   1. Remaining session countdown (e.g. `4:32`)
 *   2. Compact `Relock` / `Relock (+0.5)` action button
 * - Drag vertically and snap to either left or right screen edge; tap the countdown
 *   to collapse/expand the `Relock` button. Zero vibration.
 */
class FloatingPillController(
    private val context: Context,
    private val onActionClicked: (pkg: String, method: String) -> Unit
) {
    companion object {
        private const val KEY_PILL_SIDE_RIGHT = "floating_pill_side_right"
        private const val KEY_PILL_Y = "floating_pill_y"
        private const val HIDE_DEBOUNCE_MS = 600L

        private const val VISIBLE_WINDOW_FLAGS =
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL

        private const val HIDDEN_WINDOW_FLAGS =
            VISIBLE_WINDOW_FLAGS or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
    }

    private val uiContext: Context =
        ContextThemeWrapper(context, android.R.style.Theme_Material_NoActionBar)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val windowManager: WindowManager? =
        context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
    private val prefs: SharedPreferences =
        context.getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)

    var state: PillOverlayState = PillOverlayState.HIDDEN
        private set

    private var rootContainer: LinearLayout? = null
    private var timeTv: TextView? = null
    private var actionBtn: TextView? = null
    private var params: WindowManager.LayoutParams? = null

    private var isViewAttached = false
    private var isDockedRight = true
    private var isDragging = false

    private var activePackage = ""
    private var activeMethod = "mindfulPause"
    private var lastTimeText = ""
    private var lastActionText = ""

    private var pendingHideRunnable: Runnable? = null

    private fun canUseAnyOverlayType(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) return true
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(context)
        } else {
            true
        }
    }

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }

    fun showOrUpdate(
        pkg: String,
        method: String,
        timeText: String,
        actionText: String,
        reason: String
    ): Boolean {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            val allowed = canUseAnyOverlayType()
            mainHandler.post { showOrUpdate(pkg, method, timeText, actionText, reason) }
            return allowed
        }

        cancelPendingHide("show_or_update:$reason")

        if (state == PillOverlayState.BLOCKED_FULLSCREEN) {
            return true
        }

        if (!canUseAnyOverlayType()) {
            if (isViewAttached || state != PillOverlayState.HIDDEN) {
                destroy("overlay_permission_revoked")
            }
            return false
        }

        if (!ensureViewAttached()) {
            return false
        }

        activePackage = pkg
        activeMethod = method

        if (timeText != lastTimeText) {
            lastTimeText = timeText
            timeTv?.text = timeText
        }
        if (actionText != lastActionText) {
            lastActionText = actionText
            actionBtn?.text = actionText
        }

        if (state == PillOverlayState.HIDDEN) {
            // Default to EXPANDED so countdown + Relock (+0.5)/Relock are immediately visible.
            transitionTo(PillOverlayState.EXPANDED, "show:$reason")
        }
        return true
    }

    fun scheduleHide(reason: String, delayMs: Long = HIDE_DEBOUNCE_MS) {
        runOnMain {
            if (state == PillOverlayState.HIDDEN || state == PillOverlayState.BLOCKED_FULLSCREEN) {
                return@runOnMain
            }
            if (pendingHideRunnable != null) {
                return@runOnMain
            }
            val runnable = Runnable {
                pendingHideRunnable = null
                if (state == PillOverlayState.DOCKED_COLLAPSED || state == PillOverlayState.EXPANDED) {
                    transitionTo(PillOverlayState.HIDDEN, "debounced_hide:$reason")
                }
            }
            pendingHideRunnable = runnable
            mainHandler.postDelayed(runnable, delayMs)
        }
    }

    fun hideImmediately(reason: String) {
        runOnMain {
            cancelPendingHide("hideImmediately:$reason")
            if (state != PillOverlayState.HIDDEN) {
                transitionTo(PillOverlayState.HIDDEN, reason)
            }
        }
    }

    fun enterBlockedFullscreen(reason: String) {
        runOnMain {
            cancelPendingHide("enterBlockedFullscreen:$reason")
            if (state != PillOverlayState.BLOCKED_FULLSCREEN) {
                transitionTo(PillOverlayState.BLOCKED_FULLSCREEN, reason)
            }
        }
    }

    fun exitBlockedFullscreen(reason: String) {
        runOnMain {
            if (state == PillOverlayState.BLOCKED_FULLSCREEN) {
                transitionTo(PillOverlayState.HIDDEN, "exit_fullscreen:$reason")
            }
        }
    }

    fun onConfigurationChanged() {
        runOnMain {
            val container = rootContainer ?: return@runOnMain
            val lp = params ?: return@runOnMain
            if (!isViewAttached || isDragging) return@runOnMain
            if (state == PillOverlayState.DOCKED_COLLAPSED || state == PillOverlayState.EXPANDED) {
                lp.gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                lp.x = px(8)
                lp.y = clampY(lp.y)
                safeUpdateViewLayout(container, lp, "config_changed")
            }
        }
    }

    fun destroy(reason: String) {
        runOnMain {
            cancelPendingHide("destroy:$reason")
            state = PillOverlayState.HIDDEN
            val container = rootContainer
            if (container != null && isViewAttached) {
                try {
                    windowManager?.removeViewImmediate(container)
                } catch (t: Throwable) {
                    MizanPillLogger.w(context, "removeViewImmediate failed during destroy($reason)", t)
                }
            }
            isViewAttached = false
            isDragging = false
            rootContainer = null
            timeTv = null
            actionBtn = null
            params = null
            activePackage = ""
            lastTimeText = ""
            lastActionText = ""
        }
    }

    private fun cancelPendingHide(reason: String) {
        pendingHideRunnable?.let {
            mainHandler.removeCallbacks(it)
            pendingHideRunnable = null
            MizanPillLogger.d(context, "cancelPendingHide($reason)")
        }
    }

    private fun transitionTo(next: PillOverlayState, reason: String) {
        if (state == next) return
        val prev = state
        state = next
        MizanPillLogger.d(
            context,
            "STATE $prev -> $next (reason=$reason, pkg=$activePackage, dockedRight=$isDockedRight)"
        )
        applyStateToView(reason)
    }

    private fun applyStateToView(reason: String) {
        val container = rootContainer ?: return
        val lp = params ?: return
        if (!isViewAttached) return

        when (state) {
            PillOverlayState.HIDDEN,
            PillOverlayState.BLOCKED_FULLSCREEN -> {
                isDragging = false
                actionBtn?.visibility = View.GONE
                container.visibility = View.GONE
                lp.width = 0
                lp.height = 0
                lp.flags = HIDDEN_WINDOW_FLAGS
                safeUpdateViewLayout(container, lp, "apply_hidden:$reason")
            }
            PillOverlayState.DOCKED_COLLAPSED -> {
                actionBtn?.visibility = View.GONE
                container.visibility = View.VISIBLE
                applyContainerPadding(collapsed = true)
                if (!isDragging) {
                    lp.width = WindowManager.LayoutParams.WRAP_CONTENT
                    lp.height = WindowManager.LayoutParams.WRAP_CONTENT
                    lp.flags = VISIBLE_WINDOW_FLAGS
                    lp.gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                    lp.x = px(8)
                    lp.y = clampY(lp.y)
                    safeUpdateViewLayout(container, lp, "apply_collapsed:$reason")
                }
            }
            PillOverlayState.EXPANDED -> {
                actionBtn?.visibility = View.VISIBLE
                container.visibility = View.VISIBLE
                applyContainerPadding(collapsed = false)
                if (!isDragging) {
                    lp.width = WindowManager.LayoutParams.WRAP_CONTENT
                    lp.height = WindowManager.LayoutParams.WRAP_CONTENT
                    lp.flags = VISIBLE_WINDOW_FLAGS
                    lp.gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                    lp.x = px(8)
                    lp.y = clampY(lp.y)
                    safeUpdateViewLayout(container, lp, "apply_expanded:$reason")
                }
            }
        }
    }

    private fun applyContainerPadding(collapsed: Boolean) {
        val container = rootContainer ?: return
        val time = timeTv ?: return
        val timeLp = time.layoutParams as? LinearLayout.LayoutParams
        if (collapsed) {
            container.setPadding(px(14), px(8), px(14), px(8))
            timeLp?.marginEnd = 0
        } else {
            container.setPadding(px(14), px(7), px(7), px(7))
            timeLp?.marginEnd = px(10)
        }
        if (timeLp != null) {
            time.layoutParams = timeLp
        }
    }

    private fun ensureViewAttached(): Boolean {
        if (isViewAttached && rootContainer != null && params != null) {
            return true
        }
        val wm = windowManager
        if (wm == null) {
            MizanPillLogger.e("WindowManager unavailable; cannot attach pill")
            return false
        }

        isDockedRight = prefs.getBoolean(KEY_PILL_SIDE_RIGHT, true)
        val screenH = context.resources.displayMetrics.heightPixels
        val savedY = clampY(prefs.getInt(KEY_PILL_Y, (screenH * 0.36f).toInt()))

        val container = LinearLayout(uiContext).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_LTR
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#EB16181F"))
                setStroke(px(1), Color.parseColor("#384052"))
                cornerRadius = px(24).toFloat()
            }
            elevation = px(8).toFloat()
            setPadding(px(14), px(7), px(7), px(7))
            visibility = View.GONE
        }

        val time = TextView(uiContext).apply {
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            includeFontPadding = false
            setPadding(px(2), px(4), px(2), px(4))
        }
        container.addView(
            time,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginEnd = px(10)
            }
        )

        val btn = TextView(uiContext).apply {
            textSize = 12.5f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            includeFontPadding = false
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#2A2F3B"))
                setStroke(px(1), Color.parseColor("#3F4759"))
                cornerRadius = px(18).toFloat()
            }
            setPadding(px(12), px(6), px(12), px(6))
            isClickable = true
            isFocusable = true
            filterTouchesWhenObscured = true
            setOnClickListener {
                val pkg = activePackage
                val method = activeMethod
                MizanPillLogger.d(context, "actionButtonClicked(pkg=$pkg, method=$method)")
                hideImmediately("action_button_clicked")
                onActionClicked(pkg, method)
            }
        }
        container.addView(
            btn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )

        attachDragAndTapListener(time, container)
        attachDragAndTapListener(container, container)

        val typesToTry = mutableListOf<Int>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
            typesToTry.add(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
        }
        val canDraw = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(context)
        } else {
            true
        }
        if (canDraw) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                typesToTry.add(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY)
            } else {
                @Suppress("DEPRECATION")
                typesToTry.add(WindowManager.LayoutParams.TYPE_PHONE)
            }
        }

        for (winType in typesToTry) {
            val lp = WindowManager.LayoutParams(
                0,
                0,
                winType,
                HIDDEN_WINDOW_FLAGS,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                x = px(8)
                y = savedY
            }
            try {
                wm.addView(container, lp)
                rootContainer = container
                timeTv = time
                actionBtn = btn
                params = lp
                isViewAttached = true
                MizanPillLogger.d(
                    context,
                    "WindowManager.addView succeeded (winType=$winType, dockedRight=$isDockedRight, y=$savedY)"
                )
                return true
            } catch (t: Throwable) {
                MizanPillLogger.e("WindowManager.addView failed for winType=$winType", t)
            }
        }
        return false
    }

    private fun attachDragAndTapListener(handle: View, container: LinearLayout) {
        var downRawX = 0f
        var downRawY = 0f
        var startLeftX = 0
        var startY = 0

        handle.setOnTouchListener { _, event ->
            val lp = params ?: return@setOnTouchListener false
            if (!isViewAttached) return@setOnTouchListener false
            val screenW = context.resources.displayMetrics.widthPixels

            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    val viewW = container.width.coerceAtLeast(px(64))
                    startLeftX = if (isDockedRight) (screenW - viewW - px(8)).coerceAtLeast(0) else px(8)
                    startY = lp.y
                    downRawX = event.rawX
                    downRawY = event.rawY
                    isDragging = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - downRawX).toInt()
                    val dy = (event.rawY - downRawY).toInt()
                    if (!isDragging && (abs(dx) > px(6) || abs(dy) > px(6))) {
                        isDragging = true
                    }
                    if (isDragging) {
                        val viewW = container.width.coerceAtLeast(px(64))
                        lp.gravity = Gravity.TOP or Gravity.LEFT
                        lp.x = (startLeftX + dx).coerceIn(0, (screenW - viewW).coerceAtLeast(0))
                        lp.y = clampY(startY + dy)
                        safeUpdateViewLayout(container, lp, "drag_move")
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (!isDragging) {
                        val next = if (state == PillOverlayState.EXPANDED) {
                            PillOverlayState.DOCKED_COLLAPSED
                        } else {
                            PillOverlayState.EXPANDED
                        }
                        transitionTo(next, "pill_tapped")
                    } else {
                        isDragging = false
                        isDockedRight = event.rawX > (screenW / 2f)
                        lp.gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                        lp.x = px(8)
                        lp.y = clampY(lp.y)
                        safeUpdateViewLayout(container, lp, "drag_snap")
                        prefs.edit()
                            .putBoolean(KEY_PILL_SIDE_RIGHT, isDockedRight)
                            .putInt(KEY_PILL_Y, lp.y)
                            .apply()
                    }
                    true
                }
                MotionEvent.ACTION_CANCEL -> {
                    if (isDragging) {
                        isDragging = false
                        lp.gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                        lp.x = px(8)
                        lp.y = clampY(lp.y)
                        safeUpdateViewLayout(container, lp, "drag_cancel_snap")
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun safeUpdateViewLayout(
        view: View,
        lp: WindowManager.LayoutParams,
        reason: String
    ) {
        if (!isViewAttached) return
        try {
            windowManager?.updateViewLayout(view, lp)
        } catch (t: Throwable) {
            MizanPillLogger.e("updateViewLayout failed ($reason)", t)
            if (t is IllegalArgumentException) {
                isViewAttached = false
                rootContainer = null
                timeTv = null
                actionBtn = null
                params = null
                state = PillOverlayState.HIDDEN
            }
        }
    }

    private fun clampY(rawY: Int): Int {
        val screenH = context.resources.displayMetrics.heightPixels
        val minY = px(48)
        val maxY = (screenH - px(108)).coerceAtLeast(minY)
        return rawY.coerceIn(minY, maxY)
    }

    private fun px(v: Int): Int = (v * context.resources.displayMetrics.density).toInt()
}
