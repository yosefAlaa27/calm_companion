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
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.Process
import androidx.core.app.NotificationCompat
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

class WellbeingMonitorService : Service() {
    companion object {
        const val CHANNEL_ID = "mizan_wellbeing_monitor"
        const val NOTIFICATION_ID = 9201
        const val PREFS_NAME = "mizan_native_wellbeing"
        private const val POLL_INTERVAL_MS = 1500L

        fun hasAnyActiveRules(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            for ((key, value) in prefs.all) {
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
            try {
                context.stopService(Intent(context, WellbeingMonitorService::class.java))
            } catch (_: Exception) {
            }
        }

        fun todayKey(): String =
            SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
    }

    private val handler = Handler(Looper.getMainLooper())
    private var isScreenInteractive = true
    private var lastForegroundPkg: String? = null
    private var lastOverlayShownAt = 0L

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    isScreenInteractive = false
                    handler.removeCallbacks(pollRunnable)
                }
                Intent.ACTION_SCREEN_ON, Intent.ACTION_USER_PRESENT -> {
                    isScreenInteractive = true
                    scheduleNextPoll(300L)
                }
            }
        }
    }

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!isScreenInteractive) return
            try {
                checkForegroundApp()
            } catch (_: Exception) {
            }
            scheduleNextPoll(POLL_INTERVAL_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
        isScreenInteractive = pm?.isInteractive ?: true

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
        if (!hasAnyActiveRules(this)) {
            stopSelf()
            return START_NOT_STICKY
        }

        createNotificationChannel()
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIFICATION_ID, notification)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }

        if (isScreenInteractive) {
            scheduleNextPoll(500L)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(pollRunnable)
        try {
            unregisterReceiver(screenReceiver)
        } catch (_: Exception) {
        }
        super.onDestroy()
    }

    private fun scheduleNextPoll(delayMs: Long) {
        handler.removeCallbacks(pollRunnable)
        if (isScreenInteractive) {
            handler.postDelayed(pollRunnable, delayMs)
        }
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

    private fun getForegroundPackage(): String? {
        if (!hasUsageAccess()) return null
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

    private fun getTodayUsageMinutes(pkg: String): Int {
        if (!hasUsageAccess()) return 0
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val start = cal.timeInMillis
        val now = System.currentTimeMillis()
        val stats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, start, now)
            ?: return 0
        var totalMs = 0L
        for (s in stats) {
            if (s.packageName == pkg) {
                totalMs += s.totalTimeInForeground
            }
        }
        return (totalMs / 60_000L).toInt()
    }

    private fun checkForegroundApp() {
        val pkg = getForegroundPackage() ?: return
        if (pkg == packageName) {
            lastForegroundPkg = pkg
            return
        }

        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val limitMins = prefs.getInt("limit_$pkg", 0)
        val isFocusLocked = prefs.getBoolean("lock_$pkg", false)
        val pauseEnabled = prefs.getBoolean("pause_$pkg", false)

        if (limitMins <= 0 && !isFocusLocked && !pauseEnabled) {
            lastForegroundPkg = pkg
            return
        }

        val now = System.currentTimeMillis()
        if (now - lastOverlayShownAt < 2000L) {
            return
        }

        val appName = prefs.getString("name_$pkg", null) ?: pkg
        val today = todayKey()
        val extUsedToday = prefs.getString("ext_used_$pkg", null) == today
        val allowExtension = prefs.getBoolean("ext_allow_$pkg", true)

        if (isFocusLocked) {
            lastOverlayShownAt = now
            launchOverlay(
                mode = "blocked",
                pkg = pkg,
                appName = appName,
                canExtend = false,
                isFocusLock = true
            )
            lastForegroundPkg = pkg
            return
        }

        if (limitMins > 0) {
            val usedMins = getTodayUsageMinutes(pkg)
            val effectiveLimit = limitMins + if (extUsedToday) 5 else 0
            if (usedMins >= effectiveLimit) {
                lastOverlayShownAt = now
                launchOverlay(
                    mode = "blocked",
                    pkg = pkg,
                    appName = appName,
                    canExtend = allowExtension && !extUsedToday,
                    isFocusLock = false
                )
                lastForegroundPkg = pkg
                return
            }
        }

        // Mindful pause only when newly entering the app and not recently granted a pass
        val passUntil = prefs.getLong("pass_until_$pkg", 0L)
        if (pauseEnabled && pkg != lastForegroundPkg && now > passUntil) {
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

    private fun launchOverlay(
        mode: String,
        pkg: String,
        appName: String,
        canExtend: Boolean,
        isFocusLock: Boolean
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
        }
        try {
            startActivity(intent)
        } catch (_: Exception) {
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "مراقبة الرفاهية الرقمية",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "إشعار مستمر لتطبيق حدود الاستخدام اليومية"
                setShowBadge(false)
            }
            nm.createNotificationChannel(channel)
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
