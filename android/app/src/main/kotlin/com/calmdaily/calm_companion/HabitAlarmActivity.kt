package com.calmdaily.calm_companion

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.annotation.Keep

@Keep
class HabitAlarmActivity : Activity() {
    private var habitId: String = ""
    private var alarmTitle: String = "تذكير عادة"
    private var alarmBody: String = ""
    private var iconKey: String = "alarm"
    private var accentColor: Int = Color.parseColor("#7C6AF2")
    private var dateKey: String = ""
    private var notifId: Int = HabitAlarmService.NOTIFICATION_ID_BASE
    private var isTest: Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        configureLockScreenWindow()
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

    private fun renderFromIntent(intent: Intent) {
        habitId = intent.getStringExtra(HabitAlarmService.EXTRA_HABIT_ID) ?: ""
        alarmTitle = intent.getStringExtra(HabitAlarmService.EXTRA_TITLE) ?: "تذكير عادة"
        alarmBody = intent.getStringExtra(HabitAlarmService.EXTRA_BODY)
            ?: "حان الآن وقت عادتك — خذ خطوة هادئة نحو هدفك."
        iconKey = intent.getStringExtra(HabitAlarmService.EXTRA_ICON_KEY) ?: "alarm"
        accentColor = intent.getIntExtra(
            HabitAlarmService.EXTRA_ACCENT_COLOR,
            Color.parseColor("#7C6AF2")
        )
        dateKey = intent.getStringExtra(HabitAlarmService.EXTRA_DATE_KEY) ?: ""
        notifId = intent.getIntExtra(
            HabitAlarmService.EXTRA_ALARM_ID,
            HabitAlarmService.NOTIFICATION_ID_BASE
        )
        isTest = intent.getBooleanExtra(HabitAlarmService.EXTRA_IS_TEST, false)

        val dp = resources.displayMetrics.density
        fun px(v: Int): Int = (v * dp).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#0D1017"))
            setPadding(px(28), px(40), px(28), px(36))
            layoutDirection = View.LAYOUT_DIRECTION_RTL
        }

        val iconCircle = FrameLayout(this).apply {
            val fillAlpha = Color.argb(
                44,
                Color.red(accentColor),
                Color.green(accentColor),
                Color.blue(accentColor)
            )
            val strokeAlpha = Color.argb(
                130,
                Color.red(accentColor),
                Color.green(accentColor),
                Color.blue(accentColor)
            )
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(fillAlpha)
                setStroke(px(2), strokeAlpha)
            }
        }
        val iconImg = ImageView(this).apply {
            setImageResource(HabitIconMapper.resolveDrawable(iconKey))
            setColorFilter(accentColor)
        }
        iconCircle.addView(iconImg, FrameLayout.LayoutParams(px(46), px(46), Gravity.CENTER))
        root.addView(
            iconCircle,
            LinearLayout.LayoutParams(px(96), px(96)).apply {
                bottomMargin = px(24)
            }
        )

        val titleTv = TextView(this).apply {
            text = alarmTitle
            textSize = 24f
            setTypeface(null, Typeface.BOLD)
            setTextColor(Color.parseColor("#F1F5F9"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(12))
        }
        root.addView(titleTv)

        val bodyTv = TextView(this).apply {
            text = alarmBody
            textSize = 15f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = Gravity.CENTER
            setLineSpacing(0f, 1.35f)
            setPadding(0, 0, 0, px(44))
        }
        root.addView(bodyTv)

        val doneBtn = Button(this).apply {
            text = "تمّت ✓"
            textSize = 17f
            setTypeface(null, Typeface.BOLD)
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#4F7B63"))
                cornerRadius = px(28).toFloat()
            }
            setPadding(px(24), px(16), px(24), px(16))
            setOnClickListener { dispatchServiceAction(HabitAlarmService.ACTION_DONE) }
        }
        root.addView(
            doneBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = px(12) }
        )

        val snoozeBtn = Button(this).apply {
            text = "ذكّرني بعد 15 دقيقة"
            textSize = 16f
            setTypeface(null, Typeface.BOLD)
            isAllCaps = false
            setTextColor(Color.parseColor("#E2E8F0"))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#181D29"))
                setStroke(px(1), Color.parseColor("#334155"))
                cornerRadius = px(28).toFloat()
            }
            setPadding(px(24), px(15), px(24), px(15))
            setOnClickListener { dispatchServiceAction(HabitAlarmService.ACTION_SNOOZE) }
        }
        root.addView(
            snoozeBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { bottomMargin = px(12) }
        )

        val dismissBtn = Button(this).apply {
            text = "تخطّي اليوم"
            textSize = 15f
            isAllCaps = false
            setTextColor(Color.parseColor("#94A3B8"))
            background = GradientDrawable().apply {
                setColor(Color.TRANSPARENT)
                cornerRadius = px(24).toFloat()
            }
            setPadding(px(20), px(12), px(20), px(12))
            setOnClickListener { dispatchServiceAction(HabitAlarmService.ACTION_DISMISS) }
        }
        root.addView(
            dismissBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )

        setContentView(root)
    }

    private fun dispatchServiceAction(action: String) {
        val svcIntent = Intent(this, HabitAlarmService::class.java).apply {
            this.action = action
            putExtra(HabitAlarmService.EXTRA_ALARM_ID, notifId)
            putExtra(HabitAlarmService.EXTRA_HABIT_ID, habitId)
            putExtra(HabitAlarmService.EXTRA_TITLE, alarmTitle)
            putExtra(HabitAlarmService.EXTRA_BODY, alarmBody)
            putExtra(HabitAlarmService.EXTRA_ICON_KEY, iconKey)
            putExtra(HabitAlarmService.EXTRA_ACCENT_COLOR, accentColor)
            putExtra(HabitAlarmService.EXTRA_DATE_KEY, dateKey)
            putExtra(HabitAlarmService.EXTRA_IS_TEST, isTest)
        }
        try {
            startService(svcIntent)
        } catch (_: Exception) {
        }
        finish()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // Explicit button action required for alarm clock
    }
}
