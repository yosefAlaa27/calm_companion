package com.calmdaily.calm_companion

import android.accessibilityservice.AccessibilityService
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

        // Ignore our own overlay windows (pill LinearLayout, WellbeingOverlayActivity, dialogs).
        // WellbeingOverlayActivity reports its own lifecycle directly to WellbeingMonitorService;
        // only forward MainActivity when the user actually switches into Mizan itself.
        if (pkg == packageName) {
            if (!cls.contains("MainActivity", ignoreCase = true)) {
                return
            }
        }

        // Ignore transient IME/keyboard, edge panels, permission dialogs, and popup windows
        // so they never trigger false app-left hides or pill flicker.
        if (isTransientWindow(pkg, cls)) {
            MizanPillLogger.d(this, "A11y ignored transient window pkg=$pkg cls=$cls")
            return
        }

        if (pkg == "com.android.systemui") {
            if (cls.contains("Recents", ignoreCase = true) ||
                cls.contains("Overview", ignoreCase = true)
            ) {
                MizanPillLogger.d(this, "A11y recents opened cls=$cls")
                WellbeingMonitorService.onAccessibilityRecentsOpened(this)
            }
            return
        }

        WellbeingMonitorService.onAccessibilityForegroundChanged(this, pkg)
    }

    private fun isTransientWindow(pkg: String, cls: String): Boolean {
        val lowerPkg = pkg.lowercase()
        val lowerCls = cls.lowercase()
        if (lowerPkg.contains("inputmethod") ||
            lowerPkg.contains("honeyboard") ||
            lowerPkg.contains("gboard") ||
            lowerPkg.contains("swiftkey") ||
            lowerPkg.contains("cocktailbarservice") ||
            lowerPkg.contains("permissioncontroller") ||
            lowerPkg.contains("autofill")
        ) {
            return true
        }
        if (lowerCls.contains("inputmethod") ||
            lowerCls.contains("softinputwindow") ||
            lowerCls.contains("popupwindow") ||
            lowerCls.contains("toast") ||
            lowerCls.contains("alertdialog")
        ) {
            return true
        }
        return false
    }

    override fun onInterrupt() {}
}
