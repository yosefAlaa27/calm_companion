package com.calmdaily.calm_companion

import android.app.Activity
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.annotation.Keep

/**
 * Compatibility trampoline that forwards any legacy wake-alarm launch directly
 * into [MainActivity] so the full Flutter WakeAlarmRingScreen & mission engine
 * always owns the ringing UI (no direct dismiss/snooze bypass).
 */
@Keep
class WakeAlarmActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
        )
        forwardToMainActivity(intent)
        finish()
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            forwardToMainActivity(intent)
        }
        finish()
    }

    private fun forwardToMainActivity(src: Intent) {
        val alarmJson = src.getStringExtra(WakeAlarmService.EXTRA_ALARM_JSON) ?: "{}"
        val notifId = src.getIntExtra(
            WakeAlarmService.EXTRA_NOTIF_ID,
            WakeAlarmService.NOTIFICATION_ID_BASE
        )
        val target = Intent(this, MainActivity::class.java).apply {
            action = WakeAlarmService.ACTION_OPEN_WAKE_RING
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
            )
            putExtra(WakeAlarmService.EXTRA_ALARM_JSON, alarmJson)
            putExtra(WakeAlarmService.EXTRA_NOTIF_ID, notifId)
        }
        try {
            startActivity(target)
        } catch (_: Exception) {
        }
    }
}
