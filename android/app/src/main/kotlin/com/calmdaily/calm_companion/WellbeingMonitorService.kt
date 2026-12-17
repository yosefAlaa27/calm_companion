package com.calmdaily.calm_companion

import android.app.AppOpsManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import androidx.annotation.Keep
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

@Keep
class WellbeingMonitorService : Service() {
    companion object {
        const val CHANNEL_ID = "mizan_wellbeing_bg_silent"
        private const val LEGACY_STATUS_CHANNEL_ID = "mizan_wellbeing_monitor"
        const val WARN_CHANNEL_ID = "mizan_wellbeing_warn"
        const val SESSION_CHANNEL_ID = "mizan_wellbeing_session"
        const val NOTIFICATION_ID = 9201
        const val SESSION_NOTIFICATION_ID = 9202
        const val BLOCK_NOTIFICATION_ID = 9203
        const val WARN_NOTIFICATION_ID = 9204
        const val PREFS_NAME = "mizan_native_wellbeing"

        const val ACTION_FOREGROUND_CHANGED = "com.calmdaily.calm_companion.FOREGROUND_CHANGED"
        const val EXTRA_FOREGROUND_PKG = "foregroundPackage"
        const val ACTION_END_SESSION = "com.calmdaily.calm_companion.END_SESSION"
        const val ACTION_RECENTS_OPENED = "com.calmdaily.calm_companion.RECENTS_OPENED"
        const val EXTRA_SESSION_PKG = "sessionPackage"

        private const val POLL_INTERVAL_MS = 500L
        const val SESSION_AWAY_TIMEOUT_MS = 30 * 60 * 1000L

        @Volatile
        private var activeInstance: WellbeingMonitorService? = null

        fun onAccessibilityForegroundChanged(context: Context, pkg: String) {
            val svc = activeInstance
            if (svc != null) {
                svc.handler.post { svc.handleAccessibilityForeground(pkg) }
                return
            }
            if (!hasAnyActiveRules(context)) return
            val intent = Intent(context, WellbeingMonitorService::class.java).apply {
                action = ACTION_FOREGROUND_CHANGED
                putExtra(EXTRA_FOREGROUND_PKG, pkg)
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (t: Throwable) {
                MizanPillLogger.w(context, "startForegroundService failed from A11y", t)
            }
        }

        fun onAccessibilityRecentsOpened(context: Context) {
            val svc = activeInstance ?: return
            svc.handler.post { svc.handleRecentsOpened() }
        }

        fun notifyOverlayActive(
            context: Context,
            active: Boolean,
            targetPkg: String,
            enteredSession: Boolean
        ) {
            val svc = activeInstance
            if (svc != null) {
                svc.handler.post {
                    svc.handleOverlayActivityState(active, targetPkg, enteredSession)
                }
                return
            }
            if (!active && enteredSession && hasAnyActiveRules(context)) {
                val intent = Intent(context, WellbeingMonitorService::class.java).apply {
                    action = ACTION_FOREGROUND_CHANGED
                    putExtra(EXTRA_FOREGROUND_PKG, targetPkg)
                }
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        context.startForegroundService(intent)
                    } else {
                        context.startService(intent)
                    }
                } catch (t: Throwable) {
                    MizanPillLogger.w(context, "startForegroundService failed after overlay", t)
                }
            }
        }

        fun hasAnyActiveRules(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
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
            if (!hasAnyActiveRules(context)) {
                stop(context)
                return
            }
            val intent = Intent(context, WellbeingMonitorService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Exception) {
            }
        }

        fun stop(context: Context) {
            activeInstance?.let { svc ->
                svc.handler.post { svc.pillController?.destroy("service_stop_called") }
            }
            FloatingSessionBubbleService.hide(context)
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                nm.cancel(SESSION_NOTIFICATION_ID)
            } catch (_: Exception) {
            }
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

