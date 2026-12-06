package com.calmdaily.calm_companion

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.view.accessibility.AccessibilityEvent

/**
 * Optional primary foreground detector using TYPE_WINDOW_STATE_CHANGED only.
 * Never reads screen content (android:canRetrieveWindowContent="false").
 */
class MizanAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null || event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            return
        }
        val pkg = event.packageName?.toString() ?: return
        if (pkg.isEmpty() || pkg == packageName || pkg == "com.android.systemui") {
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
