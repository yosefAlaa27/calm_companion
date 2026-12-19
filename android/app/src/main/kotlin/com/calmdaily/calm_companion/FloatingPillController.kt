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
 * Edge-docked floating session handle rendered directly via [WindowManager]
 * using `TYPE_ACCESSIBILITY_OVERLAY` (preferred when bound to [MizanAccessibilityService],
 * requiring no extra permission) with `TYPE_APPLICATION_OVERLAY` fallback.
 *
 * Exact design:
 * - Collapsed (`DOCKED_COLLAPSED`, default): ONLY a small flush edge tab (`22dp x 54dp`)
 *   with a chevron arrow (`‹` / `›`) — NO clock, NO icon, NO text.
 * - Expanded (`EXPANDED`, on tab tap): compact dark rounded pill beside the edge tab
 *   containing ONLY:
 *   1. Remaining session countdown (e.g. `4:32`)
 *   2. Compact `Relock` / `Relock (+0.5)` action button
 * - Zero app/browser icons, zero emojis, zero vibration.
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
    private val serviceWindowManager: WindowManager? =
        context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
    private val appWindowManager: WindowManager? =
        context.applicationContext.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
    private var activeWindowManager: WindowManager? = null
    private val prefs: SharedPreferences =
        context.getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)

    var state: PillOverlayState = PillOverlayState.HIDDEN
        private set

    private var rootContainer: LinearLayout? = null
    private var edgeTab: TextView? = null
    private var expandedPanel: LinearLayout? = null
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
            // Default to DOCKED_COLLAPSED: show ONLY the small edge tab with arrow.
            transitionTo(PillOverlayState.DOCKED_COLLAPSED, "show:$reason")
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
                lp.x = 0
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
            val wm = activeWindowManager ?: serviceWindowManager
            if (container != null && isViewAttached) {
                try {
                    wm?.removeViewImmediate(container)
                } catch (t: Throwable) {
                    MizanPillLogger.w(context, "removeViewImmediate failed during destroy($reason)", t)
                }
            }
            activeWindowManager = null
            isViewAttached = false
            isDragging = false
            rootContainer = null
            edgeTab = null
            expandedPanel = null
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
                expandedPanel?.visibility = View.GONE
                container.visibility = View.GONE
                lp.width = 0
                lp.height = 0
                lp.flags = HIDDEN_WINDOW_FLAGS
                safeUpdateViewLayout(container, lp, "apply_hidden:$reason")
            }
            PillOverlayState.DOCKED_COLLAPSED -> {
                expandedPanel?.visibility = View.GONE
                container.visibility = View.VISIBLE
                updateTabAppearance()
                if (!isDragging) {
                    lp.width = WindowManager.LayoutParams.WRAP_CONTENT
                    lp.height = WindowManager.LayoutParams.WRAP_CONTENT
                    lp.flags = VISIBLE_WINDOW_FLAGS
                    lp.gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                    lp.x = 0
                    lp.y = clampY(lp.y)
                    safeUpdateViewLayout(container, lp, "apply_collapsed:$reason")
                    container.requestLayout()
                    container.invalidate()
                }
            }
            PillOverlayState.EXPANDED -> {
                expandedPanel?.visibility = View.VISIBLE
                container.visibility = View.VISIBLE
                updateTabAppearance()
                if (!isDragging) {
                    lp.width = WindowManager.LayoutParams.WRAP_CONTENT
                    lp.height = WindowManager.LayoutParams.WRAP_CONTENT
                    lp.flags = VISIBLE_WINDOW_FLAGS
                    lp.gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                    lp.x = 0
                    lp.y = clampY(lp.y)
                    safeUpdateViewLayout(container, lp, "apply_expanded:$reason")
                    container.requestLayout()
                    container.invalidate()
                }
            }
        }
    }

    private fun ensureViewAttached(): Boolean {
        if (isViewAttached && rootContainer != null && params != null) {
            return true
        }
        if (serviceWindowManager == null && appWindowManager == null) {
            MizanPillLogger.e("WindowManager unavailable; cannot attach pill")
            return false
        }

        isDockedRight = prefs.getBoolean(KEY_PILL_SIDE_RIGHT, true)
        val screenH = context.resources.displayMetrics.heightPixels
        val savedY = clampY(prefs.getInt(KEY_PILL_Y, (screenH * 0.40f).toInt()))

        val container = LinearLayout(uiContext).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_LTR
            visibility = View.VISIBLE
        }

        val tab = TextView(uiContext).apply {
            textSize = 18f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#0B1220"))
            gravity = Gravity.CENTER
            includeFontPadding = false
            elevation = px(6).toFloat()
            layoutParams = LinearLayout.LayoutParams(px(22), px(54))
        }

        val panel = LinearLayout(uiContext).apply {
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
        }
        panel.addView(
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
        panel.addView(
            btn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )

        attachDragAndTapListener(tab, container)

        val candidates = mutableListOf<Pair<Int, WindowManager>>()
        val svcWm = serviceWindowManager
        val appWm = appWindowManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1 && svcWm != null) {
            candidates.add(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY to svcWm)
        }
        val canDraw = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(context)
        } else {
            true
        }
        if (canDraw && appWm != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                candidates.add(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY to appWm)
            } else {
                @Suppress("DEPRECATION")
                candidates.add(WindowManager.LayoutParams.TYPE_PHONE to appWm)
            }
        }

        rootContainer = container
        edgeTab = tab
        expandedPanel = panel
        timeTv = time
        actionBtn = btn
        rebuildDockOrderAndStyle()

        for ((winType, wm) in candidates) {
            val lp = WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.WRAP_CONTENT,
                winType,
                VISIBLE_WINDOW_FLAGS,
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                x = 0
                y = savedY
            }
            try {
                wm.addView(container, lp)
                activeWindowManager = wm
                params = lp
                isViewAttached = true
                state = PillOverlayState.DOCKED_COLLAPSED
                updateTabAppearance()
                container.requestLayout()
                container.invalidate()
                Log.i(
                    MizanPillLogger.TAG,
                    "WindowManager.addView succeeded (winType=$winType, dockedRight=$isDockedRight, y=$savedY)"
                )
                return true
            } catch (t: Throwable) {
                MizanPillLogger.e("WindowManager.addView failed for winType=$winType", t)
            }
        }

        activeWindowManager = null
        rootContainer = null
        edgeTab = null
        expandedPanel = null
        timeTv = null
        actionBtn = null
        params = null
        return false
    }

    private fun attachDragAndTapListener(tab: TextView, container: LinearLayout) {
        var downRawX = 0f
        var downRawY = 0f
        var startLeftX = 0
        var startY = 0

        tab.setOnTouchListener { _, event ->
            val lp = params ?: return@setOnTouchListener false
            if (!isViewAttached) return@setOnTouchListener false
            val screenW = context.resources.displayMetrics.widthPixels

            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    val viewW = container.width.coerceAtLeast(px(22))
                    startLeftX = if (isDockedRight) (screenW - viewW).coerceAtLeast(0) else 0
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
                        val viewW = container.width.coerceAtLeast(px(22))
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
                        transitionTo(next, "tab_tapped")
                    } else {
                        isDragging = false
                        val nextDockedRight = event.rawX > (screenW / 2f)
                        if (nextDockedRight != isDockedRight) {
                            isDockedRight = nextDockedRight
                            rebuildDockOrderAndStyle()
                        }
                        lp.gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
                        lp.x = 0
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
                        lp.x = 0
                        lp.y = clampY(lp.y)
                        safeUpdateViewLayout(container, lp, "drag_cancel_snap")
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun rebuildDockOrderAndStyle() {
        val container = rootContainer ?: return
        val tab = edgeTab ?: return
        val panel = expandedPanel ?: return
        container.removeAllViews()
        val panelLp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            if (isDockedRight) marginEnd = px(6) else marginStart = px(6)
        }
        if (isDockedRight) {
            container.addView(panel, panelLp)
            container.addView(tab)
        } else {
            container.addView(tab)
            container.addView(panel, panelLp)
        }
        updateTabAppearance()
    }

    private fun updateTabAppearance() {
        val tab = edgeTab ?: return
        val r = px(12).toFloat()
        val radii = if (isDockedRight) {
            floatArrayOf(r, r, 0f, 0f, 0f, 0f, r, r)
        } else {
            floatArrayOf(0f, 0f, r, r, r, r, 0f, 0f)
        }
        tab.background = GradientDrawable().apply {
            setColor(Color.parseColor("#D96EA8FE"))
            cornerRadii = radii
        }
        val expanded = state == PillOverlayState.EXPANDED
        tab.text = if (isDockedRight) {
            if (expanded) "›" else "‹"
        } else {
            if (expanded) "‹" else "›"
        }
    }

    private fun safeUpdateViewLayout(
        view: View,
        lp: WindowManager.LayoutParams,
        reason: String
    ) {
        if (!isViewAttached) return
        val wm = activeWindowManager ?: serviceWindowManager ?: return
        try {
            wm.updateViewLayout(view, lp)
        } catch (t: Throwable) {
            MizanPillLogger.e("updateViewLayout failed ($reason)", t)
            if (t is IllegalArgumentException) {
                activeWindowManager = null
                isViewAttached = false
                rootContainer = null
                edgeTab = null
                expandedPanel = null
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
