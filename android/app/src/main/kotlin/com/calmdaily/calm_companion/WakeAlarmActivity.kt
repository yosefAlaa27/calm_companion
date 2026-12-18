package com.calmdaily.calm_companion

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import androidx.annotation.Keep
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Full-screen wake-up alarm Activity shown over the lock screen.
 * Stage 1: Large live time, label, simple Dismiss button, and conditional
 * Snooze button (shown only when snooze is enabled, count remains, and strict mode is off).
 * Stage 2 will host Math / Typing / Shake missions and failsafe inside this screen.
 */
@Keep
class WakeAlarmActivity : Activity() {
    private var alarmJsonStr: String = "{}"
    private var notifId: Int = WakeAlarmService.NOTIFICATION_ID_BASE
    private var timeTv: TextView? = null
    private var isAr: Boolean = true
    private var backCallback: Any? = null

    private val clockHandler = Handler(Looper.getMainLooper())
    private val clockTicker = object : Runnable {
        override fun run() {
            updateClockText()
            clockHandler.postDelayed(this, 15_000L)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureLockScreenWindow()
        registerBackBlocker()
        renderFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            setIntent(intent)
            renderFromIntent(intent)
        }
    }

    private fun configureLockScreenWindow() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON
        )
    }

    private fun registerBackBlocker() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val cb = OnBackInvokedCallback {
                // Explicit dismiss or snooze action required while ringing
            }
            backCallback = cb
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                OnBackInvokedDispatcher.PRIORITY_DEFAULT,
                cb
            )
        }
    }

    private fun renderFromIntent(intent: Intent) {
        alarmJsonStr = intent.getStringExtra(WakeAlarmService.EXTRA_ALARM_JSON) ?: "{}"
        notifId = intent.getIntExtra(
            WakeAlarmService.EXTRA_NOTIF_ID,
            WakeAlarmService.NOTIFICATION_ID_BASE
        )

        val obj = try {
            JSONObject(alarmJsonStr)
        } catch (_: Exception) {
            JSONObject()
        }

        isAr = readIsArabic()
        val label = obj.optString("label", "").trim()
        val isWakeUpCheck = obj.optBoolean("isWakeUpCheck", false)
        val snoozeEnabled = obj.optBoolean("snoozeEnabled", true)
        val snoozeDuration = obj.optInt("snoozeDurationMinutes", 5).coerceIn(1, 60)
        val snoozeMax = obj.optInt("snoozeMaxCount", 3).coerceIn(1, 10)
        val snoozeUsed = obj.optInt("snoozeCountUsed", 0).coerceAtLeast(0)
        val canSnooze = !isWakeUpCheck && snoozeEnabled && snoozeUsed < snoozeMax

        val dp = resources.displayMetrics.density
        fun px(v: Int): Int = (v * dp).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setBackgroundColor(Color.parseColor("#0B0F17"))
            setPadding(px(28), px(56), px(28), px(40))
            layoutDirection = if (isAr) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
        }

        val badgeText = when {
            isWakeUpCheck -> if (isAr) "التحقق من الاستيقاظ" else "WAKE-UP CHECK"
            else -> if (isAr) "منبّه الاستيقاظ" else "WAKE-UP ALARM"
        }
        val badgeTv = TextView(this).apply {
            text = badgeText
            textSize = 13f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#93C5FD"))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#1E293B"))
                cornerRadius = px(20).toFloat()
            }
            setPadding(px(16), px(7), px(16), px(7))
        }
        root.addView(
            badgeTv,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = px(28) }
        )

        val clockTv = TextView(this).apply {
            textSize = 62f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#F8FAFC"))
            gravity = Gravity.CENTER
        }
        timeTv = clockTv
        updateClockText()
        root.addView(
            clockTv,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = px(12) }
        )

        if (label.isNotEmpty()) {
            val labelTv = TextView(this).apply {
                text = label
                textSize = 22f
                setTypeface(null, Typeface.BOLD)
                setTextColor(Color.parseColor("#CBD5E1"))
                gravity = Gravity.CENTER
                setPadding(px(8), 0, px(8), px(16))
            }
            root.addView(labelTv)
        }

        // Spacer pushes action buttons to bottom ergonomically
        val spacer = View(this)
        root.addView(spacer, LinearLayout.LayoutParams(0, 0, 1f))

        val dismissBtn = Button(this).apply {
            text = if (isWakeUpCheck) {
                if (isAr) "نعم، إيقاف كامل" else "Yes, fully dismiss"
            } else {
                if (isAr) "إيقاف المنبّه" else "Dismiss"
            }
            textSize = 18f
            setTypeface(null, Typeface.BOLD)
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#4F7B63"))
                cornerRadius = px(28).toFloat()
            }
            setPadding(px(24), px(18), px(24), px(18))
            setOnClickListener {
                dispatchServiceAction(
                    if (isWakeUpCheck) {
                        WakeAlarmService.ACTION_DISMISS_FINAL
                    } else {
                        WakeAlarmService.ACTION_DISMISS
                    }
                )
            }
        }
        root.addView(
            dismissBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = px(14) }
        )

        if (isWakeUpCheck) {
            val keepBtn = Button(this).apply {
                text = if (isAr) "إبقاء التحقق مفعّلاً" else "Keep wake-up check active"
                textSize = 16f
                setTypeface(null, Typeface.BOLD)
                isAllCaps = false
                setTextColor(Color.parseColor("#E2E8F0"))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#181F2E"))
                    setStroke(px(1), Color.parseColor("#334155"))
                    cornerRadius = px(28).toFloat()
                }
                setPadding(px(24), px(16), px(24), px(16))
                setOnClickListener {
                    dispatchServiceAction(WakeAlarmService.ACTION_KEEP_WAKEUP_CHECK)
                }
            }
            root.addView(
                keepBtn,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                )
            )
        }

        if (canSnooze) {
            val remaining = snoozeMax - snoozeUsed
            val snoozeLabel = if (isAr) {
                "غفوة $snoozeDuration د (متبقي $remaining)"
            } else {
                "Snooze $snoozeDuration min ($remaining left)"
            }
            val snoozeBtn = Button(this).apply {
                text = snoozeLabel
                textSize = 16f
                setTypeface(null, Typeface.BOLD)
                isAllCaps = false
                setTextColor(Color.parseColor("#E2E8F0"))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#181F2E"))
                    setStroke(px(1), Color.parseColor("#334155"))
                    cornerRadius = px(28).toFloat()
                }
                setPadding(px(24), px(16), px(24), px(16))
                setOnClickListener { dispatchServiceAction(WakeAlarmService.ACTION_SNOOZE) }
            }
            root.addView(
                snoozeBtn,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                )
            )
        }

        setContentView(root)
        clockHandler.removeCallbacks(clockTicker)
        clockHandler.postDelayed(clockTicker, 15_000L)
    }

    private fun updateClockText() {
        // Strictly 12-hour AM/PM format
        val loc = if (isAr) Locale("ar") else Locale.US
        timeTv?.text = SimpleDateFormat("h:mm a", loc).format(Date())
    }

    private fun readIsArabic(): Boolean {
        return try {
            val fp = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val prefix = fp.getString("flutter.active_prefix", "guest_") ?: "guest_"
            val lang = fp.getString("flutter.${prefix}mizan_locale", null)
                ?: fp.getString("flutter.mizan_locale", null)
                ?: Locale.getDefault().language
            lang.lowercase(Locale.US).startsWith("ar")
        } catch (_: Exception) {
            true
        }
    }

    private fun dispatchServiceAction(action: String) {
        val svcIntent = Intent(this, WakeAlarmService::class.java).apply {
            this.action = action
            putExtra(WakeAlarmService.EXTRA_NOTIF_ID, notifId)
            putExtra(WakeAlarmService.EXTRA_ALARM_JSON, alarmJsonStr)
        }
        try {
            startService(svcIntent)
        } catch (_: Exception) {
        }
        finish()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // Explicit dismiss or snooze action required while ringing
    }

    override fun onDestroy() {
        clockHandler.removeCallbacks(clockTicker)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            (backCallback as? OnBackInvokedCallback)?.let {
                try {
                    onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it)
                } catch (_: Exception) {
                }
            }
        }
        super.onDestroy()
    }
}
