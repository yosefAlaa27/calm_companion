package com.calmdaily.calm_companion

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder

/**
 * Persists strict-mode focus state and schedules/cancels the 5-second leave check alarm.
 * Notification #8 (`mizan_focus_service`, ID 9101) was intentionally removed per user request,
 * so this class no longer starts an ongoing foreground service notification.
 */
class FocusForegroundService : Service() {
    companion object {
        const val PREFS_NAME = "mizan_native_focus"
        const val KEY_ACTIVE = "focus_active"
        const val KEY_STRICT_MODE = "focus_strict_mode"
        const val KEY_FAILED = "focus_failed"
        const val KEY_FAILED_REASON = "focus_failed_reason"
        const val KEY_FAILED_AT = "focus_failed_at"

        const val ACTION_START = "com.calmdaily.calm_companion.FOCUS_START"
        const val ACTION_STOP = "com.calmdaily.calm_companion.FOCUS_STOP"
        const val ACTION_SCHEDULE_LEAVE_CHECK = "com.calmdaily.calm_companion.FOCUS_SCHEDULE_LEAVE"
        const val ACTION_CANCEL_LEAVE_CHECK = "com.calmdaily.calm_companion.FOCUS_CANCEL_LEAVE"

        const val EXTRA_STRICT_MODE = "strictMode"
        const val EXTRA_PHASE_TITLE = "phaseTitle"
        const val EXTRA_DELAY_MS = "delayMs"

        fun start(context: Context, strictMode: String, @Suppress("UNUSED_PARAMETER") phaseTitle: String) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit()
                .putBoolean(KEY_ACTIVE, true)
                .putString(KEY_STRICT_MODE, strictMode)
                .putBoolean(KEY_FAILED, false)
                .remove(KEY_FAILED_REASON)
                .apply()
        }

        fun stop(context: Context) {
            cancelLeaveAlarm(context)
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().putBoolean(KEY_ACTIVE, false).apply()
            try {
                context.stopService(Intent(context, FocusForegroundService::class.java))
            } catch (_: Exception) {
            }
        }

        fun scheduleLeaveAlarm(context: Context, delayMs: Long) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val pi = leavePendingIntent(context)
            val triggerAt = System.currentTimeMillis() + delayMs
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                } else {
                    alarmManager.setExact(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                }
            } catch (_: Exception) {
                try {
                    alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                } catch (_: Exception) {
                }
            }
        }

        fun cancelLeaveAlarm(context: Context) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            try {
                alarmManager.cancel(leavePendingIntent(context))
            } catch (_: Exception) {
            }
        }

        private fun leavePendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, FocusLeaveAlarmReceiver::class.java)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
            return PendingIntent.getBroadcast(context, 9102, intent, flags)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        stopSelf()
        return START_NOT_STICKY
    }
}
