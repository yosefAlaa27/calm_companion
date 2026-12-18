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
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.provider.Settings
import androidx.annotation.Keep
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.util.Locale

/**
 * Foreground service owning the active wake-up alarm lifecycle:
 * - High-importance silent-channel alarm notification (no vibration, no channel sound)
 * - Full-screen intent launching [WakeAlarmActivity] over the lock screen
 * - Native looping audio via [WakeAlarmAudioEngine] on STREAM_ALARM
 */
@Keep
class WakeAlarmService : Service() {
    companion object {
        const val CHANNEL_ID = "mizan_wake_alarms_v1"
        const val NOTIFICATION_ID_BASE = 9500

        const val ACTION_START_RING = "com.calmdaily.calm_companion.WAKE_ALARM_START"
        const val ACTION_DISMISS = "com.calmdaily.calm_companion.WAKE_ALARM_DISMISS"
        const val ACTION_DISMISS_FINAL = "com.calmdaily.calm_companion.WAKE_ALARM_DISMISS_FINAL"
        const val ACTION_KEEP_WAKEUP_CHECK = "com.calmdaily.calm_companion.WAKE_ALARM_KEEP_CHECK"
        const val ACTION_SNOOZE = "com.calmdaily.calm_companion.WAKE_ALARM_SNOOZE"
        const val ACTION_STOP_ALL = "com.calmdaily.calm_companion.WAKE_ALARM_STOP_ALL"

        const val EXTRA_ALARM_KEY = "alarmKey"
        const val EXTRA_REQUEST_CODE = "requestCode"
        const val EXTRA_ALARM_JSON = "alarmJson"
        const val EXTRA_NOTIF_ID = "notifId"

        fun stopIfRunning(context: Context) {
            try {
                val i = Intent(context, WakeAlarmService::class.java).apply {
                    action = ACTION_STOP_ALL
                }
                context.stopService(i)
            } catch (_: Exception) {
            }
        }
    }

    private var activeNotifId: Int = NOTIFICATION_ID_BASE
    private var activeAlarmJson: String = "{}"

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_START_RING
        val incomingNotifId = intent?.getIntExtra(EXTRA_NOTIF_ID, activeNotifId) ?: activeNotifId

        when (action) {
            ACTION_DISMISS -> {
                val jsonStr = intent?.getStringExtra(EXTRA_ALARM_JSON) ?: activeAlarmJson
                val obj = parseJson(jsonStr)
                WakeAlarmAudioEngine.stop(this)
                if (obj.optBoolean("wakeUpCheckEnabled", false) &&
                    !obj.optBoolean("isWakeUpCheck", false)
                ) {
                    WakeAlarmManager.scheduleWakeUpCheck(this, jsonStr)
                }
                cancelAndStop(incomingNotifId)
                return START_NOT_STICKY
            }
            ACTION_DISMISS_FINAL, ACTION_STOP_ALL -> {
                WakeAlarmAudioEngine.stop(this)
                cancelAndStop(incomingNotifId)
                return START_NOT_STICKY
            }
            ACTION_KEEP_WAKEUP_CHECK -> {
                val jsonStr = intent?.getStringExtra(EXTRA_ALARM_JSON) ?: activeAlarmJson
                WakeAlarmAudioEngine.stop(this)
                WakeAlarmManager.scheduleWakeUpCheck(this, jsonStr)
                cancelAndStop(incomingNotifId)
                return START_NOT_STICKY
            }
            ACTION_SNOOZE -> {
                val jsonStr = intent?.getStringExtra(EXTRA_ALARM_JSON) ?: activeAlarmJson
                val obj = parseJson(jsonStr)
                val used = obj.optInt("snoozeCountUsed", 0) + 1
                WakeAlarmAudioEngine.stop(this)
                WakeAlarmManager.scheduleSnoozeAlarm(this, jsonStr, used)
                cancelAndStop(incomingNotifId)
                return START_NOT_STICKY
            }
        }

