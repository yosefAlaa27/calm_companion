package com.calmdaily.calm_companion

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.util.Log
import androidx.annotation.Keep

@Keep
class WakeAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_FIRE_WAKE_ALARM = "com.calmdaily.calm_companion.ACTION_FIRE_WAKE_ALARM"
    }

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_FIRE_WAKE_ALARM) return

        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val wakeLock = pm?.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "mizan360:wake_alarm_receiver"
        )
        try {
            wakeLock?.acquire(10_000L)
        } catch (_: Exception) {
        }

        val alarmKey = intent.getStringExtra(WakeAlarmService.EXTRA_ALARM_KEY) ?: ""
        if (alarmKey.isNotEmpty()) {
            WakeAlarmManager.rescheduleAfterTrigger(context, alarmKey)
        }

        val svcIntent = Intent(context, WakeAlarmService::class.java).apply {
            action = WakeAlarmService.ACTION_START_RING
            putExtras(intent)
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(svcIntent)
            } else {
                context.startService(svcIntent)
            }
        } catch (t: Throwable) {
            Log.e("MizanWakeReceiver", "Failed to start WakeAlarmService for key=$alarmKey", t)
        } finally {
            try {
                if (wakeLock != null && wakeLock.isHeld) {
                    wakeLock.release()
                }
            } catch (_: Exception) {
            }
        }
    }
}
