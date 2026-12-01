package com.calmdaily.calm_companion

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

class FocusLeaveAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val FAILURE_CHANNEL_ID = "mizan_focus_alerts"
        const val FAILURE_NOTIFICATION_ID = 9103
    }

    override fun onReceive(context: Context, intent: Intent?) {
        val prefs = context.getSharedPreferences(
            FocusForegroundService.PREFS_NAME,
            Context.MODE_PRIVATE
        )
        val active = prefs.getBoolean(FocusForegroundService.KEY_ACTIVE, false)
        val strictMode = prefs.getString(FocusForegroundService.KEY_STRICT_MODE, "flexible")
        if (!active || (strictMode != "stayInApp" && strictMode != "faceDown")) {
            return
        }

        prefs.edit()
            .putBoolean(FocusForegroundService.KEY_FAILED, true)
            .putString(FocusForegroundService.KEY_FAILED_REASON, "left_app")
            .putLong(FocusForegroundService.KEY_FAILED_AT, System.currentTimeMillis())
            .putBoolean(FocusForegroundService.KEY_ACTIVE, false)
            .apply()

        try {
            context.stopService(Intent(context, FocusForegroundService::class.java))
        } catch (_: Exception) {
        }

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                FAILURE_CHANNEL_ID,
                "تنبيهات فشل التركيز",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "تنبيه عند مغادرة التطبيق أثناء الوضع الصارم"
            }
            nm.createNotificationChannel(channel)
        }

        val openIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val pi = PendingIntent.getActivity(context, 9103, openIntent, piFlags)

        val notification = NotificationCompat.Builder(context, FAILURE_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("فشلت جلسة التركيز")
            .setContentText("غادرت التطبيق لأكثر من 5 ثوانٍ أثناء الوضع الصارم")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()

        nm.notify(FAILURE_NOTIFICATION_ID, notification)
    }
}
