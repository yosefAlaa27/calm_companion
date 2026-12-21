package com.calmdaily.calm_companion

import android.accessibilityservice.AccessibilityService
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import androidx.annotation.Keep
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale

/**
 * Accessibility-based blocking engine for Mizan 360:
 * - Enforces ALL v3 App & Website Limit rules using the exact JSON schema produced by
 *   Flutter's `AppLimitRule.toJson()`:
 *     `useLimit`, `launchCount`, `waitTimer`, `mindfulPause`, `specificIntervals`
 *     (including full-day block), and `quickBlock` (`quickBlockEndMs`), plus legacy keys.
 * - Enforces Website Blocking across Chrome, Brave, Edge, Firefox, Samsung Internet,
 *   Opera, DuckDuckGo, Vivaldi, Kiwi, Yandex, Mi Browser, UC Browser, etc.
 * - Enforces Strict Block (apps, websites, and Settings/Uninstall bypass prevention),
 *   surviving reboots.
 * - Tracks local foreground usage seconds as a real-time fallback alongside
 *   [UsageStatsManager] so `useLimit` never stalls when UsageStats lags.
 */
@Keep
class MizanAccessibilityService : AccessibilityService() {

    companion object {
        @Volatile
        private var instance: MizanAccessibilityService? = null

        fun isRunning(): Boolean = instance != null

        private val BROWSER_URL_VIEW_IDS: Map<String, List<String>> = mapOf(
            "com.android.chrome" to listOf("com.android.chrome:id/url_bar"),
            "com.chrome.beta" to listOf("com.chrome.beta:id/url_bar"),
            "com.chrome.dev" to listOf("com.chrome.dev:id/url_bar"),
            "com.chrome.canary" to listOf("com.chrome.canary:id/url_bar"),
            "com.brave.browser" to listOf("com.brave.browser:id/url_bar"),
            "com.brave.browser_beta" to listOf("com.brave.browser_beta:id/url_bar"),
            "com.brave.browser_nightly" to listOf("com.brave.browser_nightly:id/url_bar"),
            "com.microsoft.emmx" to listOf("com.microsoft.emmx:id/url_bar"),
            "com.microsoft.emmx.beta" to listOf("com.microsoft.emmx.beta:id/url_bar"),
            "org.mozilla.firefox" to listOf("org.mozilla.firefox:id/mozac_browser_toolbar_url_view", "org.mozilla.firefox:id/url_bar_title"),
            "org.mozilla.firefox_beta" to listOf("org.mozilla.firefox_beta:id/mozac_browser_toolbar_url_view", "org.mozilla.firefox_beta:id/url_bar_title"),
            "org.mozilla.fenix" to listOf("org.mozilla.fenix:id/mozac_browser_toolbar_url_view", "org.mozilla.fenix:id/url_bar_title"),
            "org.mozilla.focus" to listOf("org.mozilla.focus:id/display_url", "org.mozilla.focus:id/urlView"),
            "com.sec.android.app.sbrowser" to listOf("com.sec.android.app.sbrowser:id/location_bar_edit_text", "com.sec.android.app.sbrowser:id/location_bar_url_text"),
            "com.sec.android.app.sbrowser.beta" to listOf("com.sec.android.app.sbrowser.beta:id/location_bar_edit_text", "com.sec.android.app.sbrowser.beta:id/location_bar_url_text"),
            "com.opera.browser" to listOf("com.opera.browser:id/url_field"),
            "com.opera.mini.native" to listOf("com.opera.mini.native:id/url_field"),
            "com.opera.gx" to listOf("com.opera.gx:id/url_field"),
            "com.duckduckgo.mobile.android" to listOf("com.duckduckgo.mobile.android:id/omnibarTextInput"),
            "com.vivaldi.browser" to listOf("com.vivaldi.browser:id/url_bar"),
            "com.kiwibrowser.browser" to listOf("com.kiwibrowser.browser:id/url_bar"),
            "com.yandex.browser" to listOf("com.yandex.browser:id/bro_omnibar_address_title_text", "com.yandex.browser:id/bro_omnibar_address_edit_text"),
            "com.mi.globalbrowser" to listOf("com.mi.globalbrowser:id/url", "com.mi.globalbrowser:id/url_bar"),
            "com.android.browser" to listOf("com.android.browser:id/url"),
            "com.UCMobile.intl" to listOf("com.UCMobile.intl:id/url")
        )

        private val URL_VIEW_ID_HINTS = listOf(
            "url_bar",
            "url_field",
            "location_bar",
            "omnibar",
            "address_bar",
            "mozac_browser_toolbar_url_view",
            "display_url"
        )

        private val BYPASS_SETTINGS_PACKAGES = setOf(
            "com.android.settings",
            "com.android.packageinstaller",
            "com.google.android.packageinstaller",
            "com.samsung.android.packageinstaller"
        )

        private val BYPASS_KEYWORDS = listOf(
            "calm_companion",
            "mizan",
            "ميزان",
            "accessibility",
            "إمكانية الوصول",
            "إمكانية الدخول",
            "force stop",
            "إيقاف إجباري",
            "uninstall",
            "إلغاء التثبيت",
            "app info",
            "معلومات التطبيق",
            "device admin",
            "مسؤول الجهاز"
        )

        fun performHomeIfConnected(): Boolean {
            val svc = instance ?: return false
            return try {
                svc.performGlobalAction(GLOBAL_ACTION_HOME)
            } catch (_: Exception) {
                false
            }
        }

        fun onRuleUpdated(targetKey: String) {
            val svc = instance ?: return
            svc.handler.post {
                svc.pillController?.hideImmediately("rule_updated:$targetKey")
                if (svc.blockWindowController?.currentTargetKey == targetKey) {
                    svc.blockWindowController?.dismiss()
                }
            }
        }

        fun onAllRulesCleared() {
            val svc = instance ?: return
            svc.handler.post {
                svc.cancelBrowserWebsiteUpgradeProbe()
                svc.handler.removeCallbacks(svc.tickRunnable)
                svc.tickScheduled = false
                svc.currentBrowserDomain = null
                svc.blockWindowController?.dismiss()
                svc.pillController?.hideImmediately("all_rules_cleared")
            }
        }

        fun onOverlayStateChanged(
            context: Context,
            active: Boolean,
            targetPkg: String,
            enteredSession: Boolean
        ) {
            val svc = instance ?: return
            svc.handler.post {
                svc.overlayVisible = active
                if (active) {
                    svc.pillController?.hideImmediately("overlay_visible:$targetPkg")
                } else if (enteredSession && targetPkg.isNotEmpty()) {
                    if (!targetPkg.startsWith("web:")) {
                        svc.currentForegroundPkg = targetPkg
                        val keep = svc.evaluateAppRule(targetPkg, isTick = false)
                        if (keep) svc.scheduleTick()
                    }
                }
            }
        }

        private val BLOCKED_NON_WEB_SCHEMES = setOf(
            "about", "chrome", "brave", "edge", "firefox", "opera",
            "file", "javascript", "content", "data", "view-source", "chrome-native"
        )

        fun normalizeDomain(raw: String?): String? {
            if (raw.isNullOrBlank()) return null
            val trimmed = raw.trim()
            // Reject autocomplete strings, search queries, and multi-word labels.
            if (trimmed.contains(' ') || trimmed.contains('\n') || trimmed.contains('\t')) {
                return null
            }
            return normalizeSingleDomainToken(trimmed)
        }

        private fun normalizeSingleDomainToken(raw: String): String? {
            var s = raw.trim().lowercase(Locale.US)
            if (s.isEmpty() || s.contains(" ") || s.contains("\n") || s.contains("\t")) return null
            val schemeIdx = s.indexOf("://")
            if (schemeIdx >= 0) {
                val scheme = s.substring(0, schemeIdx)
                if (scheme != "http" && scheme != "https") return null
                s = s.substring(schemeIdx + 3)
            } else {
                val colonBeforeSlash = s.indexOf(':')
                if (colonBeforeSlash > 0) {
                    val maybeScheme = s.substring(0, colonBeforeSlash)
                    if (BLOCKED_NON_WEB_SCHEMES.contains(maybeScheme)) return null
                }
            }
            val atIdx = s.indexOf('@')
            if (atIdx >= 0 && atIdx < s.indexOf('/').let { if (it < 0) s.length else it }) {
                s = s.substring(atIdx + 1)
            }
            val slashIdx = s.indexOfAny(charArrayOf('/', '?', '#'))
            if (slashIdx >= 0) {
                s = s.substring(0, slashIdx)
            }
            val colonIdx = s.indexOf(':')
            if (colonIdx >= 0) {
                s = s.substring(0, colonIdx)
            }
            for (prefix in listOf("www.", "m.", "mobile.")) {
                if (s.startsWith(prefix) && s.length > prefix.length + 2) {
                    s = s.substring(prefix.length)
                }
            }
            s = s.trimEnd('.')
            if (s.length < 4 || !s.contains('.')) return null
            val valid = s.all { it in 'a'..'z' || it in '0'..'9' || it == '.' || it == '-' }
            if (!valid || s.startsWith('.') || s.startsWith('-') || s.endsWith('-')) return null
            if (s.contains("..")) return null
            val lastDot = s.lastIndexOf('.')
            val tld = s.substring(lastDot + 1)
            if (lastDot < 1 || tld.length < 2 || tld.length > 15 || !tld.all { it in 'a'..'z' }) return null
            return s
        }

        fun domainMatches(visited: String, ruleDomain: String): Boolean {
            val v = visited.trim().lowercase(Locale.US)
            val r = ruleDomain.trim().lowercase(Locale.US)
            if (v.isEmpty() || r.isEmpty()) return false
            return v == r || v.endsWith(".$r")
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var pillController: FloatingPillController? = null
    private var blockWindowController: WellbeingBlockWindowController? = null
    private var currentForegroundPkg: String? = null
    private var currentBrowserDomain: String? = null
    private var lastTrackedDomain: String? = null
    private var lastTrackedDomainMs: Long = 0L
    private var lastWebsitePruneDay: String = ""
    private var overlayVisible: Boolean = false
    private var overlayActivityLaunchMs: Long = 0L
    private var lastUrlScanMs: Long = 0L
    private var lastOverlayLaunchMs: Long = 0L
    private var lastOverlayTarget: String = ""
    private var tickScheduled: Boolean = false
    private var upgradeProbePkg: String? = null
    private var upgradeProbeDeadlineMs: Long = 0L

    private fun isShowingBrowserAppOverlay(browserPkg: String? = null): Boolean {
        val controller = blockWindowController
        if (controller != null && controller.isShowing) {
            val active = controller.currentTargetKey
            if (active.isNotEmpty() && !active.startsWith("web:") && isSupportedBrowser(active)) {
                return browserPkg == null || active == browserPkg
            }
            return false
        }
        if ((WellbeingOverlayActivity.isCurrentlyVisible || overlayVisible) &&
            lastOverlayTarget.isNotEmpty() &&
            !lastOverlayTarget.startsWith("web:") &&
            isSupportedBrowser(lastOverlayTarget)
        ) {
            return browserPkg == null || lastOverlayTarget == browserPkg
        }
        return false
    }

    private val browserWebsiteUpgradeRunnable = object : Runnable {
        override fun run() {
            val targetBrowser = upgradeProbePkg ?: return
            if (System.currentTimeMillis() >= upgradeProbeDeadlineMs) {
                cancelBrowserWebsiteUpgradeProbe()
                return
            }
            if (!isShowingBrowserAppOverlay(targetBrowser) || !hasAnyWebsiteRules()) {
                cancelBrowserWebsiteUpgradeProbe()
                return
            }
            val webRes = checkBrowserWebsiteRules(targetBrowser, isTick = false)
            if (webRes.blocked) {
                cancelBrowserWebsiteUpgradeProbe()
                return
            }
            handler.postDelayed(this, 300L)
        }
    }

    private fun startBrowserWebsiteUpgradeProbe(browserPkg: String) {
        if (!isSupportedBrowser(browserPkg) || !hasAnyWebsiteRules()) return
        cancelBrowserWebsiteUpgradeProbe()
        upgradeProbePkg = browserPkg
        upgradeProbeDeadlineMs = System.currentTimeMillis() + 3_000L
        handler.postDelayed(browserWebsiteUpgradeRunnable, 300L)
    }

    private fun cancelBrowserWebsiteUpgradeProbe() {
        handler.removeCallbacks(browserWebsiteUpgradeRunnable)
        upgradeProbePkg = null
        upgradeProbeDeadlineMs = 0L
    }

    private fun isAnyOverlayCurrentlyVisible(): Boolean {
        if (blockWindowController?.isShowing == true) return true
        if (WellbeingOverlayActivity.isCurrentlyVisible) return true
        // Safety guard: if Android BAL silently dropped WellbeingOverlayActivity,
        // never stay stuck forever thinking the overlay is visible.
        if (overlayVisible && System.currentTimeMillis() - overlayActivityLaunchMs > 2_500L) {
            overlayVisible = false
        }
        return overlayVisible
    }

    private val tickRunnable = object : Runnable {
        override fun run() {
            tickScheduled = false
            val pkg = currentForegroundPkg ?: return
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            if (pm != null && !pm.isInteractive) {
                pillController?.hideImmediately("screen_off")
                return
            }
            if (isAnyOverlayCurrentlyVisible()) {
                if (isSupportedBrowser(pkg) &&
                    isShowingBrowserAppOverlay(pkg) &&
                    hasAnyWebsiteRules()
                ) {
                    checkBrowserWebsiteRules(pkg, isTick = false)
                }
                return
            }
            var keepTicking = false
            var preserveWebsitePill = false
            if (isSupportedBrowser(pkg)) {
                val webKeep = checkBrowserWebsiteRules(pkg, isTick = true)
                if (webKeep.blocked) return
                if (webKeep.needsTick) keepTicking = true
                preserveWebsitePill = webKeep.showingPill
            }
            if (evaluateAppRule(pkg, isTick = true, preserveWebsitePill = preserveWebsitePill)) {
                keepTicking = true
            }
            if (keepTicking) {
                scheduleTick()
            }
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        WellbeingMonitorService.cleanupRemovedNotifications(this)
        blockWindowController = WellbeingBlockWindowController(
            context = this,
            onGoHome = { _, isWebsite ->
                cancelBrowserWebsiteUpgradeProbe()
                currentBrowserDomain = null
                currentForegroundPkg = null
                handler.removeCallbacks(tickRunnable)
                tickScheduled = false
                if (isWebsite) {
                    try {
                        performGlobalAction(GLOBAL_ACTION_BACK)
                    } catch (_: Exception) {
                    }
                    handler.postDelayed({
                        try {
                            performGlobalAction(GLOBAL_ACTION_HOME)
                        } catch (_: Exception) {
                        }
                    }, 120L)
                } else {
                    try {
                        performGlobalAction(GLOBAL_ACTION_HOME)
                    } catch (_: Exception) {
                    }
                }
            },
            onSessionEntered = { targetKey ->
                if (!targetKey.startsWith("web:")) {
                    currentForegroundPkg = targetKey
                    val keep = evaluateAppRule(targetKey, isTick = false)
                    if (keep) scheduleTick()
                } else {
                    currentForegroundPkg?.let {
                        if (isSupportedBrowser(it)) {
                            checkBrowserWebsiteRules(it, isTick = false)
                        }
                    }
                    scheduleTick()
                }
            },
            onClosed = { _ ->
                cancelBrowserWebsiteUpgradeProbe()
                overlayVisible = false
            }
        )
        pillController = FloatingPillController(this) { targetKey, method ->
            if (method == "mindfulPause") {
                val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
                val stateKey = "state_v3_$targetKey"
                val st = loadState(prefs, stateKey)
                val remSec = st.optInt("activeSessionRemainingSec", 0)
                val totalSec = st.optInt("activeSessionTotalSec", 0)
                // Refund +0.5 session when less than half of the session has elapsed.
                if (totalSec > 0 && remSec * 2 > totalSec) {
                    val used = st.optDouble("sessionsUsedToday", 0.0)
                    st.put("sessionsUsedToday", (used - 0.5).coerceAtLeast(0.0))
                }
                st.put("activeSessionRemainingSec", 0)
                prefs.edit()
                    .putString(stateKey, st.toString())
                    .putLong("pass_until_$targetKey", 0L)
                    .apply()
                if (targetKey.startsWith("web:")) {
                    val browserPkg = currentForegroundPkg
                    if (browserPkg != null && isSupportedBrowser(browserPkg)) {
                        val webRes = checkBrowserWebsiteRules(browserPkg, isTick = false)
                        if (!webRes.blocked) {
                            performGlobalAction(GLOBAL_ACTION_HOME)
                        }
                    } else {
                        performGlobalAction(GLOBAL_ACTION_HOME)
                    }
                } else {
                    evaluateAppRule(targetKey, isTick = false)
                }
            } else {
                if (targetKey.startsWith("web:")) {
                    try {
                        performGlobalAction(GLOBAL_ACTION_BACK)
                    } catch (_: Exception) {
                    }
                    handler.postDelayed({
                        try {
                            performGlobalAction(GLOBAL_ACTION_HOME)
                        } catch (_: Exception) {
                        }
                    }, 120L)
                } else {
                    try {
                        performGlobalAction(GLOBAL_ACTION_HOME)
                    } catch (_: Exception) {
                    }
                }
            }
        }
    }

    override fun onDestroy() {
        handler.removeCallbacks(tickRunnable)
        cancelBrowserWebsiteUpgradeProbe()
        tickScheduled = false
        blockWindowController?.dismiss()
        blockWindowController = null
        pillController?.destroy("a11y_destroy")
        pillController = null
        if (instance === this) {
            instance = null
        }
        super.onDestroy()
    }

    override fun onInterrupt() {}

    private fun isSupportedBrowser(pkg: String): Boolean {
        if (BROWSER_URL_VIEW_IDS.containsKey(pkg)) return true
        val lower = pkg.lowercase(Locale.US)
        return lower.contains("browser") || lower.contains("chrome") || lower.contains("firefox")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val eventType = event.eventType
        if (eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            eventType != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED &&
            eventType != AccessibilityEvent.TYPE_WINDOWS_CHANGED
        ) {
            return
        }

        val pkg = event.packageName?.toString()
            ?: try {
                rootInActiveWindow?.packageName?.toString()
            } catch (_: Exception) {
                null
            }
            ?: return
        if (pkg.isEmpty()) return
        val cls = event.className?.toString() ?: ""

        if (isTransientWindow(pkg, cls)) return

        if (pkg == packageName) {
            if (cls.contains("WellbeingOverlayActivity", ignoreCase = true)) {
                overlayVisible = true
                pillController?.hideImmediately("overlay_activity")
                return
            }
            if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
                cls.contains("MainActivity", ignoreCase = true)
            ) {
                recordLeftForeground(currentForegroundPkg)
                currentForegroundPkg = pkg
                currentBrowserDomain = null
                cancelBrowserWebsiteUpgradeProbe()
                blockWindowController?.dismiss()
                pillController?.hideImmediately("mizan_main")
            }
            return
        }

        if (pkg == "com.android.systemui") {
            if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
                (cls.contains("Recents", ignoreCase = true) ||
                    cls.contains("Overview", ignoreCase = true))
            ) {
                cancelBrowserWebsiteUpgradeProbe()
                blockWindowController?.dismiss()
                pillController?.hideImmediately("recents")
            }
            return
        }

        // If our blocking overlay is already covering the screen, don't duplicate it —
        // EXCEPT when a browser app block overlay is showing and a website rule may now
        // match the newly rendered URL bar, in which case we upgrade immediately.
        if (blockWindowController?.isShowing == true) {
            if (isSupportedBrowser(pkg) &&
                isShowingBrowserAppOverlay(pkg) &&
                hasAnyWebsiteRules()
            ) {
                val now = System.currentTimeMillis()
                if (now - lastUrlScanMs >= 200L) {
                    lastUrlScanMs = now
                    checkBrowserWebsiteRules(pkg, isTick = false)
                }
            }
            return
        }

        // 1. Strict Block Settings/Uninstall bypass guard
        if (checkStrictBlockSettingsBypass(pkg, cls)) {
            return
        }

        var shouldTick = false
        var webShowingPill = false
        val pkgChanged = currentForegroundPkg != pkg

        if (isSupportedBrowser(pkg) && pkgChanged) {
            recordLeftForeground(currentForegroundPkg)
            currentForegroundPkg = pkg
            recordAppLaunch(pkg)
        }

        // 2. Website blocking inside browsers (ignore actively focused editable input fields)
        if (isSupportedBrowser(pkg)) {
            val isEditingInput = try {
                val src = event.source
                if (src != null) {
                    val focusedEditable = src.isFocused && src.isEditable
                    @Suppress("DEPRECATION")
                    src.recycle()
                    focusedEditable
                } else {
                    false
                }
            } catch (_: Exception) {
                false
            }
            if (!isEditingInput) {
                val now = System.currentTimeMillis()
                if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED ||
                    eventType == AccessibilityEvent.TYPE_WINDOWS_CHANGED ||
                    now - lastUrlScanMs >= 250L
                ) {
                    lastUrlScanMs = now
                    val webRes = checkBrowserWebsiteRules(pkg, isTick = false)
                    if (webRes.blocked) {
                        return
                    }
                    if (webRes.needsTick) {
                        shouldTick = true
                    }
                    webShowingPill = webRes.showingPill
                } else {
                    shouldTick = true
                }
            } else {
                shouldTick = true
            }
        } else if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            currentBrowserDomain = null
        }

