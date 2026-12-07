package com.calmdaily.calm_companion

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.view.accessibility.AccessibilityEvent
import androidx.annotation.Keep

/**
 * Optional primary foreground detector using TYPE_WINDOW_STATE_CHANGED only.
 * Never reads screen content (android:canRetrieveWindowContent="false").
 */
@Keep
class MizanAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null || event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            return
        }
        val pkg = event.packageName?.toString() ?: return
        if (pkg.isEmpty()) return

        if (pkg == "com.android.systemui") {
            val cls = event.className?.toString() ?: ""
            if (cls.contains("Recents", ignoreCase = true) ||
                cls.contains("Overview", ignoreCase = true)
            ) {
                val recentsIntent = Intent(this, WellbeingMonitorService::class.java).apply {
                    action = WellbeingMonitorService.ACTION_RECENTS_OPENED
                }
                try {
                    startService(recentsIntent)
                } catch (_: Exception) {
                }
            }
            return
        }

        val intent = Intent(this, WellbeingMonitorService::class.java).apply {
            action = WellbeingMonitorService.ACTION_FOREGROUND_CHANGED
            putExtra(WellbeingMonitorService.EXTRA_FOREGROUND_PKG, pkg)
        }
        try {
            startService(intent)
        } catch (_: Exception) {
        }
    }

    override fun onInterrupt() {}
}
