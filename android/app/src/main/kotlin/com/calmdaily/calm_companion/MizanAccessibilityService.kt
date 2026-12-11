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
        val cls = event.className?.toString() ?: ""

        // Fix pill flicker: ignore our own overlay windows (e.g. FloatingSessionBubbleService LinearLayout)
        // while still forwarding real Activities (MainActivity, WellbeingOverlayActivity).
        if (pkg == packageName && !cls.contains("Activity", ignoreCase = true)) {
            return
        }

        // Ignore transient IME/keyboard and popup windows so they don't trigger fake app-left hides.
        if (isTransientWindow(pkg, cls)) {
            return
        }

        if (pkg == "com.android.systemui") {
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

    private fun isTransientWindow(pkg: String, cls: String): Boolean {
        val lowerPkg = pkg.lowercase()
        val lowerCls = cls.lowercase()
        if (lowerPkg.contains("inputmethod") ||
            lowerPkg.contains("honeyboard") ||
            lowerPkg.contains("gboard") ||
            lowerPkg.contains("swiftkey") ||
            lowerPkg.contains("cocktailbarservice")
        ) {
            return true
        }
        if (lowerCls.contains("inputmethod") ||
            lowerCls.contains("softinputwindow") ||
            lowerCls.contains("popupwindow") ||
            lowerCls.contains("toast")
        ) {
            return true
        }
        return false
    }

    override fun onInterrupt() {}
}
