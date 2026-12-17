package com.calmdaily.calm_companion

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.provider.Settings
import androidx.annotation.Keep
import androidx.core.app.NotificationCompat

@Keep
class HabitAlarmService : Service() {
    companion object {
        // Brand new channel ID (v3) with vibration disabled so existing installs migrate cleanly
        const val CHANNEL_ID = "mizan_habit_alarms_v3"
        private val LEGACY_CHANNEL_IDS = listOf("mizan_habit_alarms", "mizan_habit_alarms_v2")
        const val NOTIFICATION_ID_BASE = 9400

        fun migrateAlarmChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            for (oldId in LEGACY_CHANNEL_IDS) {
                try {
                    nm.deleteNotificationChannel(oldId)
                } catch (_: Exception) {
                }
            }
        }

        const val ACTION_START_ALARM = "com.calmdaily.calm_companion.HABIT_ALARM_START"
        const val ACTION_DONE = "com.calmdaily.calm_companion.HABIT_ALARM_DONE"
        const val ACTION_SNOOZE = "com.calmdaily.calm_companion.HABIT_ALARM_SNOOZE"
        const val ACTION_DISMISS = "com.calmdaily.calm_companion.HABIT_ALARM_DISMISS"

        const val EXTRA_ALARM_KEY = "alarmKey"
        const val EXTRA_ALARM_ID = "alarmId"
        const val EXTRA_HABIT_ID = "habitId"
        const val EXTRA_TITLE = "title"
        const val EXTRA_BODY = "body"
        const val EXTRA_ICON_KEY = "iconKey"
        const val EXTRA_ACCENT_COLOR = "accentColor"
        const val EXTRA_DATE_KEY = "dateKey"
        const val EXTRA_IS_TEST = "isTest"
    }

    private var mediaPlayer: MediaPlayer? = null
    private var activeNotifId = NOTIFICATION_ID_BASE

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_START_ALARM
        val habitId = intent?.getStringExtra(EXTRA_HABIT_ID) ?: ""
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "تذكير عادة"
        val body = intent?.getStringExtra(EXTRA_BODY) ?: "حان وقت عادتك الآن"
        val iconKey = intent?.getStringExtra(EXTRA_ICON_KEY) ?: "alarm"
        val accentColor = intent?.getIntExtra(EXTRA_ACCENT_COLOR, 0xFF7C6AF2.toInt()) ?: 0xFF7C6AF2.toInt()
        val dateKey = intent?.getStringExtra(EXTRA_DATE_KEY) ?: ""
        val alarmId = intent?.getIntExtra(EXTRA_ALARM_ID, NOTIFICATION_ID_BASE) ?: NOTIFICATION_ID_BASE
        val isTest = intent?.getBooleanExtra(EXTRA_IS_TEST, false) ?: false

        when (action) {
            ACTION_DONE -> {
                stopAlarmPlayback()
                HabitAlarmManager.recordHabitDoneFromAlarm(this, habitId, dateKey)
                cancelAndStop(alarmId)
                return START_NOT_STICKY
            }
            ACTION_SNOOZE -> {
                stopAlarmPlayback()
                HabitAlarmManager.scheduleSnoozeAlarm(
                    context = this,
                    habitId = habitId.ifBlank { "snooze" },
                    title = title,
                    body = body,
                    iconKey = iconKey,
                    accentColor = accentColor,
                    minutes = HabitAlarmManager.getSnoozeMinutes(this)
                )
                cancelAndStop(alarmId)
                return START_NOT_STICKY
            }
            ACTION_DISMISS -> {
                stopAlarmPlayback()
                cancelAndStop(alarmId)
                return START_NOT_STICKY
            }
        }

        activeNotifId = NOTIFICATION_ID_BASE + (alarmId % 50)
        ensureAlarmChannel()

        val activityIntent = Intent(this, HabitAlarmActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
            putExtra(EXTRA_ALARM_ID, activeNotifId)
            putExtra(EXTRA_HABIT_ID, habitId)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_BODY, body)
            putExtra(EXTRA_ICON_KEY, iconKey)
            putExtra(EXTRA_ACCENT_COLOR, accentColor)
            putExtra(EXTRA_DATE_KEY, dateKey)
            putExtra(EXTRA_IS_TEST, isTest)
        }

        val notification = buildAlarmNotification(
            activityIntent = activityIntent,
            notifId = activeNotifId,
            habitId = habitId,
            title = title,
            body = body,
            iconKey = iconKey,
            accentColor = accentColor,
            dateKey = dateKey,
            isTest = isTest
        )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                activeNotifId,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            )
        } else {
            startForeground(activeNotifId, notification)
        }

        startLoopingAlarmAudio()

        // When unlocked/in use, Android downgrades fullScreenIntent to heads-up only.
        // If overlay permission is granted, also launch the full-screen alarm Activity directly.
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val isUnlockedAndActive = pm.isInteractive && !km.isKeyguardLocked
        val hasOverlay = Settings.canDrawOverlays(this)
        val hasFullScreenIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).canUseFullScreenIntent()
        } else {
            true
        }

        if (hasOverlay || (!isUnlockedAndActive && hasFullScreenIntent)) {
            try {
                startActivity(activityIntent)
            } catch (_: Exception) {
            }
        }

        return START_NOT_STICKY
    }

    private fun cancelAndStop(notifId: Int) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.cancel(activeNotifId)
        nm.cancel(notifId)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (_: Exception) {
        }
        stopSelf()
    }

    private fun ensureAlarmChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        migrateAlarmChannels(this)
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val alarmSound = Uri.parse("android.resource://$packageName/${R.raw.habit_alarm}")
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val channel = NotificationChannel(
            CHANNEL_ID,
            "منبّه العادات (كامل الشاشة)",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "تنبيهات المنبّه الكامل للعادات المهمة حتى على شاشة القفل"
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setBypassDnd(true)
            enableVibration(false)
            vibrationPattern = null
            setSound(alarmSound, attrs)
        }
        nm.createNotificationChannel(channel)
    }

    private fun buildAlarmNotification(
        activityIntent: Intent,
        notifId: Int,
        habitId: String,
        title: String,
        body: String,
        iconKey: String,
        accentColor: Int,
        dateKey: String,
        isTest: Boolean
    ): Notification {
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val fullScreenPi = PendingIntent.getActivity(this, notifId + 1, activityIntent, piFlags)

        fun actionPending(action: String, offset: Int): PendingIntent {
            val i = Intent(this, HabitAlarmService::class.java).apply {
                this.action = action
                putExtra(EXTRA_ALARM_ID, notifId)
                putExtra(EXTRA_HABIT_ID, habitId)
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
                putExtra(EXTRA_ICON_KEY, iconKey)
                putExtra(EXTRA_ACCENT_COLOR, accentColor)
                putExtra(EXTRA_DATE_KEY, dateKey)
                putExtra(EXTRA_IS_TEST, isTest)
            }
            return PendingIntent.getService(this, notifId + offset, i, piFlags)
        }

        val canFullScreen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).canUseFullScreenIntent()
        } else {
            true
        }

        val isAr = isArabicLocale()
        val safeTitle = title.ifBlank { if (isAr) "تذكير عادة" else "Habit Reminder" }
        val safeBody = body.ifBlank {
            if (isAr) "حان وقت عادتك الآن" else "Time for your habit"
        }
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(safeTitle)
            .setContentText(safeBody)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(fullScreenPi)
            .addAction(0, if (isAr) "تمّت ✓" else "Mark as done", actionPending(ACTION_DONE, 2))
            .addAction(0, HabitAlarmManager.formatSnoozeLabel(this, isAr, longForm = false), actionPending(ACTION_SNOOZE, 3))

        if (canFullScreen) {
            builder.setFullScreenIntent(fullScreenPi, true)
        }

        return builder.build().apply {
            flags = flags or Notification.FLAG_INSISTENT
        }
    }

    private fun isArabicLocale(): Boolean {
        return try {
            val fp = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val prefix = fp.getString("flutter.active_prefix", "guest_") ?: "guest_"
            val lang = fp.getString("flutter.${prefix}mizan_locale", null)
                ?: fp.getString("flutter.mizan_locale", null)
                ?: java.util.Locale.getDefault().language
            lang.lowercase(java.util.Locale.US).startsWith("ar")
        } catch (_: Exception) {
            true
        }
    }

    private fun startLoopingAlarmAudio() {
        stopAlarmPlayback()
        try {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val player = MediaPlayer()
            player.setAudioAttributes(attrs)
            val rawUri = Uri.parse("android.resource://$packageName/${R.raw.habit_alarm}")
            var hasSource = false
            try {
                player.setDataSource(this@HabitAlarmService, rawUri)
                hasSource = true
            } catch (_: Exception) {
                val sysAlarm = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                if (sysAlarm != null) {
                    player.setDataSource(this@HabitAlarmService, sysAlarm)
                    hasSource = true
                }
            }
            if (hasSource) {
                player.isLooping = true
                player.prepare()
                player.start()
                mediaPlayer = player
            } else {
                player.release()
            }
        } catch (_: Exception) {
        }
    }

    private fun stopAlarmPlayback() {
        try {
            mediaPlayer?.stop()
            mediaPlayer?.release()
        } catch (_: Exception) {
        }
        mediaPlayer = null
    }

    override fun onDestroy() {
        stopAlarmPlayback()
        super.onDestroy()
    }
}
