package com.calmdaily.calm_companion

import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import androidx.annotation.Keep
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Legacy foreground service retired: app blocking, website blocking, and Strict Block
 * now run directly via [MizanAccessibilityService] with ZERO persistent notification.
 *
 * Keeps shared preference constants/helpers and performs startup/boot cleanup of all
 * removed notification channels and pending IDs (#1-#4, #8-#11, and legacy vibrating channels).
 */
@Keep
class WellbeingMonitorService : Service() {
    companion object {
        const val PREFS_NAME = "mizan_native_wellbeing"
        const val KEY_STRICT_END_MS = "strict_block_end_ms"
        const val KEY_STRICT_TARGETS = "strict_block_targets"

        private val REMOVED_CHANNEL_IDS = listOf(
            "mizan_wellbeing_monitor",
            "mizan_wellbeing_bg_silent",
            "mizan_wellbeing_warn",
            "mizan_wellbeing_session",
            "mizan_focus_service",
            "mizan_focus_alerts",
            "mizan_focus_notifications",
            "mizan_habit_reminders",
            "mizan_habit_alarms",
            "mizan_habit_alarms_v2",
            "mizan_habit_alarms_v3_sound_only",
            "mizan_wake_alarms_v1"
        )

        private val REMOVED_NOTIFICATION_IDS = listOf(
            9001, 9002, 9101, 9103, 9201, 9202, 9203, 9204
        )

        fun cleanupRemovedNotifications(context: Context) {
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                    ?: return
                for (id in REMOVED_NOTIFICATION_IDS) {
                    try {
                        nm.cancel(id)
                    } catch (_: Exception) {
                    }
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    for (channelId in REMOVED_CHANNEL_IDS) {
                        try {
                            nm.deleteNotificationChannel(channelId)
                        } catch (_: Exception) {
                        }
                    }
                }
            } catch (_: Exception) {
            }
        }

        fun notifyOverlayActive(
            context: Context,
            active: Boolean,
            targetPkg: String,
            enteredSession: Boolean
        ) {
            MizanAccessibilityService.onOverlayStateChanged(
                context = context,
                active = active,
                targetPkg = targetPkg,
                enteredSession = enteredSession
            )
        }

        fun hasAnyActiveRules(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val strictEnd = prefs.getLong(KEY_STRICT_END_MS, 0L)
            if (strictEnd > System.currentTimeMillis()) return true
            for ((key, value) in prefs.all) {
                if (key.startsWith("rule_v3_") && value is String) {
                    try {
                        val json = JSONObject(value)
                        if (json.optBoolean("enabled", true)) return true
                    } catch (_: Exception) {
                    }
                }
                if (key.startsWith("limit_") && (value as? Int ?: 0) > 0) return true
                if (key.startsWith("lock_") && (value as? Boolean == true)) return true
                if (key.startsWith("pause_") && (value as? Boolean == true)) return true
            }
            return false
        }

        fun startIfNeeded(context: Context) {
            // Accessibility-only blocking: never start a foreground service or post notification #1.
            cleanupRemovedNotifications(context)
            stop(context)
        }

        fun stop(context: Context) {
            FloatingSessionBubbleService.hide(context)
            cleanupRemovedNotifications(context)
            try {
                context.stopService(Intent(context, WellbeingMonitorService::class.java))
            } catch (_: Exception) {
            }
        }

        fun todayKey(): String =
            SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

        fun hourKey(): String =
            SimpleDateFormat("yyyy-MM-dd:HH", Locale.US).format(Date())
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        cleanupRemovedNotifications(this)
        stopSelf()
        return START_NOT_STICKY
    }
}
