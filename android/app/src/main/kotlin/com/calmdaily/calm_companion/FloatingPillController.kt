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
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.abs

/**
 * Explicit overlay visibility/interaction state machine.
 * Only [FloatingPillController] (owned exclusively by [WellbeingMonitorService])
 * may create, update, or remove the WindowManager pill view.
 */
enum class PillOverlayState {
    HIDDEN,
    DOCKED_COLLAPSED,
    EXPANDED,
    BLOCKED_FULLSCREEN
}

/**
 * Debug-gated logger for tracing pill visibility transitions via `adb logcat -s MizanPill`.
 * Flip [ENABLE_TEMP_DEBUG_LOGS] to false once on-device verification is complete.
 */
object MizanPillLogger {
    const val TAG = "MizanPill"
    const val ENABLE_TEMP_DEBUG_LOGS = false

    private fun isEnabled(context: Context?): Boolean {
        if (ENABLE_TEMP_DEBUG_LOGS) return true
        val flags = context?.applicationInfo?.flags ?: 0
        return (flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
    }

    fun d(context: Context?, message: String) {
        if (isEnabled(context)) {
            Log.d(TAG, message)
        }
    }

    fun w(context: Context?, message: String, error: Throwable? = null) {
        if (isEnabled(context)) {
            if (error != null) {
                Log.w(TAG, message, error)
            } else {
                Log.w(TAG, message)
            }
        }
    }
}

/**
 * Sole owner of the floating edge-docked pill overlay view.
 *
 * Guarantees:
 * - Single WindowManager view created at most once while [WellbeingMonitorService] runs;
 *   hidden states use View.GONE + 0x0 + FLAG_NOT_TOUCHABLE (no repeated addView/removeView).
 * - Strict WRAP_CONTENT + FLAG_NOT_FOCUSABLE + FLAG_NOT_TOUCH_MODAL + FLAG_LAYOUT_NO_LIMITS
 *   when visible, so the overlay can never cover the full screen or steal keyboard focus.
 * - Right-edge docking uses Gravity.TOP | Gravity.RIGHT with x = 0 (and left uses Gravity.LEFT, x = 0),
 *   eliminating measure()/screenWidth mismatch jumps during expand/collapse or rotation.
 * - All mutations run strictly on the main Looper.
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
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS

        private const val HIDDEN_WINDOW_FLAGS =
            VISIBLE_WINDOW_FLAGS or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val windowManager: WindowManager? =
        context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
    private val prefs: SharedPreferences =
        context.getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)

    var state: PillOverlayState = PillOverlayState.HIDDEN
        private set

    private var rootContainer: LinearLayout? = null
    private var edgeTab: TextView? = null
    private var expandedPanel: LinearLayout? = null
    private var iconView: ImageView? = null
    private var timeTv: TextView? = null
    private var actionBtn: TextView? = null
    private var params: WindowManager.LayoutParams? = null

    private var isViewAttached = false
    private var isDockedRight = false
    private var isDragging = false

    private var activePackage = ""
    private var activeMethod = "mindfulPause"
    private var lastTimeText = ""
    private var lastActionText = ""

    private var pendingHideRunnable: Runnable? = null

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }

    /**
     * Shows or updates the floating pill in place.
     * Returns true if the overlay is active/handling display, false if overlay permission is missing
     * (so caller can fall back to the ongoing notification).
     */
    fun showOrUpdate(
        pkg: String,
        method: String,
        timeText: String,
        actionText: String,
        reason: String
    ): Boolean {
        if (Looper.myLooper() != Looper.getMainLooper()) {
            val canDraw = Settings.canDrawOverlays(context)
            mainHandler.post { showOrUpdate(pkg, method, timeText, actionText, reason) }
            return canDraw
        }

        cancelPendingHide("show_or_update:$reason")

        if (state == PillOverlayState.BLOCKED_FULLSCREEN) {
            MizanPillLogger.d(
                context,
                "ignore showOrUpdate(pkg=$pkg, reason=$reason) while state=BLOCKED_FULLSCREEN"
            )
            return true
        }

        if (!Settings.canDrawOverlays(context)) {
            if (isViewAttached || state != PillOverlayState.HIDDEN) {
                destroy("overlay_permission_revoked")
            }
            return false
        }

        if (!ensureViewAttached()) {
            return false
        }

        val pkgChanged = pkg != activePackage
        activePackage = pkg
        activeMethod = method

        if (pkgChanged) {
            updateAppIcon()
        }
        if (timeText != lastTimeText) {
            lastTimeText = timeText
            timeTv?.text = timeText
        }
        if (actionText != lastActionText) {
            lastActionText = actionText
            actionBtn?.text = actionText
        }

        if (state == PillOverlayState.HIDDEN) {
            transitionTo(PillOverlayState.DOCKED_COLLAPSED, "show:$reason")
        }
        return true
    }

