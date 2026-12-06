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
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

class WellbeingMonitorService : Service() {
    companion object {
        const val CHANNEL_ID = "mizan_wellbeing_monitor"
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
        const val EXTRA_SESSION_PKG = "sessionPackage"

        private const val POLL_INTERVAL_MS = 500L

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
    private var isScreenInteractive = true
    private var lastForegroundPkg: String? = null
    private var lastTickMs: Long = 0L
    private var lastOverlayShownAt = 0L
    private var activeSessionPkg: String? = null

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    isScreenInteractive = false
                    lastTickMs = 0L
                    handler.removeCallbacks(pollRunnable)
                    pauseActiveSessionIndicator()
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
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_END_SESSION) {
            val sessionPkg = intent.getStringExtra(EXTRA_SESSION_PKG) ?: activeSessionPkg
            if (!sessionPkg.isNullOrEmpty()) {
                endActiveSession(sessionPkg)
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
        handler.removeCallbacks(pollRunnable)
        FloatingSessionBubbleService.hide(this)
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(SESSION_NOTIFICATION_ID)
        } catch (_: Exception) {
        }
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

    private fun getForegroundPackage(overridePkg: String?): String? {
        if (!overridePkg.isNullOrEmpty()) return overridePkg
        if (!hasUsageAccess()) return lastForegroundPkg
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val now = System.currentTimeMillis()
        val events = usm.queryEvents(now - 10_000L, now)
        val event = UsageEvents.Event()
        var latestPkg: String? = null
        var latestTs = 0L
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val isResumed = event.eventType == UsageEvents.Event.ACTIVITY_RESUMED ||
                @Suppress("DEPRECATION")
                (event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND)
            if (isResumed && event.timeStamp >= latestTs) {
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
            if (event.packageName != pkg) continue
            val ts = event.timeStamp.coerceIn(start, now)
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

    private fun isoWeekday(): Int {
        return when (Calendar.getInstance().get(Calendar.DAY_OF_WEEK)) {
            Calendar.MONDAY -> 1
            Calendar.TUESDAY -> 2
            Calendar.WEDNESDAY -> 3
            Calendar.THURSDAY -> 4
            Calendar.FRIDAY -> 5
            Calendar.SATURDAY -> 6
            Calendar.SUNDAY -> 7
            else -> 1
        }
    }

    private fun nextHourTimestampMs(): Long {
        return Calendar.getInstance().apply {
            add(Calendar.HOUR_OF_DAY, 1)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
    }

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

        val pkg = getForegroundPackage(overridePkg) ?: return
        val prevPkg = lastForegroundPkg
        if (prevPkg != null && prevPkg != pkg && prevPkg != packageName) {
            recordLeftForeground(prevPkg, now)
        }

        val launcherPkg = defaultLauncherPackage()
        if (pkg == packageName || pkg == "com.android.systemui" || pkg == launcherPkg) {
            if (activeSessionPkg != null && pkg != activeSessionPkg) {
                pauseActiveSessionIndicator()
            }
            lastForegroundPkg = pkg
            return
        }

        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val isFocusLocked = prefs.getBoolean("lock_$pkg", false)
        val appName = resolveAppName(prefs, pkg)

        if (isFocusLocked) {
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

        // Legacy fallback keys if any remain
        val limitMins = prefs.getInt("limit_$pkg", 0)
        val pauseEnabled = prefs.getBoolean("pause_$pkg", false)
        if (limitMins <= 0 && !pauseEnabled) {
            if (activeSessionPkg == pkg) {
                clearSessionIndicators()
            }
            lastForegroundPkg = pkg
            return
        }

        if (now - lastOverlayShownAt < 2000L) {
            return
        }

        val today = todayKey()
        val extUsedToday = prefs.getString("ext_used_$pkg", null) == today
        val allowExtension = prefs.getBoolean("ext_allow_$pkg", true)

        if (limitMins > 0) {
            val usedMins = getUsageSecondsInPeriod(pkg, "day") / 60
            val effectiveLimit = limitMins + if (extUsedToday) 5 else 0
            if (usedMins >= effectiveLimit) {
                lastOverlayShownAt = now
                launchOverlay(
                    mode = "blocked",
                    pkg = pkg,
                    appName = appName,
                    canExtend = allowExtension && !extUsedToday,
                    isFocusLock = false,
                    unlockText = "تفتح غدًا"
                )
                lastForegroundPkg = pkg
                return
            }
        }

        val passUntil = prefs.getLong("pass_until_$pkg", 0L)
        if (pauseEnabled && pkg != prevPkg && now > passUntil) {
            lastOverlayShownAt = now
            launchOverlay(
                mode = "pause",
                pkg = pkg,
                appName = appName,
                canExtend = false,
                isFocusLock = false
            )
        }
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
        val raw = prefs.getString("state_v3_$pkg", null) ?: return
        val obj = try {
            JSONObject(raw)
        } catch (_: Exception) {
            return
        }
        obj.put("lastLeftForegroundMs", now)
        if (obj.optInt("activeSessionRemainingSec", 0) > 0) {
            obj.put("lastLeftSessionMs", now)
            pauseActiveSessionIndicator()
        }
        prefs.edit().putString("state_v3_$pkg", obj.toString()).apply()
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
            if (activeSessionPkg == pkg) clearSessionIndicators()
            return
        }

        val activeDaysArr: JSONArray? = rule.optJSONArray("activeDays")
        if (activeDaysArr != null && activeDaysArr.length() > 0) {
            val todayDay = isoWeekday()
            var dayActive = false
            for (i in 0 until activeDaysArr.length()) {
                if (activeDaysArr.optInt(i, -1) == todayDay) {
                    dayActive = true
                    break
                }
            }
            if (!dayActive) {
                if (activeSessionPkg == pkg) clearSessionIndicators()
                return
            }
        }

        val method = rule.optString("method", "useLimit")
        val stateRaw = prefs.getString("state_v3_$pkg", null)
        val state = try {
            if (stateRaw != null) JSONObject(stateRaw) else JSONObject()
        } catch (_: Exception) {
            JSONObject()
        }

        val newlyEntered = pkg != prevPkg
        when (method) {
            "useLimit" -> {
                if (activeSessionPkg == pkg) clearSessionIndicators()
                val period = rule.optString("period", "day")
                val pKey = if (period == "hour") "hour:${hourKey()}" else "day:${todayKey()}"
                if (state.optString("periodKey", "") != pKey) {
                    state.put("periodKey", pKey)
                    state.put("usedSecondsInPeriod", getUsageSecondsInPeriod(pkg, period))
                    state.put("warn60Sent", false)
                }
                val tracked = state.optInt("usedSecondsInPeriod", 0) + elapsedSec
                val osUsage = getUsageSecondsInPeriod(pkg, period)
                val usedSecs = maxOf(tracked, osUsage)
                state.put("usedSecondsInPeriod", usedSecs)

                val allowedSecs = rule.optInt("allowedMinutes", 30).coerceAtLeast(1) * 60
                val remainingSecs = allowedSecs - usedSecs

                if (remainingSecs in 1..60 && !state.optBoolean("warn60Sent", false)) {
                    state.put("warn60Sent", true)
                    showOneMinuteWarning(appName)
                }
                prefs.edit().putString("state_v3_$pkg", state.toString()).apply()

                if (remainingSecs <= 0 && now - lastOverlayShownAt >= 1500L) {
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
                        unlockAtMs = unlockAt
                    )
                }
            }

            "launchCount" -> {
                if (activeSessionPkg == pkg) clearSessionIndicators()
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
                prefs.edit().putString("state_v3_$pkg", state.toString()).apply()

                val allowedLaunches = rule.optInt("allowedLaunches", 5).coerceAtLeast(1)
                if (launches > allowedLaunches && now - lastOverlayShownAt >= 1500L) {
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
                        unlockAtMs = unlockAt
                    )
                }
            }

            "waitTimer" -> {
                if (activeSessionPkg == pkg) clearSessionIndicators()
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

                if (phase == "waitWindow" && now < waitUntil && now - lastOverlayShownAt >= 1500L) {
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
            }

            "mindfulPause" -> {
                val today = todayKey()
                if (state.optString("sessionDateKey", "") != today) {
                    state.put("sessionDateKey", today)
                    state.put("sessionsUsedToday", 0.0)
                    state.put("activeSessionRemainingSec", 0)
                    state.put("activeSessionTotalSec", 0)
                    state.put("activeSessionElapsedSec", 0)
                }

                val pauseSecs = rule.optInt("pauseSeconds", 5).coerceAtLeast(1)
                val sessionMins = rule.optInt("sessionMinutes", 10).coerceAtLeast(1)
                val sessionsPerDay = rule.optInt("sessionsPerDay", 10).coerceAtLeast(1)
                val usedSessions = state.optDouble("sessionsUsedToday", 0.0)
                var activeRem = state.optInt("activeSessionRemainingSec", 0)

                if (activeRem > 0) {
                    activeSessionPkg = pkg
                    activeRem = (activeRem - elapsedSec).coerceAtLeast(0)
                    val activeElapsed = state.optInt("activeSessionElapsedSec", 0) + elapsedSec
                    state.put("activeSessionRemainingSec", activeRem)
                    state.put("activeSessionElapsedSec", activeElapsed)
                    prefs.edit().putString("state_v3_$pkg", state.toString()).apply()

                    val usedInt = usedSessions.toInt().coerceAtMost(sessionsPerDay)
                    if (activeRem > 0) {
                        updateActiveSessionIndicator(
                            pkg = pkg,
                            appName = appName,
                            remainingSec = activeRem,
                            sessionsLabel = "$usedInt/$sessionsPerDay"
                        )
                        return
                    } else {
                        clearSessionIndicators()
                    }
                }

                prefs.edit().putString("state_v3_$pkg", state.toString()).apply()

                val passUntil = prefs.getLong("pass_until_$pkg", 0L)
                if (now <= passUntil) return

                if (usedSessions >= sessionsPerDay.toDouble()) {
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
                    lastOverlayShownAt = now
                    launchOverlay(
                        mode = "pause",
                        pkg = pkg,
                        appName = appName,
                        canExtend = false,
                        isFocusLock = false,
                        pauseSeconds = pauseSecs,
                        sessionMinutes = sessionMins,
                        sessionsPerDay = sessionsPerDay,
                        sessionsUsed = usedSessions.toInt()
                    )
                }
            }
        }
    }

    private fun updateActiveSessionIndicator(
        pkg: String,
        appName: String,
        remainingSec: Int,
        sessionsLabel: String
    ) {
        if (Settings.canDrawOverlays(this)) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(SESSION_NOTIFICATION_ID)
            FloatingSessionBubbleService.show(
                context = this,
                packageName = pkg,
                remainingSec = remainingSec,
                remainingSessions = sessionsLabel
            )
        } else {
            FloatingSessionBubbleService.hide(this)
            postOngoingSessionNotification(
                pkg = pkg,
                appName = appName,
                remainingSec = remainingSec,
                sessionsLabel = sessionsLabel,
                paused = false
            )
        }
    }

    private fun pauseActiveSessionIndicator() {
        FloatingSessionBubbleService.hide(this)
        val pkg = activeSessionPkg ?: return
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString("state_v3_$pkg", null) ?: return
        val obj = try {
            JSONObject(raw)
        } catch (_: Exception) {
            return
        }
        val rem = obj.optInt("activeSessionRemainingSec", 0)
        if (rem <= 0) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(SESSION_NOTIFICATION_ID)
            return
        }
        if (!Settings.canDrawOverlays(this)) {
            val appName = resolveAppName(prefs, pkg)
            val used = obj.optDouble("sessionsUsedToday", 0.0).toInt()
            postOngoingSessionNotification(
                pkg = pkg,
                appName = appName,
                remainingSec = rem,
                sessionsLabel = "$used",
                paused = true
            )
        }
    }

