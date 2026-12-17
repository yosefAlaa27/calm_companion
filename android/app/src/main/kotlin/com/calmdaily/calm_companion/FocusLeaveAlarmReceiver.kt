package com.calmdaily.calm_companion

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Records strict-mode focus failure when the user leaves the app for > 5 seconds.
 * Notification #9 (`mizan_focus_alerts`, ID 9103) was intentionally removed per user request.
 */
class FocusLeaveAlarmReceiver : BroadcastReceiver() {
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
    }
}