    /**
     * Debounced hide for transient app switches / window changes so brief interruptions never flicker.
     */
    fun scheduleHide(reason: String, delayMs: Long = HIDE_DEBOUNCE_MS) {
        runOnMain {
            if (state == PillOverlayState.HIDDEN || state == PillOverlayState.BLOCKED_FULLSCREEN) {
                return@runOnMain
            }
            if (pendingHideRunnable != null) {
                return@runOnMain
            }
            MizanPillLogger.d(
                context,
                "scheduleHide(delay=${delayMs}ms, reason=$reason, currentState=$state, pkg=$activePackage)"
            )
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

    /**
     * Immediate hide (screen off, explicit Relock/End button, session expired, etc.).
     */
    fun hideImmediately(reason: String) {
        runOnMain {
            cancelPendingHide("hideImmediately:$reason")
            if (state != PillOverlayState.HIDDEN) {
                transitionTo(PillOverlayState.HIDDEN, reason)
            }
        }
    }

    /**
     * Enters BLOCKED_FULLSCREEN synchronously so the floating pill and full-screen overlay never overlap or fight.
     */
    fun enterBlockedFullscreen(reason: String) {
        runOnMain {
            cancelPendingHide("enterBlockedFullscreen:$reason")
            if (state != PillOverlayState.BLOCKED_FULLSCREEN) {
                transitionTo(PillOverlayState.BLOCKED_FULLSCREEN, reason)
            }
        }
    }

    /**
     * Leaves BLOCKED_FULLSCREEN when [WellbeingOverlayActivity] closes.
     */
    fun exitBlockedFullscreen(reason: String) {
        runOnMain {
            if (state == PillOverlayState.BLOCKED_FULLSCREEN) {
                transitionTo(PillOverlayState.HIDDEN, "exit_fullscreen:$reason")
            }
        }
    }

    /**
     * Keeps docked position inside bounds after screen rotation or display resize.
     */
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

    /**
     * Tears down the overlay view synchronously. Called on service onDestroy() or permission revocation.
     */
    fun destroy(reason: String) {
        runOnMain {
            cancelPendingHide("destroy:$reason")
            val prev = state
            state = PillOverlayState.HIDDEN
            MizanPillLogger.d(context, "destroy(reason=$reason, prevState=$prev, attached=$isViewAttached)")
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
            edgeTab = null
            expandedPanel = null
            iconView = null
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
        val prev = state
        if (prev == next) return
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
                }
            }
        }
    }

    private fun ensureViewAttached(): Boolean {
        if (isViewAttached && rootContainer != null && params != null) {
            return true
        }
        val wm = windowManager
        if (wm == null) {
            MizanPillLogger.w(context, "WindowManager unavailable; cannot attach pill")
            return false
        }
        if (!Settings.canDrawOverlays(context)) {
            return false
        }

        isDockedRight = prefs.getBoolean(KEY_PILL_SIDE_RIGHT, false)
        val screenH = context.resources.displayMetrics.heightPixels
        val savedY = clampY(prefs.getInt(KEY_PILL_Y, (screenH * 0.42f).toInt()))

        val windowType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val lp = WindowManager.LayoutParams(
            0,
            0,
            windowType,
            HIDDEN_WINDOW_FLAGS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or (if (isDockedRight) Gravity.RIGHT else Gravity.LEFT)
            x = 0
            y = savedY
        }

        val container = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_LTR
            visibility = View.GONE
        }