        val jsonStr = intent?.getStringExtra(EXTRA_ALARM_JSON) ?: "{}"
        activeAlarmJson = jsonStr
        val obj = parseJson(jsonStr)
        val reqCode = intent?.getIntExtra(EXTRA_REQUEST_CODE, 0) ?: 0
        activeNotifId = NOTIFICATION_ID_BASE + (reqCode and 0x7FFFFFFF) % 45

        ensureWakeChannel()

        val activityIntent = Intent(this, WakeAlarmActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
            putExtra(EXTRA_ALARM_JSON, jsonStr)
            putExtra(EXTRA_NOTIF_ID, activeNotifId)
        }

        val notification = buildNotification(activityIntent, activeNotifId, obj)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                activeNotifId,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            )
        } else {
            startForeground(activeNotifId, notification)
        }

        val isWakeUpCheck = obj.optBoolean("isWakeUpCheck", false)
        WakeAlarmAudioEngine.startRing(
            context = this,
            soundType = obj.optString("soundType", "intense"),
            soundId = obj.optString("soundId", "alarm_classic_beep"),
            soundUri = obj.optString("soundUri", ""),
            volumePercent = obj.optInt("volumePercent", 80),
            wakeStyle = if (isWakeUpCheck) "gentle" else obj.optString("wakeStyle", "gentle"),
            gentleRampSeconds = if (isWakeUpCheck) 30 else obj.optInt("gentleRampSeconds", 30),
            extraLoudRampSeconds = obj.optInt("extraLoudRampSeconds", 60)
        )

        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        val km = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        val isUnlockedAndActive = (pm?.isInteractive == true) && (km?.isKeyguardLocked == false)
        val hasOverlay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
        val hasFullScreenIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)
                ?.canUseFullScreenIntent() ?: true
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

    private fun ensureWakeChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val isAr = isArabicLocale()
        val name = if (isAr) "منبّهات الاستيقاظ" else "Wake-up Alarms"
        val desc = if (isAr) {
            "منبّهات الاستيقاظ بملء الشاشة فوق شاشة القفل (بدون اهتزاز)"
        } else {
            "Full-screen wake-up alarms over the lock screen (no vibration)"
        }
        val channel = NotificationChannel(
            CHANNEL_ID,
            name,
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = desc
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setBypassDnd(true)
            enableVibration(false)
            vibrationPattern = null
            // Audio is played exclusively by WakeAlarmAudioEngine (prevents duplicate sound)
            setSound(null, null)
        }
        nm.createNotificationChannel(channel)
    }

    private fun buildNotification(
        activityIntent: Intent,
        notifId: Int,
        obj: JSONObject
    ): Notification {
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val fullScreenPi = PendingIntent.getActivity(this, notifId + 100, activityIntent, piFlags)

        val isAr = isArabicLocale()
        val label = obj.optString("label", "").trim()
        val isTest = obj.optBoolean("isTest", false)
        val title = when {
            label.isNotEmpty() -> label
            isTest -> if (isAr) "منبّه تجريبي" else "Test Alarm"
            else -> if (isAr) "منبّه الاستيقاظ" else "Wake-up Alarm"
        }
        val body = if (isAr) "اضغط لفتح شاشة المنبّه" else "Tap to open alarm screen"

        val canFullScreen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            (getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager)
                ?.canUseFullScreenIntent() ?: true
        } else {
            true
        }

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setSilent(true)
            .setContentIntent(fullScreenPi)

        if (canFullScreen) {
            builder.setFullScreenIntent(fullScreenPi, true)
        }

        return builder.build()
    }

    private fun cancelAndStop(notifId: Int) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        nm?.cancel(activeNotifId)
        nm?.cancel(notifId)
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

    private fun parseJson(raw: String): JSONObject {
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            JSONObject()
        }
    }

    private fun isArabicLocale(): Boolean {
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

    override fun onDestroy() {
        WakeAlarmAudioEngine.stop(this)
        super.onDestroy()
    }
}
