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
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import androidx.annotation.Keep
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale

/**
 * Accessibility-only blocking engine (ZERO foreground service, ZERO persistent notifications):
 * - Enforces all v3 App Limit rules (fullBlock, quickBlock, timeIntervals, useLimit, mindfulPause, groups, pause).
 * - Enforces Website Blocking by reading the URL bar in Chrome, Brave, and configurable browsers.
 * - Enforces Strict Block (apps, websites, and Settings/Uninstall bypass prevention), surviving reboots.
 * - Prevents duplicate/double block overlays via post-dismiss cooldown & visibility guards.
 */
@Keep
class MizanAccessibilityService : AccessibilityService() {

    companion object {
        @Volatile
        private var instance: MizanAccessibilityService? = null

        private val BROWSER_URL_VIEW_IDS: Map<String, List<String>> = mapOf(
            "com.android.chrome" to listOf("com.android.chrome:id/url_bar"),
            "com.brave.browser" to listOf("com.brave.browser:id/url_bar"),
            "com.microsoft.emmx" to listOf("com.microsoft.emmx:id/url_bar"),
            "org.mozilla.firefox" to listOf("org.mozilla.firefox:id/mozac_browser_toolbar_url_view"),
            "com.sec.android.app.sbrowser" to listOf("com.sec.android.app.sbrowser:id/location_bar_edit_text"),
            "com.opera.browser" to listOf("com.opera.browser:id/url_field"),
            "com.duckduckgo.mobile.android" to listOf("com.duckduckgo.mobile.android:id/omnibarTextInput"),
            "com.vivaldi.browser" to listOf("com.vivaldi.browser:id/url_bar"),
            "com.kiwibrowser.browser" to listOf("com.kiwibrowser.browser:id/url_bar")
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
                    svc.currentForegroundPkg = targetPkg
                    svc.evaluateAppRule(targetPkg)
                }
            }
        }

        fun normalizeDomain(raw: String?): String? {
            if (raw.isNullOrBlank()) return null
            var s = raw.trim().lowercase(Locale.US)
            if (s.contains(" ")) return null
            val schemeIdx = s.indexOf("://")
            if (schemeIdx >= 0) {
                s = s.substring(schemeIdx + 3)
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
    private var currentForegroundPkg: String? = null
    private var overlayVisible: Boolean = false
    private var lastUrlScanMs: Long = 0L
    private var lastOverlayLaunchMs: Long = 0L
    private var lastOverlayTarget: String = ""
    private var tickScheduled: Boolean = false

    private val tickRunnable = object : Runnable {
        override fun run() {
            tickScheduled = false
            val pkg = currentForegroundPkg ?: return
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            if (pm != null && !pm.isInteractive) {
                pillController?.hideImmediately("screen_off")
                return
            }
            if (overlayVisible || WellbeingOverlayActivity.isCurrentlyVisible) {
                return
            }
            val keepTicking = evaluateAppRule(pkg)
            if (keepTicking) {
                scheduleTick()
            }
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        WellbeingMonitorService.cleanupRemovedNotifications(this)
        pillController = FloatingPillController(this) { pkg, method ->
            if (method == "mindfulPause") {
                val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
                val st = loadState(prefs, "state_v3_$pkg")
                st.put("activeSessionRemainingSec", 0)
                prefs.edit().putString("state_v3_$pkg", st.toString()).apply()
                evaluateAppRule(pkg)
            }
        }
    }

    override fun onDestroy() {
        handler.removeCallbacks(tickRunnable)
        tickScheduled = false
        pillController?.destroy("a11y_destroy")
        pillController = null
        if (instance === this) {
            instance = null
        }
        super.onDestroy()
    }

    override fun onInterrupt() {}

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val eventType = event.eventType
        if (eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            eventType != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) {
            return
        }

        val pkg = event.packageName?.toString() ?: return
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
                pillController?.hideImmediately("mizan_main")
            }
            return
        }

        if (pkg == "com.android.systemui") {
            if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
                (cls.contains("Recents", ignoreCase = true) ||
                    cls.contains("Overview", ignoreCase = true))
            ) {
                pillController?.hideImmediately("recents")
            }
            return
        }

        // 1. Strict Block Settings/Uninstall bypass guard
        if (checkStrictBlockSettingsBypass(pkg, cls)) {
            return
        }

        // 2. Website blocking inside supported browsers (on both state and content changes, throttled)
        if (BROWSER_URL_VIEW_IDS.containsKey(pkg)) {
            val now = System.currentTimeMillis()
            if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED || now - lastUrlScanMs >= 350L) {
                lastUrlScanMs = now
                if (checkBrowserWebsiteRules(pkg)) {
                    return
                }
            }
        }

        // 3. App-level foreground transitions & rule enforcement
        if (eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            if (currentForegroundPkg != pkg) {
                recordLeftForeground(currentForegroundPkg)
                currentForegroundPkg = pkg
                recordAppLaunch(pkg)
            }
            val keepTicking = evaluateAppRule(pkg)
            if (keepTicking) {
                scheduleTick()
            } else {
                handler.removeCallbacks(tickRunnable)
                tickScheduled = false
            }
        }
    }

    private fun scheduleTick() {
        if (tickScheduled) return
        tickScheduled = true
        handler.postDelayed(tickRunnable, 1000L)
    }

    private fun isInDismissCooldown(targetKey: String): Boolean {
        val now = System.currentTimeMillis()
        if (WellbeingOverlayActivity.isCurrentlyVisible || overlayVisible) return true
        if (targetKey == lastOverlayTarget && now - lastOverlayLaunchMs < 1_500L) return true
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val anyUntil = prefs.getLong("dismiss_cooldown_any_until", 0L)
        if (now < anyUntil) return true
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
            unlockAtMs = strictEndMs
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

    // ──────────────────── Website Blocking (Part D) ────────────────────

    private fun checkBrowserWebsiteRules(browserPkg: String): Boolean {
        val visitedDomain = extractBrowserDomain(browserPkg) ?: return false
        val strictEndMs = getActiveStrictBlockEndMs()
        if (strictEndMs > 0L) {
            for (target in getActiveStrictBlockTargets()) {
                if (!target.startsWith("web:")) continue
                val ruleDomain = target.removePrefix("web:")
                if (domainMatches(visitedDomain, ruleDomain)) {
                    if (isInDismissCooldown(target)) return true
                    val isAr = isArabicLocale()
                    performGlobalAction(GLOBAL_ACTION_BACK)
                    performGlobalAction(GLOBAL_ACTION_HOME)
                    launchBlockOverlay(
                        mode = "block",
                        targetKey = target,
                        displayName = visitedDomain,
                        unlockText = if (isAr) "موقع مقفل بالحظر الصارم" else "Locked by Strict Block",
                        unlockAtMs = strictEndMs
                    )
                    return true
                }
            }
        }

        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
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
            val shouldBlock = when (method) {
                "fullBlock" -> true
                "quickBlock" -> {
                    val until = rule.optLong("quickBlockUntilMs", 0L)
                    until > now
                }
                "timeIntervals" -> {
                    findActiveIntervalEndMs(
                        rule.optJSONArray("intervals"),
                        rule.optJSONArray("activeDays")
                    ) > 0L
                }
                "useLimit", "mindfulPause" -> {
                    // Any active website useLimit/mindfulPause with 0 allowed minutes blocks immediately.
                    val dailyMins = rule.optInt("dailyLimitMinutes", 0)
                    dailyMins <= 0 || getWebsiteSecondsToday(prefs, ruleDomain) >= dailyMins * 60L
                }
                else -> false
            }

            if (shouldBlock) {
                val targetKey = "web:$ruleDomain"
                if (isInDismissCooldown(targetKey)) return true
                val unlockAt = when (method) {
                    "quickBlock" -> rule.optLong("quickBlockUntilMs", 0L)
                    "timeIntervals" -> findActiveIntervalEndMs(
                        rule.optJSONArray("intervals"),
                        rule.optJSONArray("activeDays")
                    )
                    else -> 0L
                }
                val isAr = isArabicLocale()
                performGlobalAction(GLOBAL_ACTION_BACK)
                performGlobalAction(GLOBAL_ACTION_HOME)
                launchBlockOverlay(
                    mode = "block",
                    targetKey = targetKey,
                    displayName = visitedDomain,
                    unlockText = if (isAr) "هذا الموقع محظور الآن" else "This website is currently blocked",
                    unlockAtMs = unlockAt,
                    motivationalText = rule.optString("motivationalMessage", "")
                )
                return true
            }
        }
        return false
    }

    private fun extractBrowserDomain(browserPkg: String): String? {
        val root = try {
            rootInActiveWindow
        } catch (_: Exception) {
            null
        } ?: return null

        try {
            val viewIds = BROWSER_URL_VIEW_IDS[browserPkg] ?: emptyList()
            for (viewId in viewIds) {
                val nodes = root.findAccessibilityNodeInfosByViewId(viewId)
                if (!nodes.isNullOrEmpty()) {
                    for (node in nodes) {
                        val txt = node.text?.toString()
                        val domain = normalizeDomain(txt)
                        @Suppress("DEPRECATION")
                        node.recycle()
                        if (domain != null) return domain
                    }
                }
            }
            return findUrlInEditTextFallback(root, 0)
        } catch (_: Exception) {
            return null
        } finally {
            @Suppress("DEPRECATION")
            root.recycle()
        }
    }

    private fun findUrlInEditTextFallback(node: AccessibilityNodeInfo, depth: Int): String? {
        if (depth > 6) return null
        val cls = node.className?.toString() ?: ""
        if (cls.contains("EditText", ignoreCase = true) || cls.contains("TextView", ignoreCase = true)) {
            val txt = node.text?.toString()
            if (txt != null && (txt.contains('.') && !txt.contains(' '))) {
                val domain = normalizeDomain(txt)
                if (domain != null) return domain
            }
        }
        val count = node.childCount.coerceAtMost(15)
        for (i in 0 until count) {
            val child = node.getChild(i) ?: continue
            val res = try {
                findUrlInEditTextFallback(child, depth + 1)
            } finally {
                @Suppress("DEPRECATION")
                child.recycle()
            }
            if (res != null) return res
        }
        return null
    }

    private fun getWebsiteSecondsToday(prefs: android.content.SharedPreferences, domain: String): Long {
        val today = WellbeingMonitorService.todayKey()
        val key = "web_used_${today}_$domain"
        return prefs.getLong(key, 0L)
    }

    // ──────────────────── App Rules & Strict Block Evaluation ────────────────────

    private fun evaluateAppRule(pkg: String): Boolean {
        val now = System.currentTimeMillis()
        val prefs = getSharedPreferences(WellbeingMonitorService.PREFS_NAME, Context.MODE_PRIVATE)
        val appName = resolveAppName(prefs, pkg)

        // Strict Block takes highest precedence
        val strictEndMs = getActiveStrictBlockEndMs()
        if (strictEndMs > 0L && getActiveStrictBlockTargets().contains(pkg)) {
            pillController?.hideImmediately("strict_block:$pkg")
            if (!isInDismissCooldown(pkg)) {
                val isAr = isArabicLocale()
                launchBlockOverlay(
                    mode = "block",
                    targetKey = pkg,
                    displayName = appName,
                    unlockText = if (isAr) "مقفل بالحظر الصارم" else "Locked by Strict Block",
                    unlockAtMs = strictEndMs
                )
            }
            return false
        }

        // V3 Rule evaluation
        val rawRule = prefs.getString("rule_v3_$pkg", null) ?: run {
            pillController?.hideImmediately("no_rule:$pkg")
            return false
        }
        val rule = try {
            JSONObject(rawRule)
        } catch (_: Exception) {
            return false
        }

        if (!rule.optBoolean("enabled", true)) {
            pillController?.hideImmediately("rule_disabled:$pkg")
            return false
        }
        val pausedUntilMs = rule.optLong("pausedUntilMs", 0L)
        if (pausedUntilMs > now) {
            pillController?.hideImmediately("rule_paused:$pkg")
            return false
        }

        val method = rule.optString("method", "")
        val motivational = rule.optString("motivationalMessage", "")
        val isAr = isArabicLocale()

        when (method) {
            "fullBlock" -> {
                if (!isInDismissCooldown(pkg)) {
                    launchBlockOverlay(
                        mode = "block",
                        targetKey = pkg,
                        displayName = appName,
                        unlockText = if (isAr) "هذا التطبيق محظور بالكامل" else "This app is fully blocked",
                        motivationalText = motivational
                    )
                }
                return false
            }

            "quickBlock" -> {
                val until = rule.optLong("quickBlockUntilMs", 0L)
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

            "timeIntervals" -> {
                val endMs = findActiveIntervalEndMs(
                    rule.optJSONArray("intervals"),
                    rule.optJSONArray("activeDays")
                )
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

            "useLimit" -> {
                if (!isDayInArray(rule.optJSONArray("activeDays"), isoWeekday())) {
                    pillController?.hideImmediately("day_inactive:$pkg")
                    return false
                }
                val groupId = rule.optString("groupId", "")
                val groupPackages = resolveGroupPackages(prefs, pkg, groupId)
                val dailyLimitMin = rule.optInt("dailyLimitMinutes", 0)
                val maxLaunches = rule.optInt("maxLaunchesPerDay", 0)

                if (dailyLimitMin > 0) {
                    val usedSec = getUsageSecondsToday(groupPackages)
                    val limitSec = dailyLimitMin * 60L
                    if (usedSec >= limitSec) {
                        if (!isInDismissCooldown(pkg)) {
                            launchBlockOverlay(
                                mode = "block",
                                targetKey = pkg,
                                displayName = appName,
                                unlockText = if (isAr) "يُفتح غدًا" else "Unlocks tomorrow",
                                motivationalText = motivational
                            )
                        }
                        return false
                    }
                }

                if (maxLaunches > 0) {
                    val stateKey = if (groupId.isNotEmpty()) "state_v3_group_$groupId" else "state_v3_$pkg"
                    val state = loadState(prefs, stateKey)
                    val launches = if (state.optString("launchDateKey", "") == WellbeingMonitorService.todayKey()) {
                        state.optInt("launchesToday", 0)
                    } else {
                        0
                    }
                    if (launches > maxLaunches) {
                        if (!isInDismissCooldown(pkg)) {
                            launchBlockOverlay(
                                mode = "block",
                                targetKey = pkg,
                                displayName = appName,
                                unlockText = if (isAr) "تجاوزت عدد مرات الفتح اليوم" else "Daily launch limit reached",
                                motivationalText = motivational
                            )
                        }
                        return false
                    }
                }
                return true
            }

            "mindfulPause" -> {
                val passUntil = prefs.getLong("pass_until_$pkg", 0L)
                if (now < passUntil) return true

                val state = loadState(prefs, "state_v3_$pkg")
                val today = WellbeingMonitorService.todayKey()
                val sameDay = state.optString("sessionDateKey", "") == today
                val remSec = if (sameDay) state.optInt("activeSessionRemainingSec", 0) else 0
                if (remSec > 0) {
                    val nextRem = (remSec - 1).coerceAtLeast(0)
                    state.put("activeSessionRemainingSec", nextRem)
                    prefs.edit().putString("state_v3_$pkg", state.toString()).apply()
                    if (nextRem > 0) {
                        return true
                    }
                }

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
                            sessionMinutes = rule.optInt("sessionDurationMinutes", 5).coerceAtLeast(1),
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
        motivationalText: String = ""
    ) {
        if (WellbeingOverlayActivity.isCurrentlyVisible || overlayVisible) return
        lastOverlayLaunchMs = System.currentTimeMillis()
        lastOverlayTarget = targetKey
        overlayVisible = true
        pillController?.hideImmediately("launch_overlay:$mode:$targetKey")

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
            putExtra(WellbeingOverlayActivity.EXTRA_IS_FOCUS_LOCK, false)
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
        val stateKey = if (groupId.isNotEmpty()) "state_v3_group_$groupId" else "state_v3_$pkg"
        val state = loadState(prefs, stateKey)
        val now = System.currentTimeMillis()
        val lastLeft = state.optLong("lastLeftMs", 0L)
        if (lastLeft > 0L && now - lastLeft < 10_000L) return

        val today = WellbeingMonitorService.todayKey()
        val prev = if (state.optString("launchDateKey", "") == today) {
            state.optInt("launchesToday", 0)
        } else {
            0
        }
        state.put("launchDateKey", today)
        state.put("launchesToday", prev + 1)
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
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager ?: return 0L
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val start = cal.timeInMillis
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
