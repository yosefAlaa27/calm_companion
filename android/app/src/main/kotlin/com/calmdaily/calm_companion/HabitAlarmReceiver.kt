package com.calmdaily.calm_companion

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import androidx.annotation.Keep

@Keep
class HabitAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_FIRE_ALARM = "com.calmdaily.calm_companion.ACTION_FIRE_HABIT_ALARM"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != ACTION_FIRE_ALARM) return

        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val wakeLock = pm.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "mizan360:habit_alarm_receiver"
        )
        try {
            wakeLock.acquire(10_000L)
        } catch (_: Exception) {
        }

        val alarmKey = intent.getStringExtra(HabitAlarmService.EXTRA_ALARM_KEY) ?: ""
        if (alarmKey.isNotEmpty()) {
            HabitAlarmManager.rescheduleAfterTrigger(context, alarmKey)
        }

        val svcIntent = Intent(context, HabitAlarmService::class.java).apply {
            this.action = HabitAlarmService.ACTION_START_ALARM
            putExtras(intent)
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(svcIntent)
            } else {
                context.startService(svcIntent)
            }
        } catch (_: Exception) {
        } finally {
            try {
                if (wakeLock.isHeld) wakeLock.release()
            } catch (_: Exception) {
            }
        }
    }
}
