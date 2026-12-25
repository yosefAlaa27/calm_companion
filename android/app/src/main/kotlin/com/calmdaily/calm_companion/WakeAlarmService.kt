package com.calmdaily.calm_companion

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
import android.util.Log
import androidx.annotation.Keep
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.util.Locale

/**
 * Foreground service owning the active wake-up alarm lifecycle:
 * - Minimally technical silent foreground-service anchor (IMPORTANCE_MIN, zero sound,
 *   zero vibration, zero heads-up banner) strictly required by Android 8+ to keep
 *   mediaPlayback audio alive when triggered from background.
 * - Directly launches [MainActivity] into the Flutter WakeAlarmRingScreen over the lock screen.
 * - Native looping audio via [WakeAlarmAudioEngine] on STREAM_ALARM.
 */
@Keep
class WakeAlarmService : Service() {
    companion object {
        private const val TAG = "MizanWakeService"
        const val CHANNEL_ID = "mizan_wake_alarms_fgs_min"
        private const val LEGACY_CHANNEL_ID = "mizan_wake_alarms_v1"
        const val NOTIFICATION_ID_BASE = 9500
        private const val PREFS_WAKE = "mizan_native_wake_alarms"
        private const val KEY_ACTIVE_RING_JSON = "active_ring_alarm_json"
        private const val KEY_ACTIVE_RING_NOTIF_ID = "active_ring_notif_id"

        const val ACTION_START_RING = "com.calmdaily.calm_companion.WAKE_ALARM_START"
        const val ACTION_OPEN_WAKE_RING = "com.calmdaily.calm_companion.OPEN_WAKE_ALARM_RING"
        const val ACTION_DISMISS = "com.calmdaily.calm_companion.WAKE_ALARM_DISMISS"
        const val ACTION_DISMISS_FINAL = "com.calmdaily.calm_companion.WAKE_ALARM_DISMISS_FINAL"
        const val ACTION_KEEP_WAKEUP_CHECK = "com.calmdaily.calm_companion.WAKE_ALARM_KEEP_CHECK"
        const val ACTION_SNOOZE = "com.calmdaily.calm_companion.WAKE_ALARM_SNOOZE"
        const val ACTION_STOP_ALL = "com.calmdaily.calm_companion.WAKE_ALARM_STOP_ALL"

        const val EXTRA_ALARM_KEY = "alarmKey"
        const val EXTRA_REQUEST_CODE = "requestCode"
        const val EXTRA_ALARM_JSON = "alarmJson"
        const val EXTRA_NOTIF_ID = "notifId"

        fun saveActiveRingingAlarm(context: Context, alarmJson: String, notifId: Int) {
            try {
                context.getSharedPreferences(PREFS_WAKE, Context.MODE_PRIVATE)
                    .edit()
                    .putString(KEY_ACTIVE_RING_JSON, alarmJson)
                    .putInt(KEY_ACTIVE_RING_NOTIF_ID, notifId)
                    .apply()
            } catch (_: Exception) {
            }
        }

        fun clearActiveRingingAlarm(context: Context) {
            try {
                context.getSharedPreferences(PREFS_WAKE, Context.MODE_PRIVATE)
                    .edit()
                    .remove(KEY_ACTIVE_RING_JSON)
                    .remove(KEY_ACTIVE_RING_NOTIF_ID)
                    .apply()
            } catch (_: Exception) {
            }
        }

        fun getActiveRingingAlarm(context: Context): Map<String, Any>? {
            return try {
                val prefs = context.getSharedPreferences(PREFS_WAKE, Context.MODE_PRIVATE)
                val json = prefs.getString(KEY_ACTIVE_RING_JSON, null)
                if (json.isNullOrBlank()) return null
                val notifId = prefs.getInt(KEY_ACTIVE_RING_NOTIF_ID, NOTIFICATION_ID_BASE)
                mapOf(
                    "alarmJson" to json,
                    "notifId" to notifId
                )
            } catch (_: Exception) {
                null
            }
        }

        fun stopIfRunning(context: Context) {
            clearActiveRingingAlarm(context)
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
        saveActiveRingingAlarm(this, jsonStr, activeNotifId)

        ensureWakeChannel()

        // Launch MainActivity directly into the full Flutter WakeAlarmRingScreen
        // so real alarms execute the exact same mission engine as Preview (no bypass).
        val activityIntent = Intent(this, MainActivity::class.java).apply {
            this.action = ACTION_OPEN_WAKE_RING
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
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
            extraLoudRampSeconds = obj.optInt("extraLoudRampSeconds", 60),
            onMaxRingTimeout = {
                Log.i(TAG, "30-min failsafe timeout fired; stopping WakeAlarmService")
                cancelAndStop(activeNotifId)
            }
        )

        // Launch MainActivity directly into the full Flutter WakeAlarmRingScreen
        // over the lock screen (no heads-up notification banner).
        try {
            startActivity(activityIntent)
        } catch (t: Throwable) {
            Log.e(TAG, "startActivity(MainActivity) failed during wake alarm", t)
        }

        return START_NOT_STICKY
    }

    private fun ensureWakeChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        try {
            nm.deleteNotificationChannel(LEGACY_CHANNEL_ID)
        } catch (_: Exception) {
        }
        val isAr = isArabicLocale()
        val name = if (isAr) "تشغيل صوت المنبّه (تقني)" else "Alarm Audio Service"
        val desc = if (isAr) {
            "قناة تقنية صامتة مطلوبة من النظام لتشغيل صوت المنبّه في الخلفية بدون إشعارات منبثقة"
        } else {
            "Silent technical OS foreground-service channel required to play alarm audio from background (no banners)"
        }
        val channel = NotificationChannel(
            CHANNEL_ID,
            name,
            NotificationManager.IMPORTANCE_MIN
        ).apply {
            description = desc
            lockscreenVisibility = Notification.VISIBILITY_SECRET
            setShowBadge(false)
            enableLights(false)
            enableVibration(false)
            vibrationPattern = null
            setSound(null, null)
        }
        nm.createNotificationChannel(channel)
    }

    private fun buildNotification(
        activityIntent: Intent,
        notifId: Int,
        @Suppress("UNUSED_PARAMETER") obj: JSONObject
    ): Notification {
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val openPi = PendingIntent.getActivity(this, notifId + 100, activityIntent, piFlags)

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setVisibility(NotificationCompat.VISIBILITY_SECRET)
            .setOngoing(true)
            .setAutoCancel(false)
            .setSilent(true)
            .setShowWhen(false)
            .setOnlyAlertOnce(true)
            .setContentIntent(openPi)
            .build()
    }

    private fun cancelAndStop(notifId: Int) {
        clearActiveRingingAlarm(this)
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
