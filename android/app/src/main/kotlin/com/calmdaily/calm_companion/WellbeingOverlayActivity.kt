package com.calmdaily.calm_companion

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.CountDownTimer
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class WellbeingOverlayActivity : Activity() {
    companion object {
        const val EXTRA_MODE = "mode"
        const val EXTRA_PACKAGE = "packageName"
        const val EXTRA_APP_NAME = "appName"
        const val EXTRA_CAN_EXTEND = "canExtend"
        const val EXTRA_IS_FOCUS_LOCK = "isFocusLock"
    }

    private var timer: CountDownTimer? = null
    private var targetPkg: String = ""
    private var mode: String = "pause"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        renderFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            renderFromIntent(intent)
        }
    }

    private fun renderFromIntent(intent: Intent) {
        timer?.cancel()
        mode = intent.getStringExtra(EXTRA_MODE) ?: "pause"
        targetPkg = intent.getStringExtra(EXTRA_PACKAGE) ?: ""
        val appName = intent.getStringExtra(EXTRA_APP_NAME) ?: targetPkg
        val canExtend = intent.getBooleanExtra(EXTRA_CAN_EXTEND, false)
        val isFocusLock = intent.getBooleanExtra(EXTRA_IS_FOCUS_LOCK, false)

        val dp = resources.displayMetrics.density
        fun px(v: Int): Int = (v * dp).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#0F131A"))
            setPadding(px(28), px(32), px(28), px(32))
            layoutDirection = View.LAYOUT_DIRECTION_RTL
        }

        val badge = TextView(this).apply {
            text = if (mode == "pause") "⏸️" else "⏳"
            textSize = 46f
            gravity = Gravity.CENTER
        }
        root.addView(badge)

        val title = TextView(this).apply {
            text = if (mode == "pause") {
                "خذ نفسًا"
            } else if (isFocusLock) {
                "تطبيق $appName مقفل أثناء التركيز"
            } else {
                "انتهى وقتك اليوم لتطبيق $appName"
            }
            textSize = 24f
            setTextColor(Color.parseColor("#EFF3F8"))
            setTypeface(null, Typeface.BOLD)
            gravity = Gravity.CENTER
            setPadding(0, px(16), 0, px(10))
        }
        root.addView(title)

        val subtitle = TextView(this).apply {
            text = if (mode == "pause") {
                "هل تود حقًا فتح «$appName» الآن؟ تمهّل 5 ثوانٍ قبل المتابعة."
            } else {
                "لقد استنفدت الحد اليومي المحدد لهذا التطبيق. حافظ على توازن يومك."
            }
            textSize = 15f
            setTextColor(Color.parseColor("#AEC0D4"))
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, px(28))
        }
        root.addView(subtitle)

        if (mode == "pause") {
            val continueBtn = Button(this).apply {
                text = "متابعة (5)"
                isEnabled = false
                textSize = 16f
                setTextColor(Color.WHITE)
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#3B3F54"))
                    cornerRadius = px(14).toFloat()
                }
                setPadding(px(20), px(14), px(20), px(14))
            }
            val lp = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = px(12)
            }
            root.addView(continueBtn, lp)

            continueBtn.setOnClickListener {
                val prefs = getSharedPreferences(
                    WellbeingMonitorService.PREFS_NAME,
                    Context.MODE_PRIVATE
                )
                // Allow a brief window so the monitor doesn't immediately re-trigger
                prefs.edit()
                    .putLong("pass_until_$targetPkg", System.currentTimeMillis() + 30_000L)
                    .apply()
                finish()
            }

            timer = object : CountDownTimer(5000L, 1000L) {
                override fun onTick(millisUntilFinished: Long) {
                    val secs = ((millisUntilFinished + 999) / 1000).toInt()
                    continueBtn.text = "متابعة ($secs)"
                }

                override fun onFinish() {
                    continueBtn.text = "متابعة"
                    continueBtn.isEnabled = true
                    continueBtn.background = GradientDrawable().apply {
                        setColor(Color.parseColor("#5B4BDB"))
                        cornerRadius = px(14).toFloat()
                    }
                }
            }.start()
        } else if (canExtend) {
            val extendBtn = Button(this).apply {
                text = "تمديد 5 دقائق (مرة واحدة اليوم)"
                textSize = 15f
                setTextColor(Color.parseColor("#EFF3F8"))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#1E3A52"))
                    cornerRadius = px(14).toFloat()
                }
                setPadding(px(20), px(14), px(20), px(14))
            }
            val lp = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = px(12)
            }
            extendBtn.setOnClickListener {
                val prefs = getSharedPreferences(
                    WellbeingMonitorService.PREFS_NAME,
                    Context.MODE_PRIVATE
                )
                prefs.edit()
                    .putString("ext_used_$targetPkg", WellbeingMonitorService.todayKey())
                    .apply()
                finish()
            }
            root.addView(extendBtn, lp)
        }

        val closeBtn = Button(this).apply {
            text = "إغلاق"
            textSize = 16f
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#D94F30"))
                cornerRadius = px(14).toFloat()
            }
            setPadding(px(20), px(14), px(20), px(14))
        }
        closeBtn.setOnClickListener { goHomeAndFinish() }
        root.addView(
            closeBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )

        setContentView(root)
    }

    private fun goHomeAndFinish() {
        val homeIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_HOME)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK
        }
        startActivity(homeIntent)
        finish()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        goHomeAndFinish()
    }

    override fun onDestroy() {
        timer?.cancel()
        super.onDestroy()
    }
}