    private fun clearSessionIndicators() {
        activeSessionPkg = null
        FloatingSessionBubbleService.hide(this)
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.cancel(SESSION_NOTIFICATION_ID)
        } catch (_: Exception) {
        }
    }

    private fun endActiveSession(pkg: String) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString("state_v3_$pkg", null)
        if (raw != null) {
            try {
                val obj = JSONObject(raw)
                obj.put("activeSessionRemainingSec", 0)
                obj.put("activeSessionElapsedSec", 0)
                prefs.edit().putString("state_v3_$pkg", obj.toString()).apply()
            } catch (_: Exception) {
            }
        }
        clearSessionIndicators()
        val homeIntent = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_HOME)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK
        }
        try {
            startActivity(homeIntent)
        } catch (_: Exception) {
        }
    }

    private fun postOngoingSessionNotification(
        pkg: String,
        appName: String,
        remainingSec: Int,
        sessionsLabel: String,
        paused: Boolean
    ) {
        val mins = remainingSec / 60
        val secs = remainingSec % 60
        val timeFormatted = String.format(Locale.US, "%02d:%02d", mins, secs)

        val endIntent = Intent(this, WellbeingMonitorService::class.java).apply {
            action = ACTION_END_SESSION
            putExtra(EXTRA_SESSION_PKG, pkg)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val endPi = PendingIntent.getService(this, 9208, endIntent, piFlags)

        val body = if (paused) {
            "متوقف مؤقتًا ($timeFormatted متبقي)"
        } else {
            "متبقي $timeFormatted · جلسات اليوم: $sessionsLabel"
        }

        val notif = NotificationCompat.Builder(this, SESSION_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("جلسة $appName")
            .setContentText(body)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .addAction(0, "إنهاء الجلسة", endPi)
            .build()

        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(SESSION_NOTIFICATION_ID, notif)
    }

    private fun showOneMinuteWarning(appName: String) {
        val notif = NotificationCompat.Builder(this, WARN_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("تبقّت دقيقة واحدة")
            .setContentText("تبقّت دقيقة واحدة فقط لاستخدام «$appName» اليوم.")
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(WARN_NOTIFICATION_ID, notif)
    }

    private fun launchOverlay(
        mode: String,
        pkg: String,
        appName: String,
        canExtend: Boolean,
        isFocusLock: Boolean,
        pauseSeconds: Int = 5,
        sessionMinutes: Int = 10,
        sessionsPerDay: Int = 10,
        sessionsUsed: Int = 0,
        unlockText: String = "تفتح غدًا",
        unlockAtMs: Long = 0L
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
            putExtra(WellbeingOverlayActivity.EXTRA_UNLOCK_TEXT, unlockText)
            putExtra(WellbeingOverlayActivity.EXTRA_UNLOCK_AT_MS, unlockAtMs)
        }
        try {
            startActivity(intent)
        } catch (_: Exception) {
            val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
            val fullPi = PendingIntent.getActivity(this, 9209, intent, piFlags)
            val fallbackNotif = NotificationCompat.Builder(this, WARN_CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(if (mode == "pause") "وقفة تأمل: $appName" else "انتهى وقت $appName")
                .setContentText(unlockText)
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
            val monitor = NotificationChannel(
                CHANNEL_ID,
                "مراقبة الرفاهية الرقمية",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "إشعار مستمر لتطبيق حدود الاستخدام اليومية"
                setShowBadge(false)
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
                "مؤقت جلسة الاستخدام",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "مؤقت الجلسة النشطة عند تعذّر عرض الفقاعة العائمة"
                setShowBadge(false)
            }
            nm.createNotificationChannel(monitor)
            nm.createNotificationChannel(warn)
            nm.createNotificationChannel(session)
        }
    }

    private fun buildNotification(): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val pi = PendingIntent.getActivity(this, 9201, launchIntent, piFlags)

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("ميزان ٣٦٠ • الرفاهية الرقمية")
            .setContentText("مراقبة حدود التطبيقات مفعّلة")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(pi)
            .build()
    }
}
