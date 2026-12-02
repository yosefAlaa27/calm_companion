package com.calmdaily.calm_companion

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

class FocusForegroundService : Service() {
    companion object {
        const val CHANNEL_ID = "mizan_focus_service"
        const val NOTIFICATION_ID = 9101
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

        fun start(context: Context, strictMode: String, phaseTitle: String) {
            val intent = Intent(context, FocusForegroundService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_STRICT_MODE, strictMode)
                putExtra(EXTRA_PHASE_TITLE, phaseTitle)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
            }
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
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.cancel(FocusLeaveAlarmReceiver.FAILURE_NOTIFICATION_ID)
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
        when (intent?.action) {
            ACTION_STOP -> {
                stop(this)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_SCHEDULE_LEAVE_CHECK -> {
                val delayMs = intent.getLongExtra(EXTRA_DELAY_MS, 5000L)
                scheduleLeaveAlarm(this, delayMs)
                return START_STICKY
            }
            ACTION_CANCEL_LEAVE_CHECK -> {
                cancelLeaveAlarm(this)
                return START_STICKY
            }
            else -> {
                val strictMode = intent?.getStringExtra(EXTRA_STRICT_MODE) ?: "flexible"
                val phaseTitle = intent?.getStringExtra(EXTRA_PHASE_TITLE) ?: "جلسة تركيز جارية"
                val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                prefs.edit()
                    .putBoolean(KEY_ACTIVE, true)
                    .putString(KEY_STRICT_MODE, strictMode)
                    .putBoolean(KEY_FAILED, false)
                    .remove(KEY_FAILED_REASON)
                    .apply()

                createNotificationChannel()
                val notification = buildNotification(phaseTitle)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        NOTIFICATION_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                    )
                } else {
                    startForeground(NOTIFICATION_ID, notification)
                }
                return START_STICKY
            }
        }
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val active = prefs.getBoolean(KEY_ACTIVE, false)
        val strictMode = prefs.getString(KEY_STRICT_MODE, "flexible") ?: "flexible"
        if (active && (strictMode == "stayInApp" || strictMode == "faceDown")) {
            prefs.edit()
                .putBoolean(KEY_ACTIVE, false)
                .putBoolean(KEY_FAILED, true)
                .putString(KEY_FAILED_REASON, "killed")
                .putLong(KEY_FAILED_AT, System.currentTimeMillis())
                .apply()
            cancelLeaveAlarm(this)
        }
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "جلسة التركيز",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "إشعار مستمر أثناء جلسة التركيز"
                setShowBadge(false)
            }
            nm.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(phaseTitle: String): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val pendingIntent = PendingIntent.getActivity(this, 9101, launchIntent, piFlags)

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("جلسة تركيز جارية")
            .setContentText(phaseTitle)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(pendingIntent)
            .build()
    }
}