    private val handler = Handler(Looper.getMainLooper())
    private var pillController: FloatingPillController? = null
    private var isScreenInteractive = true
    private var lastForegroundPkg: String? = null
    private var lastTickMs: Long = 0L
    private var lastOverlayShownAt = 0L
    private var activeSessionPkg: String? = null
    private var showingIndicatorPkg: String? = null
    private var lastAccessibilityPkg: String? = null
    private var lastAccessibilityAtMs: Long = 0L
    private var cachedA11yEnabled: Boolean = false
    private var lastA11yCheckMs: Long = 0L
    private var lastSessionEnteredAtMs: Long = 0L
    private var isFullscreenOverlayActive: Boolean = false

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    isScreenInteractive = false
                    lastTickMs = 0L
                    lastAccessibilityPkg = null
                    lastAccessibilityAtMs = 0L
                    handler.removeCallbacks(pollRunnable)
                    hideForegroundIndicatorOnly(immediate = true, reason = "screen_off")
                }
                Intent.ACTION_SCREEN_ON, Intent.ACTION_USER_PRESENT -> {
                    isScreenInteractive = true
                    lastTickMs = System.currentTimeMillis()
                    scheduleNextPoll(250L)
                }
            }
        }
    }

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!isScreenInteractive) return
            try {
                checkForegroundApp(null)
            } catch (_: Exception) {
            }
            scheduleNextPoll(POLL_INTERVAL_MS)
        }
    }

    private fun scheduleNextPoll(delayMs: Long) {
        handler.removeCallbacks(pollRunnable)
        if (isScreenInteractive) {
            handler.postDelayed(pollRunnable, delayMs)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        activeInstance = this
        pillController = FloatingPillController(this) { pkg, method ->
            handlePillActionClicked(pkg, method)
        }
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        isScreenInteractive = pm?.isInteractive ?: true
        lastTickMs = System.currentTimeMillis()

        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(screenReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(screenReceiver, filter)
        }
        MizanPillLogger.d(this, "WellbeingMonitorService.onCreate()")
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        pillController?.onConfigurationChanged()
    }

    private fun handlePillActionClicked(pkg: String, method: String) {
        if (method == "mindfulPause" && pkg.isNotEmpty()) {
            endActiveSession(pkg, goHome = true)
        } else {
            hideForegroundIndicatorOnly(immediate = true, reason = "relock_home_btn")
            val home = Intent(Intent.ACTION_MAIN).apply {
                addCategory(Intent.CATEGORY_HOME)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            try {
                startActivity(home)
            } catch (_: Exception) {
            }
        }
    }

    private fun handleAccessibilityForeground(pkg: String) {
        if (!isScreenInteractive) return
        lastAccessibilityPkg = pkg
        lastAccessibilityAtMs = System.currentTimeMillis()
        MizanPillLogger.d(this, "A11y foreground=$pkg (fullscreenActive=$isFullscreenOverlayActive)")
        try {
            checkForegroundApp(pkg)
        } catch (t: Throwable) {
            MizanPillLogger.w(this, "checkForegroundApp failed on A11y event", t)
        }
    }

    private fun handleRecentsOpened() {
        hideForegroundIndicatorOnly(immediate = false, reason = "recents_opened")
    }

    private fun handleOverlayActivityState(
        active: Boolean,
        targetPkg: String,
        enteredSession: Boolean
    ) {
        isFullscreenOverlayActive = active
        if (active) {
            pillController?.enterBlockedFullscreen("overlay_activity_shown:$targetPkg")
            cancelSessionNotification()
            showingIndicatorPkg = null
            return
        }

        pillController?.exitBlockedFullscreen("overlay_activity_closed:$targetPkg:entered=$enteredSession")
        if (enteredSession && targetPkg.isNotEmpty()) {
            val now = System.currentTimeMillis()
            lastSessionEnteredAtMs = now
            lastAccessibilityPkg = targetPkg
            lastAccessibilityAtMs = now
            lastForegroundPkg = targetPkg
            try {
                checkForegroundApp(targetPkg)
            } catch (t: Throwable) {
                MizanPillLogger.w(this, "checkForegroundApp failed after session enter", t)
            }
        }
    }

    private fun isAccessibilityDetectorEnabled(): Boolean {
        val now = System.currentTimeMillis()
        if (now - lastA11yCheckMs < 5_000L) {
            return cachedA11yEnabled
        }
        lastA11yCheckMs = now
        val enabledServices = try {
            Settings.Secure.getString(
                contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
            ) ?: ""
        } catch (_: Exception) {
            ""
        }
        cachedA11yEnabled = enabledServices.contains(
            "$packageName/${MizanAccessibilityService::class.java.name}",
            ignoreCase = true
        ) || enabledServices.contains(
            "$packageName/.MizanAccessibilityService",
            ignoreCase = true
        )
        return cachedA11yEnabled
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_END_SESSION -> {
                val sessionPkg = intent.getStringExtra(EXTRA_SESSION_PKG) ?: activeSessionPkg
                if (!sessionPkg.isNullOrEmpty()) {
                    endActiveSession(sessionPkg, goHome = true)
                }
            }
            ACTION_RECENTS_OPENED -> {
                handleRecentsOpened()
            }
        }

        if (!hasAnyActiveRules(this)) {
            stopSelf()
            return START_NOT_STICKY
        }

        createNotificationChannels()
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        val immediatePkg = if (intent?.action == ACTION_FOREGROUND_CHANGED) {
            intent.getStringExtra(EXTRA_FOREGROUND_PKG)
        } else {
            null
        }
        if (!immediatePkg.isNullOrEmpty() && isScreenInteractive) {
            lastAccessibilityPkg = immediatePkg
            lastAccessibilityAtMs = System.currentTimeMillis()
            try {
                checkForegroundApp(immediatePkg)
            } catch (_: Exception) {
            }
        }

        if (isScreenInteractive) {
            scheduleNextPoll(POLL_INTERVAL_MS)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        MizanPillLogger.d(this, "WellbeingMonitorService.onDestroy()")
        if (activeInstance === this) {
            activeInstance = null
        }
        handler.removeCallbacks(pollRunnable)
        pillController?.destroy("service_onDestroy")
        pillController = null
        showingIndicatorPkg = null
        cancelSessionNotification()
        try {
            unregisterReceiver(screenReceiver)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }

    private fun hasUsageAccess(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun defaultLauncherPackage(): String? {
        val homeIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_HOME)
        }
        val resolveInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.resolveActivity(
                homeIntent,
                PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong())
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.resolveActivity(homeIntent, PackageManager.MATCH_DEFAULT_ONLY)
        }
        return resolveInfo?.activityInfo?.packageName
    }

    private fun checkAwayTimeouts(now: Long, currentPkg: String?) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        for ((key, value) in prefs.all) {
            if (!key.startsWith("state_v3_") || value !is String) continue
            val pkg = key.removePrefix("state_v3_")
            if (pkg == currentPkg) continue
            val state = try {
                JSONObject(value)
            } catch (_: Exception) {
                continue
            }
            val remSec = state.optInt("activeSessionRemainingSec", 0)
            if (remSec <= 0) continue

            val leftAt = state.optLong("lastLeftSessionMs", 0L)
            if (leftAt > 0L && (now - leftAt) >= SESSION_AWAY_TIMEOUT_MS) {
                closeMindfulSessionInPrefs(prefs, pkg)
                if (activeSessionPkg == pkg) activeSessionPkg = null
            }
        }
    }

    private fun getForegroundPackage(overridePkg: String?): String? {
        if (!overridePkg.isNullOrEmpty()) return overridePkg

        val nowMs = System.currentTimeMillis()
        // When AccessibilityService is enabled and has delivered an event, it is the sole
        // foreground detector: do NOT fight it with lagging UsageEvents 10s polling.
        if (isAccessibilityDetectorEnabled() && !lastAccessibilityPkg.isNullOrEmpty()) {
            return lastAccessibilityPkg
        }

        if (!hasUsageAccess()) return lastForegroundPkg
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val events = usm.queryEvents(nowMs - 10_000L, nowMs)
        val event = UsageEvents.Event()
        var latestPkg: String? = null
        var latestTs = 0L
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val isResumed = event.eventType == UsageEvents.Event.ACTIVITY_RESUMED ||
                @Suppress("DEPRECATION")
                (event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND)
            if (isResumed && event.timeStamp >= latestTs) {
                // Ignore stale events from our own recently-closed WellbeingOverlayActivity
                // during the 3s handoff after tapping Enter on Mindful Pause.
                if (event.packageName == packageName &&
                    !isFullscreenOverlayActive &&
                    (nowMs - lastSessionEnteredAtMs) < 3_000L
                ) {
                    continue
                }
                latestTs = event.timeStamp
                latestPkg = event.packageName
            }
        }
        return latestPkg ?: lastForegroundPkg
    }

    private fun getUsageSecondsInPeriod(pkg: String, period: String): Int {
        if (!hasUsageAccess()) return 0
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val now = System.currentTimeMillis()
        val cal = Calendar.getInstance().apply {
            if (period == "hour") {
                set(Calendar.MINUTE, 0)
            } else {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
            }
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val start = cal.timeInMillis
        val events = usm.queryEvents(start, now)
        val event = UsageEvents.Event()
        var activeStart = -1L
        var totalMs = 0L
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val ts = event.timeStamp.coerceIn(start, now)
            if (event.eventType == UsageEvents.Event.SCREEN_NON_INTERACTIVE ||
                event.eventType == UsageEvents.Event.KEYGUARD_SHOWN
            ) {
                if (activeStart >= 0L && ts >= activeStart) {
                    totalMs += (ts - activeStart)
                }
                activeStart = -1L
                continue
            }
            if (event.packageName != pkg) {
                if ((event.eventType == UsageEvents.Event.ACTIVITY_RESUMED ||
                        @Suppress("DEPRECATION") (event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND)) &&
                    activeStart >= 0L &&
                    ts >= activeStart
                ) {
                    totalMs += (ts - activeStart)
                    activeStart = -1L
                }
                continue
            }
            when (event.eventType) {
                UsageEvents.Event.ACTIVITY_RESUMED,
                @Suppress("DEPRECATION") UsageEvents.Event.MOVE_TO_FOREGROUND -> {
                    if (activeStart < 0L) activeStart = ts
                }
                UsageEvents.Event.ACTIVITY_PAUSED,
                @Suppress("DEPRECATION") UsageEvents.Event.MOVE_TO_BACKGROUND,
                UsageEvents.Event.ACTIVITY_STOPPED -> {
                    if (activeStart >= 0L && ts >= activeStart) {
                        totalMs += (ts - activeStart)
                    }
                    activeStart = -1L
                }
            }
        }
        if (activeStart >= 0L && now >= activeStart) {
            totalMs += (now - activeStart)
        }
        return (totalMs / 1000L).toInt()
    }

    private fun isoWeekday(): Int = when (Calendar.getInstance().get(Calendar.DAY_OF_WEEK)) {
        Calendar.MONDAY -> 1
        Calendar.TUESDAY -> 2
        Calendar.WEDNESDAY -> 3
        Calendar.THURSDAY -> 4
        Calendar.FRIDAY -> 5
        Calendar.SATURDAY -> 6
        Calendar.SUNDAY -> 7
        else -> 1
    }

    private fun nextHourTimestampMs(): Long = Calendar.getInstance().apply {
        add(Calendar.HOUR_OF_DAY, 1)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    private fun checkForegroundApp(overridePkg: String?) {
        val now = System.currentTimeMillis()
        val elapsedSec = if (lastTickMs > 0L) {
            ((now - lastTickMs) / 1000L).toInt().coerceIn(0, 5)
        } else {
            0
        }
        if (elapsedSec > 0 || lastTickMs == 0L) {
            lastTickMs = now
        }

        val pkg = getForegroundPackage(overridePkg)
        val prevPkg = lastForegroundPkg
        if (prevPkg != null && prevPkg != pkg && prevPkg != packageName) {
            recordLeftForeground(prevPkg, now)
        }

        checkAwayTimeouts(now, pkg)

        if (pkg == null) return

        if (isFullscreenOverlayActive) {
            return
        }

        val launcherPkg = defaultLauncherPackage()
        if (pkg == packageName || pkg == "com.android.systemui" || pkg == launcherPkg) {
            hideForegroundIndicatorOnly(immediate = false, reason = "system_or_home:$pkg")
            lastForegroundPkg = pkg
            return
        }

        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val isFocusLocked = prefs.getBoolean("lock_$pkg", false)
        val appName = resolveAppName(prefs, pkg)

        if (isFocusLocked) {
            hideForegroundIndicatorOnly(immediate = true, reason = "focus_lock:$pkg")
            if (now - lastOverlayShownAt >= 1800L) {
                lastOverlayShownAt = now
                launchOverlay(
                    mode = "blocked",
                    pkg = pkg,
                    appName = appName,
                    canExtend = false,
                    isFocusLock = true,
                    unlockText = "مقفل أثناء جلسة التركيز"
                )
            }
            lastForegroundPkg = pkg
            return
        }

        val ruleJson = prefs.getString("rule_v3_$pkg", null)
        if (ruleJson != null) {
            evaluateV3Rule(
                prefs = prefs,
                pkg = pkg,
                prevPkg = prevPkg,
                appName = appName,
                ruleJson = ruleJson,
                now = now,
                elapsedSec = elapsedSec
            )
            lastForegroundPkg = pkg
            return
        }

        // No rule on current foreground app -> hide bubble & session notification immediately
        hideForegroundIndicatorOnly()
        lastForegroundPkg = pkg
    }

    private fun resolveAppName(prefs: android.content.SharedPreferences, pkg: String): String {
        val stored = prefs.getString("name_$pkg", null)
        if (!stored.isNullOrBlank()) return stored
        return try {
            val info = packageManager.getApplicationInfo(pkg, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (_: Exception) {
            pkg
        }
    }

    private fun recordLeftForeground(pkg: String, now: Long) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val ed = prefs.edit()
        val raw = prefs.getString("state_v3_$pkg", null)
        if (raw != null) {
            try {
                val obj = JSONObject(raw)
                obj.put("lastLeftForegroundMs", now)
                if (obj.optInt("activeSessionRemainingSec", 0) > 0 &&
                    obj.optLong("lastLeftSessionMs", 0L) == 0L
                ) {
                    obj.put("lastLeftSessionMs", now)
                }
                ed.putString("state_v3_$pkg", obj.toString())
            } catch (_: Exception) {
            }
        }

        val ruleRaw = prefs.getString("rule_v3_$pkg", null)
        if (ruleRaw != null) {
            try {
                val ruleObj = JSONObject(ruleRaw)
                val sharedGroup = ruleObj.optBoolean("sharedGroupCounter", false)
                val groupId = ruleObj.optString("groupId", "").trim()
                if (sharedGroup && groupId.isNotEmpty()) {
                    val groupKey = "state_v3_group_$groupId"
                    val groupRaw = prefs.getString(groupKey, null)
                    val groupObj = if (groupRaw != null) JSONObject(groupRaw) else JSONObject()
                    groupObj.put("lastLeftForegroundMs", now)
                    ed.putString(groupKey, groupObj.toString())
                }
            } catch (_: Exception) {
            }
        }
        ed.apply()
        if (showingIndicatorPkg == pkg) {
            hideForegroundIndicatorOnly()
        }
    }

    private fun closeMindfulSessionInPrefs(
        prefs: android.content.SharedPreferences,
        pkg: String
    ) {
        val rawState = prefs.getString("state_v3_$pkg", null) ?: return
        val rawRule = prefs.getString("rule_v3_$pkg", null) ?: return
        val state = try {
            JSONObject(rawState)
        } catch (_: Exception) {
            return
        }
        val rule = try {
            JSONObject(rawRule)
        } catch (_: Exception) {
            return
        }
        if (state.optInt("activeSessionRemainingSec", 0) <= 0) return

        val sessionMinutes = rule.optInt("sessionMinutes", 5).coerceAtLeast(1)
        val sessionsPerDay = rule.optInt("sessionsPerDay", 10).coerceAtLeast(1)
        val reserved = state.optDouble("activeSessionReserved", 1.0).coerceIn(0.0, 1.0)
        val elapsed = state.optInt("activeSessionElapsedSec", 0)
        val halfNormalSec = (sessionMinutes * 60) / 2.0
        val endedBeforeHalf = elapsed <= halfNormalSec
        val actualCost = if (endedBeforeHalf && reserved >= 1.0) 0.5 else reserved
        val refund = (reserved - actualCost).coerceIn(0.0, 1.0)
        val nextUsed = (state.optDouble("sessionsUsedToday", 0.0) - refund)
            .coerceIn(0.0, sessionsPerDay.toDouble())

        state.put("sessionsUsedToday", nextUsed)
        state.put("activeSessionRemainingSec", 0)
        state.put("activeSessionTotalSec", 0)
        state.put("activeSessionElapsedSec", 0)
        state.put("lastLeftSessionMs", 0L)
        state.put("activeSessionReserved", 0.0)
        prefs.edit().putString("state_v3_$pkg", state.toString()).apply()
    }

    private fun formatShortRemaining(seconds: Int): String {
        val mins = ((seconds + 59) / 60).coerceAtLeast(1)
        val h = mins / 60
        val m = mins % 60
        return if (h > 0) "$h س $m د" else "$m د"
    }

    private fun evaluateV3Rule(
        prefs: android.content.SharedPreferences,
        pkg: String,
        prevPkg: String?,
        appName: String,
        ruleJson: String,
        now: Long,
        elapsedSec: Int
    ) {
        val rule = try {
            JSONObject(ruleJson)
        } catch (_: Exception) {
            return
        }
        if (!rule.optBoolean("enabled", true)) {
            hideForegroundIndicatorOnly()
            return
        }
        val pausedUntilMs = rule.optLong("pausedUntilMs", 0L)
        if (pausedUntilMs > now) {
            hideForegroundIndicatorOnly()
            return
        }

        val method = rule.optString("method", "useLimit")
        val motivationalText = rule.optString("motivationalText", "").trim()
        val activeDaysArr: JSONArray? = rule.optJSONArray("activeDays")

        if (method == "quickBlock") {
            val endMs = rule.optLong("quickBlockEndMs", 0L)
            if (endMs > now) {
                hideForegroundIndicatorOnly()
                if (now - lastOverlayShownAt >= 1500L) {
                    lastOverlayShownAt = now
                    val remSec = ((endMs - now) / 1000L).toInt().coerceAtLeast(1)
                    launchOverlay(
                        mode = "blocked",
                        pkg = pkg,
                        appName = appName,
                        canExtend = false,
                        isFocusLock = false,
                        unlockText = "تفتح بعد ${formatShortRemaining(remSec)}",
                        unlockAtMs = endMs,
                        motivationalText = motivationalText
                    )
                }
            } else {
                hideForegroundIndicatorOnly()
            }
            return
        }

        if (method == "specificIntervals") {
            val fullDay = rule.optBoolean("fullDay", false)
            if (fullDay) {
                if (isDayInArray(activeDaysArr, isoWeekday())) {
                    hideForegroundIndicatorOnly()
                    if (now - lastOverlayShownAt >= 1500L) {
                        lastOverlayShownAt = now
                        launchOverlay(
                            mode = "blocked",
                            pkg = pkg,
                            appName = appName,
                            canExtend = false,
                            isFocusLock = false,
                            unlockText = "تفتح غدًا",
                            unlockAtMs = 0L,
                            motivationalText = motivationalText
                        )
                    }
                } else {
                    hideForegroundIndicatorOnly()
                }
                return
            }
            val intervalEndMs = findActiveIntervalEndMs(rule.optJSONArray("intervals"), activeDaysArr)
            if (intervalEndMs > now) {
                hideForegroundIndicatorOnly()
                if (now - lastOverlayShownAt >= 1500L) {
                    lastOverlayShownAt = now
                    val remSec = ((intervalEndMs - now) / 1000L).toInt().coerceAtLeast(1)
                    launchOverlay(
                        mode = "blocked",
                        pkg = pkg,
                        appName = appName,
                        canExtend = false,
                        isFocusLock = false,
                        unlockText = "تفتح بعد ${formatShortRemaining(remSec)}",
                        unlockAtMs = intervalEndMs,
                        motivationalText = motivationalText
                    )
                }
            } else {
                hideForegroundIndicatorOnly()
            }
            return
        }

        val fullDay = rule.optBoolean("fullDay", true)
        if (fullDay) {
            if (!isDayInArray(activeDaysArr, isoWeekday())) {
                hideForegroundIndicatorOnly()
                return
            }
        } else {
            val intervalEndMs = findActiveIntervalEndMs(rule.optJSONArray("intervals"), activeDaysArr)
            if (intervalEndMs <= 0L) {
                hideForegroundIndicatorOnly()
                return
            }
        }

        val sharedGroup = rule.optBoolean("sharedGroupCounter", false)
        val groupId = rule.optString("groupId", "").trim()
        val stateKey = if (sharedGroup && groupId.isNotEmpty() && (method == "useLimit" || method == "launchCount")) {
            "state_v3_group_$groupId"
        } else {
            "state_v3_$pkg"
        }
        val stateRaw = prefs.getString(stateKey, null)
        val state = try {
            if (stateRaw != null) JSONObject(stateRaw) else JSONObject()
        } catch (_: Exception) {
            JSONObject()
        }

        val newlyEntered = pkg != prevPkg
        when (method) {
            "useLimit" -> {
                val period = rule.optString("period", "day")
                val pKey = if (period == "hour") "hour:${hourKey()}" else "day:${todayKey()}"
                if (state.optString("periodKey", "") != pKey) {
                    state.put("periodKey", pKey)
                    val initialUsed = if (sharedGroup) 0 else getUsageSecondsInPeriod(pkg, period)
                    state.put("usedSecondsInPeriod", initialUsed)
                    state.put("warn60Sent", false)
                }
                val tracked = state.optInt("usedSecondsInPeriod", 0) + elapsedSec
                val usedSecs = if (sharedGroup) tracked else maxOf(tracked, getUsageSecondsInPeriod(pkg, period))
                state.put("usedSecondsInPeriod", usedSecs)

                val allowedSecs = rule.optInt("allowedMinutes", 30).coerceAtLeast(1) * 60
                val remainingSecs = (allowedSecs - usedSecs).coerceAtLeast(0)

                if (remainingSecs in 1..60 && !state.optBoolean("warn60Sent", false)) {
                    state.put("warn60Sent", true)
                    showOneMinuteWarning(appName)
                }
                prefs.edit().putString(stateKey, state.toString()).apply()

                if (remainingSecs <= 0) {
                    hideForegroundIndicatorOnly()
                    if (now - lastOverlayShownAt >= 1500L) {
                        lastOverlayShownAt = now
                        val unlockAt = if (period == "hour") nextHourTimestampMs() else 0L
                        val unlockText = if (period == "hour") "تفتح عند رأس الساعة" else "تفتح غدًا"
                        launchOverlay(
                            mode = "blocked",
                            pkg = pkg,
                            appName = appName,
                            canExtend = false,
                            isFocusLock = false,
                            unlockText = unlockText,
                            unlockAtMs = unlockAt,
                            motivationalText = motivationalText
                        )
                    }
                } else {
                    val periodLabel = if (period == "hour") "هذه الساعة" else "اليوم"
                    val timeText = if (remainingSecs >= 60) "${(remainingSecs + 59) / 60}m" else "${remainingSecs}s"
                    showForegroundIndicator(
                        pkg = pkg,
                        appName = appName,
                        method = "useLimit",
                        remainingSec = remainingSecs,
                        timeText = timeText,
                        actionText = "Relock",
                        primaryLabel = "متبقي ${formatShortRemaining(remainingSecs)} $periodLabel"
                    )
                }
            }

            "launchCount" -> {
                val period = rule.optString("period", "day")
                val pKey = if (period == "hour") "hour:${hourKey()}" else "day:${todayKey()}"
                if (state.optString("periodKey", "") != pKey) {
                    state.put("periodKey", pKey)
                    state.put("launchesInPeriod", 0)
                    state.put("lastLeftForegroundMs", 0L)
                }
                var launches = state.optInt("launchesInPeriod", 0)
                val lastLeft = state.optLong("lastLeftForegroundMs", 0L)
                if (newlyEntered && (lastLeft == 0L || now - lastLeft >= 10_000L)) {
                    launches += 1
                    state.put("launchesInPeriod", launches)
                }
                prefs.edit().putString(stateKey, state.toString()).apply()

                val allowedLaunches = rule.optInt("allowedLaunches", 5).coerceAtLeast(1)
                if (launches > allowedLaunches) {
                    hideForegroundIndicatorOnly()
                    if (now - lastOverlayShownAt >= 1500L) {
                        lastOverlayShownAt = now
                        val unlockAt = if (period == "hour") nextHourTimestampMs() else 0L
                        val unlockText = if (period == "hour") "تفتح عند رأس الساعة" else "تفتح غدًا"
                        launchOverlay(
                            mode = "blocked",
                            pkg = pkg,
                            appName = appName,
                            canExtend = false,
                            isFocusLock = false,
                            unlockText = unlockText,
                            unlockAtMs = unlockAt,
                            motivationalText = motivationalText
                        )
                    }
                } else {
                    val periodLabel = if (period == "hour") "هذه الساعة" else "اليوم"
                    val leftCount = (allowedLaunches - launches).coerceAtLeast(0)
                    showForegroundIndicator(
                        pkg = pkg,
                        appName = appName,
                        method = "launchCount",
                        remainingSec = 0,
                        timeText = "$launches/$allowedLaunches",
                        actionText = "Relock",
                        primaryLabel = "الفتحة $launches من $allowedLaunches $periodLabel · متبقي $leftCount"
                    )
                }
            }

            "waitTimer" -> {
                var phase = state.optString("waitPhase", "useWindow")
                var useSecs = state.optInt("waitUseSeconds", 0)
                var waitUntil = state.optLong("waitUntilMs", 0L)
                val useLimitSecs = rule.optInt("useMinutes", 30).coerceAtLeast(1) * 60
                val waitDurationMs = rule.optInt("waitMinutes", 30).coerceAtLeast(1) * 60_000L

                if (phase == "waitWindow") {
                    if (now >= waitUntil) {
                        phase = "useWindow"
                        useSecs = 0
                        waitUntil = 0L
                    }
                } else {
                    useSecs += elapsedSec
                    if (useSecs >= useLimitSecs) {
                        phase = "waitWindow"
                        useSecs = 0
                        waitUntil = now + waitDurationMs
                    }
                }

                state.put("waitPhase", phase)
                state.put("waitUseSeconds", useSecs)
                state.put("waitUntilMs", waitUntil)
                prefs.edit().putString("state_v3_$pkg", state.toString()).apply()

                if (phase == "waitWindow" && now < waitUntil) {
                    hideForegroundIndicatorOnly()
                    if (now - lastOverlayShownAt >= 1500L) {
                        lastOverlayShownAt = now
                        launchOverlay(
                            mode = "blocked",
                            pkg = pkg,
                            appName = appName,
                            canExtend = false,
                            isFocusLock = false,
                            unlockText = "فترة انتظار قصيرة قبل المتابعة",
                            unlockAtMs = waitUntil
                        )
                    }
                } else {
                    val leftSecs = (useLimitSecs - useSecs).coerceAtLeast(0)
                    val timeText = if (leftSecs >= 60) "${(leftSecs + 59) / 60}m" else "${leftSecs}s"
                    showForegroundIndicator(
                        pkg = pkg,
                        appName = appName,
                        method = "waitTimer",
                        remainingSec = leftSecs,
                        timeText = timeText,
                        actionText = "Relock",
                        primaryLabel = "متبقي ${formatShortRemaining(leftSecs)} من الاستخدام"
                    )
                }
            }

            "mindfulPause" -> {
                val today = todayKey()
                if (state.optString("sessionDateKey", "") != today) {
                    state.put("sessionDateKey", today)
                    state.put("sessionsUsedToday", 0.0)
                    state.put("activeSessionRemainingSec", 0)
                    state.put("activeSessionTotalSec", 0)
                    state.put("activeSessionElapsedSec", 0)
                    state.put("activeSessionReserved", 0.0)
                    state.put("lastLeftSessionMs", 0L)
                }

                val pauseSecs = rule.optInt("pauseSeconds", 5).coerceAtLeast(1)
                val sessionMins = rule.optInt("sessionMinutes", 5).coerceAtLeast(1)
                val sessionsPerDay = rule.optInt("sessionsPerDay", 10).coerceAtLeast(1)
                var activeRem = state.optInt("activeSessionRemainingSec", 0)

                if (activeRem > 0) {
                    val leftAt = state.optLong("lastLeftSessionMs", 0L)
                    if (leftAt > 0L && (now - leftAt) >= SESSION_AWAY_TIMEOUT_MS) {
                        prefs.edit().putString("state_v3_$pkg", state.toString()).apply()
                        closeMindfulSessionInPrefs(prefs, pkg)
                        // Re-read state after timeout closure and discard remaining time
                        val updatedRaw = prefs.getString("state_v3_$pkg", null)
                        val updatedState = try {
                            if (updatedRaw != null) JSONObject(updatedRaw) else JSONObject()
                        } catch (_: Exception) {
                            JSONObject()
                        }
                        activeRem = 0
                        for (k in updatedState.keys()) state.put(k, updatedState.get(k))
                    } else {
                        // Return within SESSION_AWAY_TIMEOUT -> clear away marker and resume
                        state.put("lastLeftSessionMs", 0L)
                    }
                }

                val usedSessions = state.optDouble("sessionsUsedToday", 0.0)
                if (activeRem > 0) {
                    activeSessionPkg = pkg
                    activeRem = (activeRem - elapsedSec).coerceAtLeast(0)
                    val activeElapsed = state.optInt("activeSessionElapsedSec", 0) + elapsedSec
                    val totalSec = state.optInt("activeSessionTotalSec", sessionMins * 60).coerceAtLeast(1)
                    state.put("activeSessionRemainingSec", activeRem)
                    state.put("activeSessionElapsedSec", activeElapsed)
                    prefs.edit().putString("state_v3_$pkg", state.toString()).apply()

                    val remSessions = (sessionsPerDay.toDouble() - usedSessions).coerceAtLeast(0.0)
                    val remFmt = if (kotlin.math.abs(remSessions - remSessions.toInt()) < 0.05) {
                        "${remSessions.toInt()}"
                    } else {
                        String.format(Locale.US, "%.1f", remSessions)
                    }

                    if (activeRem > 0) {
                        val halfNormalSec = (sessionMins * 60) / 2.0
                        val inFirstHalf = activeElapsed <= halfNormalSec
                        val actionLabel = if (inFirstHalf) "Relock (+0.5)" else "End"
                        val timeText = if (activeRem >= 60) "${(activeRem + 59) / 60}m" else "${activeRem}s"
                        showForegroundIndicator(
                            pkg = pkg,
                            appName = appName,
                            method = "mindfulPause",
                            remainingSec = activeRem,
                            timeText = timeText,
                            actionText = actionLabel,
                            primaryLabel = "متبقي $remFmt من $sessionsPerDay"
                        )
                        return
                    } else {
                        state.put("activeSessionTotalSec", 0)
                        state.put("activeSessionElapsedSec", 0)
                        state.put("activeSessionReserved", 0.0)
                        prefs.edit().putString("state_v3_$pkg", state.toString()).apply()
                        activeSessionPkg = null
                        hideForegroundIndicatorOnly()
                    }
                } else {
                    prefs.edit().putString("state_v3_$pkg", state.toString()).apply()
                }

                val passUntil = prefs.getLong("pass_until_$pkg", 0L)
                if (now <= passUntil) return

                val remainingSessions = (sessionsPerDay.toDouble() - usedSessions).coerceAtLeast(0.0)
                if (remainingSessions <= 0.0) {
                    hideForegroundIndicatorOnly()
                    if (now - lastOverlayShownAt >= 1500L) {
                        lastOverlayShownAt = now
                        launchOverlay(
                            mode = "blocked",
                            pkg = pkg,
                            appName = appName,
                            canExtend = false,
                            isFocusLock = false,
                            unlockText = "استُنفدت جلسات اليوم · تفتح غدًا"
                        )
                    }
                    return
                }

                if ((newlyEntered || activeRem <= 0) && now - lastOverlayShownAt >= 2000L) {
                    hideForegroundIndicatorOnly()
                    lastOverlayShownAt = now
                    val cost = if (remainingSessions < 1.0) remainingSessions else 1.0
                    launchOverlay(
                        mode = "pause",
                        pkg = pkg,
                        appName = appName,
                        canExtend = false,
                        isFocusLock = false,
                        pauseSeconds = pauseSecs,
                        sessionMinutes = sessionMins,
                        sessionsPerDay = sessionsPerDay,
                        sessionsUsed = usedSessions,
                        sessionCost = cost,
                        motivationalText = motivationalText
                    )
                }
            }
        }
    }

        // Single-owner pill visibility via FloatingPillController state machine.
    private fun showForegroundIndicator(
        pkg: String,
        appName: String,
        method: String,
        remainingSec: Int,
        timeText: String,
        actionText: String,
        primaryLabel: String
    ) {
        if (isFullscreenOverlayActive) return
        val controller = pillController
        if (controller != null && controller.showOrUpdate(
                pkg = pkg,
                method = method,
                timeText = timeText,
                actionText = actionText,
                reason = "monitor_tick:$method"
            )
        ) {
            showingIndicatorPkg = pkg
            cancelSessionNotification()
        } else {
            showingIndicatorPkg = pkg
            postOngoingIndicatorNotification(
                pkg = pkg,
                appName = appName,
                method = method,
                remainingSec = remainingSec,
                primaryLabel = primaryLabel
            )
        }
    }

    private fun hideForegroundIndicatorOnly(
        immediate: Boolean = false,
        reason: String = "monitor_hide"
    ) {
        if (immediate) {
            showingIndicatorPkg = null
            pillController?.hideImmediately(reason)
            cancelSessionNotification()
        } else {
            pillController?.scheduleHide(reason)
            if (pillController?.state == PillOverlayState.HIDDEN) {
                showingIndicatorPkg = null
                cancelSessionNotification()
            }
        }
    }

    private fun cancelSessionNotification() {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(SESSION_NOTIFICATION_ID)
        } catch (_: Exception) {
        }
    }

    private fun endActiveSession(pkg: String, goHome: Boolean) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        closeMindfulSessionInPrefs(prefs, pkg)
        activeSessionPkg = null
        hideForegroundIndicatorOnly(immediate = true, reason = "end_active_session:$pkg")
        if (goHome) {
            val homeIntent = Intent(Intent.ACTION_MAIN).apply {
                addCategory(Intent.CATEGORY_HOME)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            try {
                startActivity(homeIntent)
            } catch (_: Exception) {
            }
        }
    }

    private fun postOngoingIndicatorNotification(
        pkg: String,
        appName: String,
        method: String,
        remainingSec: Int,
        primaryLabel: String
    ) {
        val timeFormatted = if (remainingSec > 0) {
            val mins = remainingSec / 60
            val secs = remainingSec % 60
            String.format(Locale.US, "%02d:%02d", mins, secs)
        } else {
            ""
        }

        val body = buildString {
            if (timeFormatted.isNotEmpty()) append("$timeFormatted · ")
            append(primaryLabel)
        }

        val isAr = isArabicLocale()
        val builder = NotificationCompat.Builder(this, SESSION_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(if (isAr) "ميزان 360 · $appName" else "Mizan 360 · $appName")
            .setContentText(body.ifBlank { if (isAr) "الحد النشط" else "Active limit" })
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)

        if (method == "mindfulPause") {
            val endIntent = Intent(this, WellbeingMonitorService::class.java).apply {
                action = ACTION_END_SESSION
                putExtra(EXTRA_SESSION_PKG, pkg)
            }
            val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val endPi = PendingIntent.getService(this, 9208, endIntent, piFlags)
            builder.addAction(0, if (isAr) "إنهاء الجلسة" else "End session", endPi)
        }

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(SESSION_NOTIFICATION_ID, builder.build())
    }

    private fun showOneMinuteWarning(appName: String) {
        val isAr = isArabicLocale()
        val notif = NotificationCompat.Builder(this, WARN_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(if (isAr) "تبقّت دقيقة واحدة" else "1 minute left")
            .setContentText(
                if (isAr) {
                    "تبقّت دقيقة واحدة فقط لاستخدام «$appName» قبل بدء الحظر."
                } else {
                    "1 minute left for $appName before the block starts."
                }
            )
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(WARN_NOTIFICATION_ID, notif)
    }

    private fun isDayInArray(activeDaysArr: JSONArray?, weekday: Int): Boolean {
        if (activeDaysArr == null || activeDaysArr.length() == 0) return true
        for (i in 0 until activeDaysArr.length()) {
            if (activeDaysArr.optInt(i, -1) == weekday) return true
        }
        return false
    }

    private fun findActiveIntervalEndMs(
        intervalsArr: JSONArray?,
        activeDaysArr: JSONArray?
    ): Long {
        if (intervalsArr == null || intervalsArr.length() == 0) return 0L
        val cal = Calendar.getInstance()
        val todayDay = isoWeekday()
        val prevDay = if (todayDay == 1) 7 else todayDay - 1
        val currentMins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)

        for (i in 0 until intervalsArr.length()) {
            val obj = intervalsArr.optJSONObject(i) ?: continue
            val startMin = obj.optInt("startMinute", -1)
            val endMin = obj.optInt("endMinute", -1)
            if (startMin < 0 || startMin >= 1440 || endMin < 0 || endMin >= 1440 || startMin == endMin) {
                continue
            }
            val crossesMidnight = endMin < startMin
            val matchedToday = if (!crossesMidnight) {
                isDayInArray(activeDaysArr, todayDay) && currentMins in startMin until endMin
            } else {
                (currentMins >= startMin && isDayInArray(activeDaysArr, todayDay)) ||
                    (currentMins < endMin && isDayInArray(activeDaysArr, prevDay))
            }
            if (matchedToday) {
                val endCal = Calendar.getInstance().apply {
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                    if (crossesMidnight && currentMins >= startMin) {
                        add(Calendar.DAY_OF_YEAR, 1)
                    }
                    set(Calendar.HOUR_OF_DAY, endMin / 60)
                    set(Calendar.MINUTE, endMin % 60)
                }
                return endCal.timeInMillis
            }
        }
        return 0L
    }

    private fun launchOverlay(
        mode: String,
        pkg: String,
        appName: String,
        canExtend: Boolean,
        isFocusLock: Boolean,
        pauseSeconds: Int = 5,
        sessionMinutes: Int = 5,
        sessionsPerDay: Int = 10,
        sessionsUsed: Double = 0.0,
        sessionCost: Double = 1.0,
        unlockText: String = "تفتح غدًا",
        unlockAtMs: Long = 0L,
        motivationalText: String = ""
    ) {
        val intent = Intent(this, WellbeingOverlayActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
            putExtra(WellbeingOverlayActivity.EXTRA_MODE, mode)
            putExtra(WellbeingOverlayActivity.EXTRA_PACKAGE, pkg)
            putExtra(WellbeingOverlayActivity.EXTRA_APP_NAME, appName)
            putExtra(WellbeingOverlayActivity.EXTRA_CAN_EXTEND, canExtend)
            putExtra(WellbeingOverlayActivity.EXTRA_IS_FOCUS_LOCK, isFocusLock)
            putExtra(WellbeingOverlayActivity.EXTRA_PAUSE_SECONDS, pauseSeconds)
            putExtra(WellbeingOverlayActivity.EXTRA_SESSION_MINUTES, sessionMinutes)
            putExtra(WellbeingOverlayActivity.EXTRA_SESSIONS_PER_DAY, sessionsPerDay)
            putExtra(WellbeingOverlayActivity.EXTRA_SESSIONS_USED, sessionsUsed)
            putExtra(WellbeingOverlayActivity.EXTRA_SESSION_COST, sessionCost)
            putExtra(WellbeingOverlayActivity.EXTRA_UNLOCK_TEXT, unlockText)
            putExtra(WellbeingOverlayActivity.EXTRA_UNLOCK_AT_MS, unlockAtMs)
            putExtra(WellbeingOverlayActivity.EXTRA_MOTIVATIONAL_TEXT, motivationalText)
        }
        // Hide pill synchronously before starting full-screen overlay; WellbeingOverlayActivity.onResume()
        // transitions the state machine into BLOCKED_FULLSCREEN once actually visible (prevents stuck state
        // if Android blocks background startActivity and falls back to FSI notification).
        pillController?.hideImmediately("launch_overlay:$mode:$pkg")
        cancelSessionNotification()
        showingIndicatorPkg = null
        try {
            startActivity(intent)
        } catch (t: Throwable) {
            MizanPillLogger.w(this, "startActivity(WellbeingOverlayActivity) failed; falling back to FSI", t)
            val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val fullPi = PendingIntent.getActivity(this, 9209, intent, piFlags)
            val isAr = isArabicLocale()
            val fallbackTitle = if (mode == "pause") {
                if (isAr) "وقفة تأمل: $appName" else "Mindful pause: $appName"
            } else {
                if (isAr) "انتهى وقت $appName" else "Time limit reached: $appName"
            }
            val fallbackBody = unlockText.ifBlank {
                if (isAr) "تم تفعيل حد التطبيق" else "App limit active"
            }
            val fallbackNotif = NotificationCompat.Builder(this, WARN_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(fallbackTitle)
                .setContentText(fallbackBody)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setFullScreenIntent(fullPi, true)
                .setAutoCancel(true)
                .build()
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(BLOCK_NOTIFICATION_ID, fallbackNotif)
        }
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            try {
                nm.deleteNotificationChannel(LEGACY_STATUS_CHANNEL_ID)
            } catch (_: Exception) {
            }
            val silentBg = NotificationChannel(
                CHANNEL_ID,
                "Background Sync",
                NotificationManager.IMPORTANCE_MIN
            ).apply {
                setSound(null, null)
                enableVibration(false)
                enableLights(false)
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_SECRET
            }
            val warn = NotificationChannel(
                WARN_CHANNEL_ID,
                "تنبيهات حدود التطبيقات",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "تنبيه عند اقتراب انتهاء حد التطبيق أو تفعيله"
            }
            val session = NotificationChannel(
                SESSION_CHANNEL_ID,
                "مؤقت حدود التطبيقات",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "مؤقت ومؤشر الحد النشط عند تعذّر عرض الفقاعة العائمة"
                setShowBadge(false)
            }
            nm.createNotificationChannel(silentBg)
            nm.createNotificationChannel(warn)
            nm.createNotificationChannel(session)
        }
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

    private fun buildNotification(): Notification {
        val isAr = isArabicLocale()
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val contentPi = PendingIntent.getActivity(this, NOTIFICATION_ID, launchIntent, piFlags)
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(if (isAr) "ميزان 360" else "Mizan 360")
            .setContentText(if (isAr) "حماية حدود التطبيقات نشطة" else "App limits protection is active")
            .setContentIntent(contentPi)
            .setOngoing(true)
            .setSilent(true)
            .setShowWhen(false)
            .setVisibility(NotificationCompat.VISIBILITY_SECRET)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .build()
    }
}