        val tab = TextView(context).apply {
            textSize = 15f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#0B1220"))
            gravity = Gravity.CENTER
            layoutParams = LinearLayout.LayoutParams(px(26), px(60))
        }

        val panel = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_LTR
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#EB1A1C21"))
                setStroke(px(1), Color.parseColor("#2E313A"))
                cornerRadius = px(24).toFloat()
            }
            setPadding(px(10), px(7), px(8), px(7))
            visibility = View.GONE
        }

        val icon = ImageView(context).apply {
            scaleType = ImageView.ScaleType.FIT_CENTER
        }
        panel.addView(
            icon,
            LinearLayout.LayoutParams(px(24), px(24)).apply {
                marginEnd = px(8)
            }
        )

        val time = TextView(context).apply {
            textSize = 14f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        }
        panel.addView(
            time,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                marginEnd = px(8)
            }
        )

        val btn = TextView(context).apply {
            textSize = 13f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#292C35"))
                cornerRadius = px(20).toFloat()
            }
            setPadding(px(12), px(6), px(12), px(6))
            filterTouchesWhenObscured = true
            setOnClickListener {
                val pkg = activePackage
                val method = activeMethod
                MizanPillLogger.d(context, "actionButtonClicked(pkg=$pkg, method=$method)")
                hideImmediately("action_button_clicked")
                onActionClicked(pkg, method)
            }
        }
        panel.addView(btn)

        attachDragAndTapListener(tab, container)

        // Attach to WindowManager FIRST; only keep references if addView succeeds.
        return try {
            rootContainer = container
            edgeTab = tab
            expandedPanel = panel
            iconView = icon
            timeTv = time
            actionBtn = btn
            params = lp
            rebuildDockOrderAndStyle()
            wm.addView(container, lp)
            isViewAttached = true
            MizanPillLogger.d(
                context,
                "WindowManager.addView succeeded (dockedRight=$isDockedRight, y=$savedY)"
            )
            true
        } catch (t: Throwable) {
            MizanPillLogger.w(context, "WindowManager.addView failed", t)
            isViewAttached = false
            rootContainer = null
            edgeTab = null
            expandedPanel = null
            iconView = null
            timeTv = null
            actionBtn = null
            params = null
            false
        }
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
                    val viewW = container.width.coerceAtLeast(px(26))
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
                        val viewW = container.width.coerceAtLeast(px(26))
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
                        MizanPillLogger.d(
                            context,
                            "drag snapped (dockedRight=$isDockedRight, y=${lp.y})"
                        )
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
        val r = px(14).toFloat()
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

    private fun updateAppIcon() {
        val iv = iconView ?: return
        if (activePackage.isBlank()) {
            iv.setImageResource(R.mipmap.ic_launcher)
            return
        }
        try {
            val drawable = context.packageManager.getApplicationIcon(activePackage)
            iv.setImageDrawable(drawable)
        } catch (_: Exception) {
            iv.setImageResource(R.mipmap.ic_launcher)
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
            MizanPillLogger.w(context, "updateViewLayout failed ($reason)", t)
            // If WindowManager says the view is no longer attached, reset cleanly so next show can re-attach.
            if (t is IllegalArgumentException) {
                isViewAttached = false
                rootContainer = null
                params = null
                state = PillOverlayState.HIDDEN
            }
        }
    }

    private fun clampY(rawY: Int): Int {
        val screenH = context.resources.displayMetrics.heightPixels
        val minY = px(40)
        val maxY = (screenH - px(96)).coerceAtLeast(minY)
        return rawY.coerceIn(minY, maxY)
    }

    private fun px(v: Int): Int = (v * context.resources.displayMetrics.density).toInt()
}
