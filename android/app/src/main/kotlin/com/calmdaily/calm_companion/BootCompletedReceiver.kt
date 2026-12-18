package com.calmdaily.calm_companion

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.annotation.Keep

@Keep
class BootCompletedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action == Intent.ACTION_BOOT_COMPLETED ||
            action == Intent.ACTION_MY_PACKAGE_REPLACED ||
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == Intent.ACTION_TIME_CHANGED ||
            action == "android.intent.action.QUICKBOOT_POWERON" ||
            action == "com.htc.intent.action.QUICKBOOT_POWERON"
        ) {
            // Ensure removed wellbeing/focus foreground notifications & legacy channels never reappear after reboot.
            WellbeingMonitorService.cleanupRemovedNotifications(context)
            // Strict Block endTimestampMs & rules are persisted in SharedPreferences and automatically
            // enforced by MizanAccessibilityService as soon as Android reconnects the Accessibility service.
            HabitAlarmManager.rescheduleAll(context)
            WakeAlarmManager.rescheduleAll(context)
        }
    }
}