        // 3. App-level foreground transitions & rule enforcement
        if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED || pkgChanged) {
            if (pkgChanged && !isSupportedBrowser(pkg)) {
                recordLeftForeground(currentForegroundPkg)
                currentForegroundPkg = pkg
                recordAppLaunch(pkg)
            }
            val appNeedsTick = evaluateAppRule(
                pkg,
                isTick = false,
                preserveWebsitePill = webShowingPill
            )
            if (appNeedsTick || shouldTick) {
                scheduleTick()
            } else {
                handler.removeCallbacks(tickRunnable)
                tickScheduled = false
            }
        } else if (shouldTick) {
            scheduleTick()
        }
    }

    private fun hasAnyWebsiteRules(): Boolean {
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        if (getActiveStrictBlockEndMs() > 0L &&
            getActiveStrictBlockTargets().any { it.startsWith("web:") }
        ) {
            return true
        }
        for ((key, value) in prefs.all) {
            if (key.startsWith("rule_v3_web:") && value is String) {
                return true
            }
        }
        return false
    }

    private fun scheduleTick() {
        if (tickScheduled) return
        tickScheduled = true
        handler.postDelayed(tickRunnable, 1000L)
    }

    private fun isInDismissCooldown(targetKey: String): Boolean {
        val now = System.currentTimeMillis()
        val isWebsiteUpgrade = targetKey.startsWith("web:") && isShowingBrowserAppOverlay()
        if (!isWebsiteUpgrade) {
            if (isAnyOverlayCurrentlyVisible()) return true
            if (targetKey == lastOverlayTarget && now - lastOverlayLaunchMs < 1_000L) return true
        }
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        if (!isWebsiteUpgrade) {
            val anyUntil = prefs.getLong("dismiss_cooldown_any_until", 0L)
            if (now < anyUntil) return true
        }
        val pkgUntil = prefs.getLong("dismiss_cooldown_until_$targetKey", 0L)
        return now < pkgUntil
    }

    // ──────────────────── Strict Block & Settings Bypass Guard ────────────────────

    private fun getActiveStrictBlockEndMs(): Long {
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val endMs = prefs.getLong(WellbeingMonitorService.KEY_STRICT_END_MS, 0L)
        return if (endMs > System.currentTimeMillis()) endMs else 0L
    }

    private fun getActiveStrictBlockTargets(): Set<String> {
        val endMs = getActiveStrictBlockEndMs()
        if (endMs <= 0L) return emptySet()
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(WellbeingMonitorService.KEY_STRICT_TARGETS, null) ?: return emptySet()
        val out = mutableSetOf<String>()
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val item = arr.optString(i).trim()
                if (item.isNotEmpty()) out.add(item)
            }
        } catch (_: Exception) {
        }
        return out
    }

    private fun checkStrictBlockSettingsBypass(pkg: String, cls: String): Boolean {
        val strictEndMs = getActiveStrictBlockEndMs()
        if (strictEndMs <= 0L) return false
        if (!BYPASS_SETTINGS_PACKAGES.contains(pkg)) return false

        val clsLower = cls.lowercase(Locale.US)
        var suspicious = clsLower.contains("accessibility") ||
            clsLower.contains("installedappdetails") ||
            clsLower.contains("uninstall") ||
            clsLower.contains("deviceadmin")

        if (!suspicious) {
            val root = try {
                rootInActiveWindow
            } catch (_: Exception) {
                null
            }
            if (root != null) {
                try {
                    suspicious = nodeTreeContainsKeyword(root, BYPASS_KEYWORDS, 0)
                } finally {
                    @Suppress("DEPRECATION")
                    root.recycle()
                }
            }
        }

        if (!suspicious) return false
        if (isInDismissCooldown("strict_settings_guard")) return true

        val isAr = isArabicLocale()
        performGlobalAction(GLOBAL_ACTION_HOME)
        launchBlockOverlay(
            mode = "block",
            targetKey = "strict_settings_guard",
            displayName = if (isAr) "الحظر الصارم" else "Strict Block",
            unlockText = if (isAr) "الإعدادات مقفلة أثناء الحظر الصارم" else "Settings are locked during Strict Block",
            unlockAtMs = strictEndMs,
            isStrictBlock = true
        )
        return true
    }

    private fun nodeTreeContainsKeyword(
        node: AccessibilityNodeInfo,
        keywords: List<String>,
        depth: Int
    ): Boolean {
        if (depth > 8) return false
        val text = node.text?.toString()?.lowercase(Locale.US) ?: ""
        val desc = node.contentDescription?.toString()?.lowercase(Locale.US) ?: ""
        if (text.isNotEmpty() || desc.isNotEmpty()) {
            for (kw in keywords) {
                if (text.contains(kw) || desc.contains(kw)) return true
            }
        }
        val count = node.childCount.coerceAtMost(24)
        for (i in 0 until count) {
            val child = node.getChild(i) ?: continue
            val matched = try {
                nodeTreeContainsKeyword(child, keywords, depth + 1)
            } finally {
                @Suppress("DEPRECATION")
                child.recycle()
            }
            if (matched) return true
        }
        return false
    }

    // ──────────────────── Website Blocking ────────────────────

    private data class WebCheckResult(
        val blocked: Boolean,
        val needsTick: Boolean,
        val showingPill: Boolean = false
    )

    private fun recordWebsiteDailyUsage(
        domain: String,
        isTick: Boolean,
        domainChanged: Boolean
    ) {
        if (domain.isBlank()) return
        try {
            val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
            val today = WellbeingMonitorService.todayKey()
            val storageKey = "web_daily_usage_$today"
            val raw = prefs.getString(storageKey, null)
            val root = try {
                if (raw != null) JSONObject(raw) else JSONObject()
            } catch (_: Exception) {
                JSONObject()
            }
            val entry = root.optJSONObject(domain) ?: JSONObject()
            var sec = entry.optLong("sec", 0L)
            var opens = entry.optInt("opens", 0)
            val now = System.currentTimeMillis()
            if (domainChanged) {
                val isRecentSame = domain == lastTrackedDomain && (now - lastTrackedDomainMs) < 10_000L
                if (!isRecentSame || opens <= 0) {
                    opens += 1
                }
            }
            if (isTick) {
                sec += 1L
                if (opens <= 0) opens = 1
            }
            lastTrackedDomain = domain
            lastTrackedDomainMs = now
            entry.put("sec", sec)
            entry.put("opens", opens)
            entry.put("lastVisitMs", now)
            root.put(domain, entry)

            val ed = prefs.edit().putString(storageKey, root.toString())
            if (lastWebsitePruneDay != today) {
                lastWebsitePruneDay = today
                for (k in prefs.all.keys) {
                    if (k.startsWith("web_daily_usage_") && k != storageKey) {
                        ed.remove(k)
                    }
                }
            }
            ed.apply()
        } catch (_: Exception) {
        }
    }

    private fun checkBrowserWebsiteRules(browserPkg: String, isTick: Boolean): WebCheckResult {
        val visitedDomain = extractBrowserDomain(browserPkg) ?: return WebCheckResult(false, true)
        val domainChanged = currentBrowserDomain != visitedDomain
        currentBrowserDomain = visitedDomain

        val strictEndMs = getActiveStrictBlockEndMs()
        if (strictEndMs > 0L) {
            for (target in getActiveStrictBlockTargets()) {
                if (!target.startsWith("web:")) continue
                val ruleDomain = target.removePrefix("web:")
                if (domainMatches(visitedDomain, ruleDomain)) {
                    if (isInDismissCooldown(target)) return WebCheckResult(true, false)
                    val isAr = isArabicLocale()
                    launchBlockOverlay(
                        mode = "block",
                        targetKey = target,
                        displayName = visitedDomain,
                        unlockText = if (isAr) "موقع مقفل بالحظر الصارم" else "Locked by Strict Block",
                        unlockAtMs = strictEndMs,
                        isStrictBlock = true
                    )
                    return WebCheckResult(true, false)
                }
            }
        }

        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        var needsTick = true
        var showingPill = false

        for ((key, value) in prefs.all) {
            if (!key.startsWith("rule_v3_web:") || value !is String) continue
            val ruleDomain = key.removePrefix("rule_v3_web:")
            if (!domainMatches(visitedDomain, ruleDomain)) continue

            val rule = try {
                JSONObject(value)
            } catch (_: Exception) {
                continue
            }
            if (!rule.optBoolean("enabled", true)) continue
            val pausedUntil = rule.optLong("pausedUntilMs", 0L)
            if (pausedUntil > now) continue

            val method = rule.optString("method", "")
            val motivational = readMotivationalText(rule)
            val targetKey = "web:$ruleDomain"
            val isAr = isArabicLocale()

            when (method) {
                "specificIntervals", "fullBlock", "timeIntervals" -> {
                    val activeDays = rule.optJSONArray("activeDays")
                    if (!isDayInArray(activeDays, isoWeekday())) continue
                    val fullDay = rule.optBoolean("fullDay", method == "fullBlock")
                    val intervals = rule.optJSONArray("intervals")
                    val unlockAt = if (fullDay || intervals == null || intervals.length() == 0) {
                        0L
                    } else {
                        findActiveIntervalEndMs(intervals, activeDays)
                    }
                    val shouldBlock = fullDay || intervals == null || intervals.length() == 0 || unlockAt > 0L
                    if (shouldBlock) {
                        if (isInDismissCooldown(targetKey)) return WebCheckResult(true, false)
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = targetKey,
                            displayName = visitedDomain,
                            unlockText = if (isAr) "هذا الموقع محظور الآن" else "This website is currently blocked",
                            unlockAtMs = unlockAt,
                            motivationalText = motivational
                        )
                        return WebCheckResult(true, false)
                    }
                    needsTick = true
                }

                "quickBlock" -> {
                    val until = readQuickBlockEndMs(rule)
                    if (until > now) {
                        if (isInDismissCooldown(targetKey)) return WebCheckResult(true, false)
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = targetKey,
                            displayName = visitedDomain,
                            unlockText = if (isAr) "حظر سريع نشط" else "Quick block active",
                            unlockAtMs = until,
                            motivationalText = motivational
                        )
                        return WebCheckResult(true, false)
                    }
                }

                "useLimit" -> {
                    if (!isRuleScheduleActiveNow(rule)) {
                        needsTick = true
                        continue
                    }
                    val groupId = rule.optString("groupId", "")
                    val sharedGroup = rule.optBoolean("sharedGroupCounter", false) && groupId.isNotEmpty()
                    val allowedMins = readAllowedMinutes(rule)
                    val period = rule.optString("period", "day")
                    val periodKey = if (period == "hour") {
                        WellbeingMonitorService.hourKey()
                    } else {
                        WellbeingMonitorService.todayKey()
                    }
                    val usageKey = if (sharedGroup) {
                        "web_used_${periodKey}_grp_$groupId"
                    } else {
                        "web_used_${periodKey}_$ruleDomain"
                    }
                    var usedSec = prefs.getLong(usageKey, 0L)
                    if (isTick) {
                        usedSec += 1L
                        prefs.edit().putLong(usageKey, usedSec).apply()
                    }
                    val limitSec = allowedMins * 60L
                    if (allowedMins <= 0 || usedSec >= limitSec) {
                        if (isInDismissCooldown(targetKey)) return WebCheckResult(true, false)
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = targetKey,
                            displayName = visitedDomain,
                            unlockText = if (period == "hour") {
                                if (isAr) "انتهى حد الساعة لهذا الموقع" else "Hourly limit reached"
                            } else {
                                if (isAr) "يُفتح غدًا" else "Unlocks tomorrow"
                            },
                            motivationalText = motivational
                        )
                        return WebCheckResult(true, false)
                    }
                    showActiveSessionPill(
                        targetKey = targetKey,
                        remSec = (limitSec - usedSec).toInt(),
                        totalSec = limitSec.toInt(),
                        isMindfulPause = false
                    )
                    showingPill = true
                    needsTick = true
                }

                "launchCount" -> {
                    if (!isRuleScheduleActiveNow(rule)) continue
                    val maxLaunches = rule.optInt("allowedLaunches", 0)
                    if (maxLaunches <= 0) continue
                    val groupId = rule.optString("groupId", "")
                    val sharedGroup = rule.optBoolean("sharedGroupCounter", false) && groupId.isNotEmpty()
                    val period = rule.optString("period", "day")
                    val periodKey = if (period == "hour") {
                        WellbeingMonitorService.hourKey()
                    } else {
                        WellbeingMonitorService.todayKey()
                    }
                    val stateKey = if (sharedGroup) "state_v3_group_$groupId" else "state_v3_$targetKey"
                    val state = loadState(prefs, stateKey)
                    var count = if (state.optString("launchPeriodKey", "") == periodKey) {
                        state.optInt("launchesInPeriod", 0)
                    } else {
                        0
                    }
                    if (domainChanged) {
                        count += 1
                        state.put("launchPeriodKey", periodKey)
                        state.put("launchesInPeriod", count)
                        prefs.edit().putString(stateKey, state.toString()).apply()
                    }
                    if (count > maxLaunches) {
                        if (isInDismissCooldown(targetKey)) return WebCheckResult(true, false)
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = targetKey,
                            displayName = visitedDomain,
                            unlockText = if (isAr) "تجاوزت عدد مرات فتح الموقع" else "Website visit limit reached",
                            motivationalText = motivational
                        )
                        return WebCheckResult(true, false)
                    }
                }

                "mindfulPause" -> {
                    if (!isRuleScheduleActiveNow(rule)) continue
                    val state = loadState(prefs, "state_v3_$targetKey")
                    val today = WellbeingMonitorService.todayKey()
                    val sameDay = state.optString("sessionDateKey", "") == today
                    val remSec = if (sameDay) state.optInt("activeSessionRemainingSec", 0) else 0
                    val totalSec = if (sameDay) {
                        state.optInt("activeSessionTotalSec", readSessionMinutes(rule) * 60)
                    } else {
                        readSessionMinutes(rule) * 60
                    }
                    if (remSec > 0) {
                        if (isTick) {
                            val nextRem = (remSec - 1).coerceAtLeast(0)
                            state.put("activeSessionRemainingSec", nextRem)
                            prefs.edit().putString("state_v3_$targetKey", state.toString()).apply()
                            if (nextRem > 0) {
                                showActiveSessionPill(
                                    targetKey = targetKey,
                                    remSec = nextRem,
                                    totalSec = totalSec,
                                    isMindfulPause = true
                                )
                                showingPill = true
                                needsTick = true
                                continue
                            }
                            pillController?.hideImmediately("session_ended:$targetKey")
                        } else {
                            showActiveSessionPill(
                                targetKey = targetKey,
                                remSec = remSec,
                                totalSec = totalSec,
                                isMindfulPause = true
                            )
                            showingPill = true
                            needsTick = true
                            continue
                        }
                    }
                    val passUntil = prefs.getLong("pass_until_$targetKey", 0L)
                    if (now < passUntil) {
                        needsTick = true
                        continue
                    }
                    if (isInDismissCooldown(targetKey)) return WebCheckResult(true, false)
                    val sessionsPerDay = rule.optInt("sessionsPerDay", 10).coerceAtLeast(1)
                    val sessionsUsed = if (sameDay) state.optDouble("sessionsUsedToday", 0.0) else 0.0
                    if (sessionsUsed >= sessionsPerDay) {
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = targetKey,
                            displayName = visitedDomain,
                            unlockText = if (isAr) "انتهت جلسات اليوم" else "Today's sessions finished",
                            motivationalText = motivational
                        )
                    } else {
                        launchBlockOverlay(
                            mode = "pause",
                            targetKey = targetKey,
                            displayName = visitedDomain,
                            pauseSeconds = rule.optInt("pauseSeconds", 5).coerceAtLeast(1),
                            sessionMinutes = readSessionMinutes(rule),
                            sessionsPerDay = sessionsPerDay,
                            sessionsUsed = sessionsUsed,
                            motivationalText = motivational
                        )
                    }
                    return WebCheckResult(true, false)
                }
            }
        }
        recordWebsiteDailyUsage(
            domain = visitedDomain,
            isTick = isTick,
            domainChanged = domainChanged
        )
        return WebCheckResult(false, needsTick, showingPill)
    }

    private fun extractBrowserDomain(browserPkg: String): String? {
        val roots = mutableListOf<AccessibilityNodeInfo>()
        try {
            rootInActiveWindow?.let { r ->
                if (r.packageName?.toString() == browserPkg) {
                    roots.add(r)
                } else {
                    @Suppress("DEPRECATION")
                    r.recycle()
                }
            }
        } catch (_: Exception) {
        }
        try {
            val allWindows = windows
            if (allWindows != null) {
                for (w in allWindows) {
                    if (w.type == AccessibilityWindowInfo.TYPE_APPLICATION) {
                        val r = w.root ?: continue
                        if (r.packageName?.toString() == browserPkg) {
                            roots.add(r)
                        } else {
                            @Suppress("DEPRECATION")
                            r.recycle()
                        }
                    }
                }
            }
        } catch (_: Exception) {
        }
        if (roots.isEmpty()) return null

        try {
            val viewIds = BROWSER_URL_VIEW_IDS[browserPkg] ?: emptyList()
            for (root in roots) {
                // 1. Exact known browser URL bar IDs (skip focused inputs while typing)
                for (viewId in viewIds) {
                    val nodes = root.findAccessibilityNodeInfosByViewId(viewId)
                    if (!nodes.isNullOrEmpty()) {
                        for (node in nodes) {
                            val isFocused = try {
                                node.isFocused
                            } catch (_: Exception) {
                                false
                            }
                            val domain = if (isFocused) {
                                null
                            } else {
                                val rawText = node.text?.toString()
                                if (!rawText.isNullOrBlank()) {
                                    normalizeDomain(rawText)
                                } else {
                                    normalizeDomain(node.contentDescription?.toString())
                                }
                            }
                            @Suppress("DEPRECATION")
                            node.recycle()
                            if (domain != null) return domain
                        }
                    }
                }
            }
            // 2. Fallback: viewIdResourceName hints only (never focused inputs or arbitrary EditTexts)
            for (root in roots) {
                val found = findUrlBarNodeFallback(root, 0)
                if (found != null) return found
            }
            return null
        } catch (_: Exception) {
            return null
        } finally {
            for (r in roots) {
                try {
                    @Suppress("DEPRECATION")
                    r.recycle()
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun findUrlBarNodeFallback(node: AccessibilityNodeInfo, depth: Int): String? {
        if (depth > 8) return null
        val viewId = node.viewIdResourceName?.lowercase(Locale.US) ?: ""
        val looksLikeUrlBar = URL_VIEW_ID_HINTS.any { viewId.contains(it) }

        if (looksLikeUrlBar && !node.isFocused) {
            val rawText = node.text?.toString()
            val domain = if (!rawText.isNullOrBlank()) {
                normalizeDomain(rawText)
            } else {
                normalizeDomain(node.contentDescription?.toString())
            }
            if (domain != null) return domain
        }

        val count = node.childCount.coerceAtMost(20)
        for (i in 0 until count) {
            val child = node.getChild(i) ?: continue
            val res = try {
                findUrlBarNodeFallback(child, depth + 1)
            } finally {
                @Suppress("DEPRECATION")
                child.recycle()
            }
            if (res != null) return res
        }
        return null
    }

    // ──────────────────── App Rules & Strict Block Evaluation ────────────────────

    private fun evaluateAppRule(
        pkg: String,
        isTick: Boolean,
        preserveWebsitePill: Boolean = false
    ): Boolean {
        val now = System.currentTimeMillis()
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val appName = resolveAppName(prefs, pkg)
        val isAr = isArabicLocale()

        // 1. Strict Block takes highest precedence
        val strictEndMs = getActiveStrictBlockEndMs()
        if (strictEndMs > 0L && getActiveStrictBlockTargets().contains(pkg)) {
            pillController?.hideImmediately("strict_block:$pkg")
            if (!isInDismissCooldown(pkg)) {
                launchBlockOverlay(
                    mode = "block",
                    targetKey = pkg,
                    displayName = appName,
                    unlockText = if (isAr) "مقفل بالحظر الصارم" else "Locked by Strict Block",
                    unlockAtMs = strictEndMs,
                    isStrictBlock = true
                )
            }
            return false
        }

        // 2. V3 Rule evaluation
        val rawRule = prefs.getString("rule_v3_$pkg", null)
        if (rawRule == null) {
            // Legacy fallback: Focus Lock, simple daily limit, or Mindful Pause
            if (prefs.getBoolean("lock_$pkg", false)) {
                if (!isInDismissCooldown(pkg)) {
                    launchBlockOverlay(
                        mode = "block",
                        targetKey = pkg,
                        displayName = appName,
                        unlockText = if (isAr) "هذا التطبيق مقفل حالياً" else "This app is currently locked",
                        isFocusLock = true
                    )
                }
                return false
            }
            val legacyLimitMin = prefs.getInt("limit_$pkg", 0)
            if (legacyLimitMin > 0) {
                val periodKey = WellbeingMonitorService.todayKey()
                val localKey = "local_used_${periodKey}_$pkg"
                var localSec = prefs.getLong(localKey, 0L)
                if (isTick) {
                    localSec += 1L
                    prefs.edit().putLong(localKey, localSec).apply()
                }
                val usedSec = maxOf(getUsageSecondsToday(setOf(pkg)), localSec)
                if (usedSec >= legacyLimitMin * 60L) {
                    if (!isInDismissCooldown(pkg)) {
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = pkg,
                            displayName = appName,
                            unlockText = if (isAr) "انتهى الحد اليومي لهذا التطبيق" else "Daily limit reached"
                        )
                    }
                    return false
                }
                return true
            }
            if (prefs.getBoolean("pause_$pkg", false)) {
                val passUntil = prefs.getLong("pass_until_$pkg", 0L)
                if (now < passUntil) return true
                if (!isInDismissCooldown(pkg)) {
                    launchBlockOverlay(
                        mode = "pause",
                        targetKey = pkg,
                        displayName = appName,
                        pauseSeconds = 5,
                        sessionMinutes = 5,
                        sessionsPerDay = 10,
                        sessionsUsed = 0.0
                    )
                }
                return false
            }
            if (!preserveWebsitePill) {
                pillController?.hideImmediately("no_rule:$pkg")
            }
            return false
        }

        val rule = try {
            JSONObject(rawRule)
        } catch (_: Exception) {
            return false
        }

        if (!rule.optBoolean("enabled", true)) {
            if (!preserveWebsitePill) {
                pillController?.hideImmediately("rule_disabled:$pkg")
            }
            return false
        }
        val pausedUntilMs = rule.optLong("pausedUntilMs", 0L)
        if (pausedUntilMs > now) {
            if (!preserveWebsitePill) {
                pillController?.hideImmediately("rule_paused:$pkg")
            }
            return false
        }

        val method = rule.optString("method", "")
        val motivational = readMotivationalText(rule)

        when (method) {
            "specificIntervals", "fullBlock", "timeIntervals" -> {
                val activeDays = rule.optJSONArray("activeDays")
                if (!isDayInArray(activeDays, isoWeekday())) {
                    return false
                }
                val fullDay = rule.optBoolean("fullDay", method == "fullBlock")
                val intervals = rule.optJSONArray("intervals")
                if (fullDay || intervals == null || intervals.length() == 0) {
                    if (!isInDismissCooldown(pkg)) {
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = pkg,
                            displayName = appName,
                            unlockText = if (isAr) "هذا التطبيق محظور طوال اليوم" else "This app is blocked all day",
                            motivationalText = motivational
                        )
                    }
                    return false
                }
                val endMs = findActiveIntervalEndMs(intervals, activeDays)
                if (endMs > 0L) {
                    if (!isInDismissCooldown(pkg)) {
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = pkg,
                            displayName = appName,
                            unlockText = if (isAr) "محظور خلال الفترة المجدولة" else "Blocked during scheduled interval",
                            unlockAtMs = endMs,
                            motivationalText = motivational
                        )
                    }
                    return false
                }
                return true
            }

            "quickBlock" -> {
                val until = readQuickBlockEndMs(rule)
                if (until > now) {
                    if (!isInDismissCooldown(pkg)) {
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = pkg,
                            displayName = appName,
                            unlockText = if (isAr) "حظر سريع نشط" else "Quick block active",
                            unlockAtMs = until,
                            motivationalText = motivational
                        )
                    }
                    return false
                }
                return false
            }

            "useLimit" -> {
                if (!isRuleScheduleActiveNow(rule)) {
                    if (!preserveWebsitePill) {
                        pillController?.hideImmediately("schedule_inactive:$pkg")
                    }
                    return true
                }
                val groupId = rule.optString("groupId", "")
                val sharedGroup = rule.optBoolean("sharedGroupCounter", false) && groupId.isNotEmpty()
                val targetPackages = if (sharedGroup) resolveGroupPackages(prefs, pkg, groupId) else setOf(pkg)
                val allowedMin = readAllowedMinutes(rule)
                val period = rule.optString("period", "day")

                if (allowedMin > 0) {
                    val periodKey = if (period == "hour") {
                        WellbeingMonitorService.hourKey()
                    } else {
                        WellbeingMonitorService.todayKey()
                    }
                    val localCounterKey = if (sharedGroup) {
                        "local_used_${periodKey}_grp_$groupId"
                    } else {
                        "local_used_${periodKey}_$pkg"
                    }
                    var localSec = prefs.getLong(localCounterKey, 0L)
                    if (isTick) {
                        localSec += 1L
                        prefs.edit().putLong(localCounterKey, localSec).apply()
                    }
                    val usageStatsSec = if (period == "hour") {
                        getUsageSecondsThisHour(targetPackages)
                    } else {
                        getUsageSecondsToday(targetPackages)
                    }
                    val usedSec = maxOf(usageStatsSec, localSec)
                    val limitSec = allowedMin * 60L
                    if (usedSec >= limitSec) {
                        if (!isInDismissCooldown(pkg)) {
                            launchBlockOverlay(
                                mode = "block",
                                targetKey = pkg,
                                displayName = appName,
                                unlockText = if (period == "hour") {
                                    if (isAr) "انتهى حد الساعة" else "Hourly limit reached"
                                } else {
                                    if (isAr) "يُفتح غدًا" else "Unlocks tomorrow"
                                },
                                motivationalText = motivational
                            )
                        }
                        return false
                    }
                    if (!preserveWebsitePill) {
                        showActiveSessionPill(
                            targetKey = pkg,
                            remSec = (limitSec - usedSec).toInt(),
                            totalSec = limitSec.toInt(),
                            isMindfulPause = false
                        )
                    }
                }
                return true
            }

            "launchCount" -> {
                if (!isRuleScheduleActiveNow(rule)) {
                    return true
                }
                val maxLaunches = rule.optInt("allowedLaunches", 0)
                if (maxLaunches <= 0) return false
                val groupId = rule.optString("groupId", "")
                val sharedGroup = rule.optBoolean("sharedGroupCounter", false) && groupId.isNotEmpty()
                val period = rule.optString("period", "day")
                val periodKey = if (period == "hour") {
                    WellbeingMonitorService.hourKey()
                } else {
                    WellbeingMonitorService.todayKey()
                }
                val stateKey = if (sharedGroup) "state_v3_group_$groupId" else "state_v3_$pkg"
                val state = loadState(prefs, stateKey)
                val launches = if (state.optString("launchPeriodKey", "") == periodKey) {
                    state.optInt("launchesInPeriod", 0)
                } else {
                    0
                }
                if (launches > maxLaunches) {
                    if (!isInDismissCooldown(pkg)) {
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = pkg,
                            displayName = appName,
                            unlockText = if (period == "hour") {
                                if (isAr) "تجاوزت عدد مرات الفتح هذه الساعة" else "Hourly launch limit reached"
                            } else {
                                if (isAr) "تجاوزت عدد مرات الفتح اليوم" else "Daily launch limit reached"
                            },
                            motivationalText = motivational
                        )
                    }
                    return false
                }
                return false
            }

            "waitTimer" -> {
                if (!isRuleScheduleActiveNow(rule)) return true
                val useMin = rule.optInt("useMinutes", 30).coerceAtLeast(1)
                val waitMin = rule.optInt("waitMinutes", 30).coerceAtLeast(1)
                val stateKey = "state_v3_$pkg"
                val state = loadState(prefs, stateKey)
                val waitUntil = state.optLong("waitUntilMs", 0L)
                if (waitUntil > now) {
                    if (!isInDismissCooldown(pkg)) {
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = pkg,
                            displayName = appName,
                            unlockText = if (isAr) "فترة استراحة نشطة" else "Wait timer active",
                            unlockAtMs = waitUntil,
                            motivationalText = motivational
                        )
                    }
                    return false
                }
                var usedSec = if (waitUntil > 0L) 0 else state.optInt("waitUseSeconds", 0)
                if (isTick) {
                    usedSec += 1
                    if (usedSec >= useMin * 60) {
                        val nextWaitUntil = now + waitMin * 60_000L
                        state.put("waitUseSeconds", 0)
                        state.put("waitUntilMs", nextWaitUntil)
                        prefs.edit().putString(stateKey, state.toString()).apply()
                        if (!isInDismissCooldown(pkg)) {
                            launchBlockOverlay(
                                mode = "block",
                                targetKey = pkg,
                                displayName = appName,
                                unlockText = if (isAr) "فترة استراحة نشطة" else "Wait timer active",
                                unlockAtMs = nextWaitUntil,
                                motivationalText = motivational
                            )
                        }
                        return false
                    } else {
                        state.put("waitUseSeconds", usedSec)
                        state.put("waitUntilMs", 0L)
                        prefs.edit().putString(stateKey, state.toString()).apply()
                    }
                }
                val totalUseSec = useMin * 60
                if (usedSec < totalUseSec && !preserveWebsitePill) {
                    showActiveSessionPill(
                        targetKey = pkg,
                        remSec = totalUseSec - usedSec,
                        totalSec = totalUseSec,
                        isMindfulPause = false
                    )
                }
                return true
            }

            "mindfulPause" -> {
                if (!isRuleScheduleActiveNow(rule)) {
                    if (!preserveWebsitePill) {
                        pillController?.hideImmediately("schedule_inactive:$pkg")
                    }
                    return true
                }
                val state = loadState(prefs, "state_v3_$pkg")
                val today = WellbeingMonitorService.todayKey()
                val sameDay = state.optString("sessionDateKey", "") == today
                val remSec = if (sameDay) state.optInt("activeSessionRemainingSec", 0) else 0
                val totalSec = if (sameDay) {
                    state.optInt("activeSessionTotalSec", readSessionMinutes(rule) * 60)
                } else {
                    readSessionMinutes(rule) * 60
                }
                if (remSec > 0) {
                    if (isTick) {
                        val nextRem = (remSec - 1).coerceAtLeast(0)
                        state.put("activeSessionRemainingSec", nextRem)
                        prefs.edit().putString("state_v3_$pkg", state.toString()).apply()
                        if (nextRem > 0) {
                            if (!preserveWebsitePill) {
                                showActiveSessionPill(
                                    targetKey = pkg,
                                    remSec = nextRem,
                                    totalSec = totalSec,
                                    isMindfulPause = true
                                )
                            }
                            return true
                        }
                        if (!preserveWebsitePill) {
                            pillController?.hideImmediately("session_ended:$pkg")
                        }
                    } else {
                        if (!preserveWebsitePill) {
                            showActiveSessionPill(
                                targetKey = pkg,
                                remSec = remSec,
                                totalSec = totalSec,
                                isMindfulPause = true
                            )
                        }
                        return true
                    }
                }
                val passUntil = prefs.getLong("pass_until_$pkg", 0L)
                if (now < passUntil) return true

                if (!isInDismissCooldown(pkg)) {
                    val sessionsPerDay = rule.optInt("sessionsPerDay", 10).coerceAtLeast(1)
                    val sessionsUsed = if (sameDay) state.optDouble("sessionsUsedToday", 0.0) else 0.0
                    if (sessionsUsed >= sessionsPerDay) {
                        launchBlockOverlay(
                            mode = "block",
                            targetKey = pkg,
                            displayName = appName,
                            unlockText = if (isAr) "انتهت جلسات اليوم" else "Today's sessions finished",
                            motivationalText = motivational
                        )
                    } else {
                        launchBlockOverlay(
                            mode = "pause",
                            targetKey = pkg,
                            displayName = appName,
                            pauseSeconds = rule.optInt("pauseSeconds", 5).coerceAtLeast(1),
                            sessionMinutes = readSessionMinutes(rule),
                            sessionsPerDay = sessionsPerDay,
                            sessionsUsed = sessionsUsed,
                            motivationalText = motivational
                        )
                    }
                }
                return false
            }

            else -> return false
        }
    }

    private fun readQuickBlockEndMs(rule: JSONObject): Long {
        val v1 = rule.optLong("quickBlockEndMs", 0L)
        if (v1 > 0L) return v1
        return rule.optLong("quickBlockUntilMs", 0L)
    }

    private fun readAllowedMinutes(rule: JSONObject): Int {
        val v1 = rule.optInt("allowedMinutes", 0)
        if (v1 > 0) return v1
        return rule.optInt("dailyLimitMinutes", 0)
    }

    private fun readSessionMinutes(rule: JSONObject): Int {
        val v1 = rule.optInt("sessionMinutes", 0)
        if (v1 > 0) return v1
        return rule.optInt("sessionDurationMinutes", 5).coerceAtLeast(1)
    }

    private fun readMotivationalText(rule: JSONObject): String {
        val v1 = rule.optString("motivationalText", "").trim()
        if (v1.isNotEmpty()) return v1
        return rule.optString("motivationalMessage", "").trim()
    }

    private fun isRuleScheduleActiveNow(rule: JSONObject): Boolean {
        val activeDays = rule.optJSONArray("activeDays")
        if (!isDayInArray(activeDays, isoWeekday())) return false
        val fullDay = rule.optBoolean("fullDay", true)
        if (fullDay) return true
        val intervals = rule.optJSONArray("intervals")
        if (intervals == null || intervals.length() == 0) return true
        return findActiveIntervalEndMs(intervals, activeDays) > 0L
    }

    private fun formatSessionRemaining(remSec: Int): String {
        val safe = remSec.coerceAtLeast(0)
        val hours = safe / 3600
        val mins = (safe % 3600) / 60
        val secs = safe % 60
        return if (hours > 0) {
            String.format(Locale.US, "%dh %02dm", hours, mins)
        } else {
            String.format(Locale.US, "%d:%02d", mins, secs)
        }
    }

    private fun showActiveSessionPill(
        targetKey: String,
        remSec: Int,
        totalSec: Int,
        isMindfulPause: Boolean
    ) {
        if (isAnyOverlayCurrentlyVisible()) return
        val canRefundHalf = isMindfulPause && totalSec > 0 && (remSec * 2 > totalSec)
        val isAr = isArabicLocale()
        val actionText = if (canRefundHalf) {
            if (isAr) "إعادة القفل (+0.5)" else "Relock (+0.5)"
        } else {
            if (isAr) "إعادة القفل" else "Relock"
        }
        pillController?.showOrUpdate(
            pkg = targetKey,
            method = if (isMindfulPause) "mindfulPause" else "relock_exit",
            timeText = formatSessionRemaining(remSec),
            actionText = actionText,
            reason = "active_session"
        )
    }

    private fun incrementDailyAttemptCount(targetKey: String): Int {
        if (targetKey.isEmpty()) return 0
        return try {
            val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
            val key = "block_attempts_${WellbeingMonitorService.todayKey()}_$targetKey"
            val next = prefs.getInt(key, 0) + 1
            prefs.edit().putInt(key, next).apply()
            next
        } catch (_: Exception) {
            0
        }
    }

    private fun launchBlockOverlay(
        mode: String,
        targetKey: String,
        displayName: String,
        unlockText: String = "",
        unlockAtMs: Long = 0L,
        pauseSeconds: Int = 5,
        sessionMinutes: Int = 5,
        sessionsPerDay: Int = 10,
        sessionsUsed: Double = 0.0,
        motivationalText: String = "",
        isFocusLock: Boolean = false,
        isStrictBlock: Boolean = false
    ) {
        val isWebsiteUpgrade = targetKey.startsWith("web:") && isShowingBrowserAppOverlay()
        if (isAnyOverlayCurrentlyVisible() && !isWebsiteUpgrade) return
        lastOverlayLaunchMs = System.currentTimeMillis()
        lastOverlayTarget = targetKey
        pillController?.hideImmediately("launch_overlay:$mode:$targetKey")

        val attemptCount = if (mode == "block" && !isWebsiteUpgrade) {
            incrementDailyAttemptCount(targetKey)
        } else {
            try {
                val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
                prefs.getInt("block_attempts_${WellbeingMonitorService.todayKey()}_$targetKey", 0)
            } catch (_: Exception) {
                0
            }
        }

        // Primary path: direct WindowManager overlay (TYPE_APPLICATION_OVERLAY / TYPE_ACCESSIBILITY_OVERLAY).
        val controller = blockWindowController
        if (controller != null) {
            val shown = controller.show(
                mode = mode,
                targetKey = targetKey,
                displayName = displayName,
                isArabic = isArabicLocale(),
                unlockText = unlockText,
                unlockAtMs = unlockAtMs,
                pauseSeconds = pauseSeconds,
                sessionMinutes = sessionMinutes,
                sessionsPerDay = sessionsPerDay,
                sessionsUsed = sessionsUsed,
                motivationalText = motivationalText,
                isFocusLock = isFocusLock,
                attemptCount = attemptCount,
                isStrictBlock = isStrictBlock
            )
            if (shown) {
                if (isWebsiteUpgrade) {
                    cancelBrowserWebsiteUpgradeProbe()
                    overlayVisible = false
                } else if (!targetKey.startsWith("web:") &&
                    isSupportedBrowser(targetKey) &&
                    hasAnyWebsiteRules()
                ) {
                    startBrowserWebsiteUpgradeProbe(targetKey)
                } else {
                    cancelBrowserWebsiteUpgradeProbe()
                }
                return
            } else {
                Log.w("MizanBlockOverlay", "WindowManager overlay failed for targetKey=$targetKey; trying fallback Activity")
            }
        }

        // Secondary fallback: WellbeingOverlayActivity (only if overlay permission is granted).
        val canOverlay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
        if (!canOverlay) {
            performGlobalAction(GLOBAL_ACTION_HOME)
            return
        }

        overlayVisible = true
        overlayActivityLaunchMs = System.currentTimeMillis()
        val intent = Intent(this, WellbeingOverlayActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
            putExtra(WellbeingOverlayActivity.EXTRA_MODE, mode)
            putExtra(WellbeingOverlayActivity.EXTRA_PACKAGE, targetKey)
            putExtra(WellbeingOverlayActivity.EXTRA_APP_NAME, displayName)
            putExtra(WellbeingOverlayActivity.EXTRA_CAN_EXTEND, false)
            putExtra(WellbeingOverlayActivity.EXTRA_IS_FOCUS_LOCK, isFocusLock)
            putExtra(WellbeingOverlayActivity.EXTRA_PAUSE_SECONDS, pauseSeconds)
            putExtra(WellbeingOverlayActivity.EXTRA_SESSION_MINUTES, sessionMinutes)
            putExtra(WellbeingOverlayActivity.EXTRA_SESSIONS_PER_DAY, sessionsPerDay)
            putExtra(WellbeingOverlayActivity.EXTRA_SESSIONS_USED, sessionsUsed)
            putExtra(WellbeingOverlayActivity.EXTRA_UNLOCK_TEXT, unlockText)
            putExtra(WellbeingOverlayActivity.EXTRA_UNLOCK_AT_MS, unlockAtMs)
            putExtra(WellbeingOverlayActivity.EXTRA_MOTIVATIONAL_TEXT, motivationalText)
        }
        try {
            startActivity(intent)
        } catch (_: Throwable) {
            overlayVisible = false
            performGlobalAction(GLOBAL_ACTION_HOME)
        }
    }

    private fun recordAppLaunch(pkg: String) {
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString("rule_v3_$pkg", null) ?: return
        val rule = try {
            JSONObject(raw)
        } catch (_: Exception) {
            return
        }
        val groupId = rule.optString("groupId", "")
        val sharedGroup = rule.optBoolean("sharedGroupCounter", false) && groupId.isNotEmpty()
        val stateKey = if (sharedGroup) "state_v3_group_$groupId" else "state_v3_$pkg"
        val state = loadState(prefs, stateKey)
        val now = System.currentTimeMillis()
        val lastLeft = state.optLong("lastLeftMs", 0L)
        if (lastLeft > 0L && now - lastLeft < 10_000L) return

        val period = rule.optString("period", "day")
        val periodKey = if (period == "hour") {
            WellbeingMonitorService.hourKey()
        } else {
            WellbeingMonitorService.todayKey()
        }
        val prev = if (state.optString("launchPeriodKey", "") == periodKey) {
            state.optInt("launchesInPeriod", 0)
        } else {
            0
        }
        state.put("launchPeriodKey", periodKey)
        state.put("launchesInPeriod", prev + 1)
        prefs.edit().putString(stateKey, state.toString()).apply()
    }

    private fun recordLeftForeground(pkg: String?) {
        if (pkg.isNullOrEmpty()) return
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val state = loadState(prefs, "state_v3_$pkg")
        state.put("lastLeftMs", now)
        val ed = prefs.edit().putString("state_v3_$pkg", state.toString())

        val raw = prefs.getString("rule_v3_$pkg", null)
        if (raw != null) {
            try {
                val groupId = JSONObject(raw).optString("groupId", "")
                if (groupId.isNotEmpty()) {
                    val gState = loadState(prefs, "state_v3_group_$groupId")
                    gState.put("lastLeftMs", now)
                    ed.putString("state_v3_group_$groupId", gState.toString())
                }
            } catch (_: Exception) {
            }
        }
        ed.apply()
    }

    private fun loadState(prefs: android.content.SharedPreferences, key: String): JSONObject {
        val raw = prefs.getString(key, null)
        return try {
            if (raw != null) JSONObject(raw) else JSONObject()
        } catch (_: Exception) {
            JSONObject()
        }
    }

    private fun resolveGroupPackages(
        prefs: android.content.SharedPreferences,
        pkg: String,
        groupId: String
    ): Set<String> {
        if (groupId.isEmpty()) return setOf(pkg)
        val out = mutableSetOf(pkg)
        for ((k, v) in prefs.all) {
            if (!k.startsWith("rule_v3_") || k.startsWith("rule_v3_web:") || v !is String) continue
            try {
                if (JSONObject(v).optString("groupId", "") == groupId) {
                    out.add(k.removePrefix("rule_v3_"))
                }
            } catch (_: Exception) {
            }
        }
        return out
    }

    private fun getUsageSecondsToday(packages: Set<String>): Long {
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        return queryUsageSecondsSince(packages, cal.timeInMillis)
    }

    private fun getUsageSecondsThisHour(packages: Set<String>): Long {
        val cal = Calendar.getInstance().apply {
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        return queryUsageSecondsSince(packages, cal.timeInMillis)
    }

    private fun queryUsageSecondsSince(packages: Set<String>, start: Long): Long {
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager ?: return 0L
        val end = System.currentTimeMillis()
        val events = try {
            usm.queryEvents(start, end)
        } catch (_: Exception) {
            return 0L
        } ?: return 0L

        val ev = UsageEvents.Event()
        var totalMs = 0L
        val activeStart = mutableMapOf<String, Long>()
        while (events.hasNextEvent()) {
            events.getNextEvent(ev)
            val t = ev.eventType
            if (t == UsageEvents.Event.SCREEN_NON_INTERACTIVE ||
                t == UsageEvents.Event.KEYGUARD_SHOWN
            ) {
                for ((_, s) in activeStart) {
                    if (ev.timeStamp > s) totalMs += (ev.timeStamp - s)
                }
                activeStart.clear()
                continue
            }
            val p = ev.packageName ?: continue
            if (!packages.contains(p)) continue
            if (t == UsageEvents.Event.MOVE_TO_FOREGROUND ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && t == UsageEvents.Event.ACTIVITY_RESUMED)
            ) {
                activeStart[p] = ev.timeStamp
            } else if (t == UsageEvents.Event.MOVE_TO_BACKGROUND ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && t == UsageEvents.Event.ACTIVITY_PAUSED)
            ) {
                val s = activeStart.remove(p)
                if (s != null && ev.timeStamp > s) {
                    totalMs += (ev.timeStamp - s)
                }
            }
        }
        for ((_, s) in activeStart) {
            if (end > s) totalMs += (end - s)
        }
        return totalMs / 1000L
    }

    private fun resolveAppName(prefs: android.content.SharedPreferences, pkg: String): String {
        val saved = prefs.getString("name_$pkg", null)
        if (!saved.isNullOrBlank()) return saved
        return try {
            val ai = packageManager.getApplicationInfo(pkg, 0)
            packageManager.getApplicationLabel(ai).toString()
        } catch (_: Exception) {
            pkg
        }
    }

    private fun isoWeekday(): Int {
        val cal = Calendar.getInstance()
        return when (cal.get(Calendar.DAY_OF_WEEK)) {
            Calendar.MONDAY -> 1
            Calendar.TUESDAY -> 2
            Calendar.WEDNESDAY -> 3
            Calendar.THURSDAY -> 4
            Calendar.FRIDAY -> 5
            Calendar.SATURDAY -> 6
            else -> 7
        }
    }

    private fun isDayInArray(arr: JSONArray?, weekday: Int): Boolean {
        if (arr == null || arr.length() == 0) return true
        for (i in 0 until arr.length()) {
            if (arr.optInt(i, -1) == weekday) return true
        }
        return false
    }

    private fun findActiveIntervalEndMs(intervalsArr: JSONArray?, activeDaysArr: JSONArray?): Long {
        if (intervalsArr == null || intervalsArr.length() == 0) return 0L
        val cal = Calendar.getInstance()
        val todayDay = isoWeekday()
        val prevDay = if (todayDay == 1) 7 else todayDay - 1
        val currentMins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        for (i in 0 until intervalsArr.length()) {
            val obj = intervalsArr.optJSONObject(i) ?: continue
            val startMin = obj.optInt("startMinute", -1)
            val endMin = obj.optInt("endMinute", -1)
            if (startMin < 0 || startMin >= 1440 || endMin < 0 || endMin >= 1440 || startMin == endMin) continue
            val crossesMidnight = endMin < startMin
            val matched = if (!crossesMidnight) {
                isDayInArray(activeDaysArr, todayDay) && currentMins in startMin until endMin
            } else {
                (currentMins >= startMin && isDayInArray(activeDaysArr, todayDay)) ||
                    (currentMins < endMin && isDayInArray(activeDaysArr, prevDay))
            }
            if (matched) {
                val endCal = Calendar.getInstance().apply {
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                    if (crossesMidnight && currentMins >= startMin) add(Calendar.DAY_OF_YEAR, 1)
                    set(Calendar.HOUR_OF_DAY, endMin / 60)
                    set(Calendar.MINUTE, endMin % 60)
                }
                return endCal.timeInMillis
            }
        }
        return 0L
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

    private fun isTransientWindow(pkg: String, cls: String): Boolean {
        val lowerPkg = pkg.lowercase(Locale.US)
        val lowerCls = cls.lowercase(Locale.US)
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
        return lowerCls.contains("inputmethod") ||
            lowerCls.contains("softinputwindow") ||
            lowerCls.contains("popupwindow") ||
            lowerCls.contains("toast") ||
            lowerCls.contains("alertdialog")
    }
}
