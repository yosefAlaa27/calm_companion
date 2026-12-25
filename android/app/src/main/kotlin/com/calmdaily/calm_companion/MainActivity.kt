package com.calmdaily.calm_companion

import android.app.Activity
import android.app.AppOpsManager
import android.app.NotificationManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Calendar
import java.util.TimeZone
import java.util.concurrent.ConcurrentHashMap

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.calmdaily.mizan/wellbeing"
        private const val FOCUS_CHANNEL = "com.calmdaily.mizan/focus"
        private const val LAUNCHER_ICON_CHANNEL = "com.calmdaily.mizan/launcher_icon"
        private const val ALARMS_CHANNEL = "com.calmdaily.mizan/alarms"
        private const val WAKE_ALARMS_CHANNEL = "com.calmdaily.mizan/wake_alarms"
        private const val REQUEST_CODE_RINGTONE_PICKER = 9501
        private const val PREFS_NAME = "mizan_native_wellbeing"

        private val ICON_ALIASES = mapOf(
            "mizan" to "com.calmdaily.calm_companion.MainActivityAliasMizan",
            "blue" to "com.calmdaily.calm_companion.MainActivityAliasBlue",
            "indigo" to "com.calmdaily.calm_companion.MainActivityAliasIndigo",
            "teal" to "com.calmdaily.calm_companion.MainActivityAliasTeal",
            "orange" to "com.calmdaily.calm_companion.MainActivityAliasOrange",
            "red" to "com.calmdaily.calm_companion.MainActivityAliasRed",
            "silverGray" to "com.calmdaily.calm_companion.MainActivityAliasSilverGray",
            "brown" to "com.calmdaily.calm_companion.MainActivityAliasBrown",
            "auroraViolet" to "com.calmdaily.calm_companion.MainActivityAliasAuroraViolet",
            "sunsetCoral" to "com.calmdaily.calm_companion.MainActivityAliasSunsetCoral",
            "oceanCyan" to "com.calmdaily.calm_companion.MainActivityAliasOceanCyan",
            "royalGold" to "com.calmdaily.calm_companion.MainActivityAliasRoyalGold",
            "midnightObsidian" to "com.calmdaily.calm_companion.MainActivityAliasMidnightObsidian",
            "deepCosmos" to "com.calmdaily.calm_companion.MainActivityAliasDeepCosmos",
            "crimsonNight" to "com.calmdaily.calm_companion.MainActivityAliasCrimsonNight",
            "berryMagenta" to "com.calmdaily.calm_companion.MainActivityAliasBerryMagenta"
        )
    }

    private var pendingRingtoneResult: MethodChannel.Result? = null
    private var wakeAlarmsChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingWakeAlarmIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingWakeAlarmIntent(intent)
    }

    private fun handleIncomingWakeAlarmIntent(incoming: Intent?) {
        val isRingAction = incoming?.action == WakeAlarmService.ACTION_OPEN_WAKE_RING
        val activeMap = WakeAlarmService.getActiveRingingAlarm(this)
        if (!isRingAction && activeMap == null) return

        applyWakeLockScreenFlags(true)
        val alarmJson = incoming?.getStringExtra(WakeAlarmService.EXTRA_ALARM_JSON)
            ?: (activeMap?.get("alarmJson") as? String)
            ?: return
        val notifId = incoming?.getIntExtra(
            WakeAlarmService.EXTRA_NOTIF_ID,
            (activeMap?.get("notifId") as? Int) ?: WakeAlarmService.NOTIFICATION_ID_BASE
        ) ?: ((activeMap?.get("notifId") as? Int) ?: WakeAlarmService.NOTIFICATION_ID_BASE)

        WakeAlarmService.saveActiveRingingAlarm(this, alarmJson, notifId)
        try {
            wakeAlarmsChannel?.invokeMethod(
                "onWakeAlarmRing",
                mapOf(
                    "alarmJson" to alarmJson,
                    "notifId" to notifId
                )
            )
        } catch (_: Exception) {
        }
    }

    private fun applyWakeLockScreenFlags(enable: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            try {
                setShowWhenLocked(enable)
                setTurnScreenOn(enable)
            } catch (_: Exception) {
            }
        }
        if (enable) {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON
            )
        } else {
            @Suppress("DEPRECATION")
            window.clearFlags(
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_ALLOW_LOCK_WHILE_SCREEN_ON
            )
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        HabitAlarmService.migrateAlarmChannels(this)
        WellbeingMonitorService.cleanupRemovedNotifications(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLocalTimezone" -> {
                        result.success(TimeZone.getDefault().id)
                    }
                    "hasUsagePermission" -> {
                        result.success(hasUsageStatsPermission())
                    }
                    "requestUsagePermission" -> {
                        openUsageAccessSettings()
                        result.success(true)
                    }
                    "hasOverlayPermission" -> {
                        result.success(Settings.canDrawOverlays(this))
                    }
                    "requestOverlayPermission" -> {
                        openOverlaySettings()
                        result.success(true)
                    }
                    "hasFullScreenIntentPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                            result.success(nm.canUseFullScreenIntent())
                        } else {
                            result.success(true)
                        }
                    }
                    "requestFullScreenIntentPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                        }
                        result.success(true)
                    }
                    "isIgnoringBatteryOptimizations" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        val intent = Intent(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:$packageName")
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    "openAppInfoSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName")
                        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                        startActivity(intent)
                        result.success(true)
                    }
                    "hasAccessibilityPermission" -> {
                        result.success(isAccessibilityServiceEnabled())
                    }
                    "requestAccessibilityPermission" -> {
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    "setAppRule" -> {
                        val pkg = call.argument<String>("packageName")?.trim()
                        if (pkg.isNullOrEmpty()) {
                            result.error("INVALID_ARGUMENT", "packageName required", null)
                            return@setMethodCallHandler
                        }
                        val resetState = call.argument<Boolean>("resetState") ?: true
                        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        val rawRuleJson = call.argument<String>("ruleJson")?.trim()
                        val json = if (!rawRuleJson.isNullOrEmpty()) {
                            try {
                                org.json.JSONObject(rawRuleJson).toString()
                            } catch (_: Exception) {
                                mapToOrgJsonObject(call.arguments as? Map<*, *>).toString()
                            }
                        } else {
                            mapToOrgJsonObject(call.arguments as? Map<*, *>).toString()
                        }
                        val ed = prefs.edit().putString("rule_v3_$pkg", json)
                        val appName = call.argument<String>("appName")
                        if (!appName.isNullOrBlank()) {
                            ed.putString("name_$pkg", appName)
                        }
                        val ruleGroupId = try {
                            org.json.JSONObject(json).optString("groupId", "")
                        } catch (_: Exception) {
                            ""
                        }
                        if (ruleGroupId.isNotEmpty()) {
                            // Always scrub legacy standalone keys for grouped items even on startup sync.
                            ed.remove("limit_$pkg")
                            ed.remove("pause_$pkg")
                            ed.remove("lock_$pkg")
                        }
                        if (resetState) {
                            val today = WellbeingMonitorService.todayKey()
                            val hour = WellbeingMonitorService.hourKey()
                            ed.remove("state_v3_$pkg")
                            ed.remove("pass_until_$pkg")
                            ed.remove("dismiss_cooldown_until_$pkg")
                            ed.remove("limit_$pkg")
                            ed.remove("pause_$pkg")
                            ed.remove("lock_$pkg")
                            ed.remove("local_used_${today}_$pkg")
                            ed.remove("local_used_${hour}_$pkg")
                            if (pkg.startsWith("web:")) {
                                val domain = pkg.removePrefix("web:")
                                ed.remove("web_used_${today}_$domain")
                                ed.remove("web_used_${hour}_$domain")
                                if (ruleGroupId.isNotEmpty()) {
                                    ed.remove("web_used_${today}_grp_$ruleGroupId")
                                    ed.remove("web_used_${hour}_grp_$ruleGroupId")
                                    ed.remove("state_v3_group_$ruleGroupId")
                                }
                            }
                        }
                        ed.apply()
                        if (resetState) {
                            MizanAccessibilityService.onRuleUpdated(pkg)
                        }
                        WellbeingMonitorService.startIfNeeded(this)
                        result.success(true)
                    }
                    "deleteAppRule" -> {
                        val pkg = call.argument<String>("packageName")?.trim()
                        if (!pkg.isNullOrEmpty()) {
                            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                            val prevRaw = prefs.getString("rule_v3_$pkg", null)
                            val prevGroupId = if (!prevRaw.isNullOrBlank()) {
                                try {
                                    org.json.JSONObject(prevRaw).optString("groupId", "")
                                } catch (_: Exception) {
                                    ""
                                }
                            } else {
                                ""
                            }
                            val today = WellbeingMonitorService.todayKey()
                            val hour = WellbeingMonitorService.hourKey()
                            val ed = prefs.edit()
                                .remove("rule_v3_$pkg")
                                .remove("state_v3_$pkg")
                                .remove("pass_until_$pkg")
                                .remove("dismiss_cooldown_until_$pkg")
                                .remove("limit_$pkg")
                                .remove("pause_$pkg")
                                .remove("lock_$pkg")
                                .remove("local_used_${today}_$pkg")
                                .remove("local_used_${hour}_$pkg")
                            if (pkg.startsWith("web:")) {
                                val domain = pkg.removePrefix("web:")
                                ed.remove("web_used_${today}_$domain")
                                ed.remove("web_used_${hour}_$domain")
                            }
                            if (prevGroupId.isNotEmpty()) {
                                // Only wipe shared group counters if no other rule remains in that group.
                                val otherMemberExists = prefs.all.entries.any { (k, v) ->
                                    k.startsWith("rule_v3_") &&
                                        k != "rule_v3_$pkg" &&
                                        v is String &&
                                        try {
                                            org.json.JSONObject(v).optString("groupId", "") == prevGroupId
                                        } catch (_: Exception) {
                                            false
                                        }
                                }
                                if (!otherMemberExists) {
                                    ed.remove("state_v3_group_$prevGroupId")
                                    ed.remove("local_used_${today}_grp_$prevGroupId")
                                    ed.remove("local_used_${hour}_grp_$prevGroupId")
                                    ed.remove("web_used_${today}_grp_$prevGroupId")
                                    ed.remove("web_used_${hour}_grp_$prevGroupId")
                                }
                            }
                            ed.commit()
                            MizanAccessibilityService.onRuleUpdated(pkg)
                            WellbeingMonitorService.startIfNeeded(this)
                        }
                        result.success(true)
                    }
                    "syncActiveRuleKeys" -> {
                        val activeList = call.argument<List<*>>("activeKeys")
                        val activeSet = activeList?.mapNotNull { it?.toString()?.trim() }?.toSet() ?: emptySet()
                        val legacyLimits = call.argument<List<*>>("legacyLimitKeys")
                            ?.mapNotNull { it?.toString()?.trim() }?.toSet() ?: emptySet()
                        val legacyLocks = call.argument<List<*>>("legacyLockKeys")
                            ?.mapNotNull { it?.toString()?.trim() }?.toSet() ?: emptySet()
                        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        val ed = prefs.edit()
                        var changed = false
                        val removedTargets = mutableListOf<String>()
                        for (k in prefs.all.keys) {
                            when {
                                k.startsWith("rule_v3_") -> {
                                    val pkg = k.removePrefix("rule_v3_")
                                    if (!activeSet.contains(pkg)) {
                                        ed.remove(k)
                                        ed.remove("state_v3_$pkg")
                                        ed.remove("pass_until_$pkg")
                                        removedTargets.add(pkg)
                                        changed = true
                                    }
                                }
                                k.startsWith("limit_") -> {
                                    val pkg = k.removePrefix("limit_")
                                    if (!legacyLimits.contains(pkg)) {
                                        ed.remove(k)
                                        ed.remove("pause_$pkg")
                                        changed = true
                                    }
                                }
                                k.startsWith("lock_") -> {
                                    val pkg = k.removePrefix("lock_")
                                    if (!legacyLocks.contains(pkg)) {
                                        ed.remove(k)
                                        changed = true
                                    }
                                }
                            }
                        }
                        if (changed) {
                            ed.commit()
                            for (pkg in removedTargets) {
                                MizanAccessibilityService.onRuleUpdated(pkg)
                            }
                        }
                        result.success(true)
                    }
                    "clearAllWellbeingRules" -> {
                        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        val ed = prefs.edit()
                        for (k in prefs.all.keys) {
                            if (k.startsWith("rule_v3_") ||
                                k.startsWith("state_v3_") ||
                                k.startsWith("limit_") ||
                                k.startsWith("lock_") ||
                                k.startsWith("pause_") ||
                                k.startsWith("pass_until_") ||
                                k.startsWith("dismiss_cooldown_") ||
                                k.startsWith("local_used_") ||
                                k.startsWith("web_used_") ||
                                k.startsWith("block_attempts_") ||
                                k.startsWith("name_") ||
                                k.startsWith("ext_allow_") ||
                                k == WellbeingMonitorService.KEY_STRICT_END_MS ||
                                k == WellbeingMonitorService.KEY_STRICT_TARGETS
                            ) {
                                ed.remove(k)
                            }
                        }
                        ed.commit()
                        MizanAccessibilityService.onAllRulesCleared()
                        WellbeingMonitorService.stop(this)
                        result.success(true)
                    }
                    "getInstalledApps" -> {
                        result.success(queryInstalledLaunchableApps())
                    }
                    "getUsageStats" -> {
                        val range = call.argument<String>("range") ?: "day"
                        val offset = call.argument<Int>("offset") ?: 0
                        val firstWeekday = call.argument<Int>("firstWeekday")
                        result.success(queryUsageStatsForRange(range, offset, firstWeekday))
                    }
                    "getUsageEvents" -> {
                        val range = call.argument<String>("range") ?: "day"
                        val offset = call.argument<Int>("offset") ?: 0
                        val firstWeekday = call.argument<Int>("firstWeekday")
                        result.success(queryUsageEventsForRange(range, offset, firstWeekday))
                    }
                    "getWebsiteUsageToday" -> {
                        result.success(queryWebsiteUsageToday())
                    }
                    "getForegroundApp" -> {
                        result.success(getCurrentForegroundPackage())
                    }
                    "updateHomeWidget" -> {
                        MizanWidgetProvider.updateAllWidgets(this)
                        result.success(true)
                    }
                    "consumePendingWidgetToggles" -> {
                        result.success(MizanWidgetProvider.consumePendingToggles(this))
                    }
                    "setAppLimit" -> {
                        val pkg = call.argument<String>("packageName")?.trim()
                        val mins = call.argument<Int>("limitMinutes") ?: 0
                        if (pkg.isNullOrEmpty() || mins < 0) {
                            result.error(
                                "INVALID_ARGUMENT",
                                "packageName must be non-empty and limitMinutes must be >= 0",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        val appName = call.argument<String>("appName")
                        val mindfulPause = call.argument<Boolean>("mindfulPause") ?: false
                        val allowExtension = call.argument<Boolean>("allowExtension") ?: true
                        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        val ed = prefs.edit()
                        if (appName != null) {
                            ed.putString("name_$pkg", appName)
                        }
                        if (mins == 0) {
                            ed.remove("limit_$pkg")
                        } else {
                            ed.putInt("limit_$pkg", mins)
                        }
                        ed.putBoolean("pause_$pkg", mindfulPause)
                        ed.putBoolean("ext_allow_$pkg", allowExtension)
                        ed.apply()
                        WellbeingMonitorService.startIfNeeded(this)
                        result.success(true)
                    }
                    "setFocusLock" -> {
                        val pkg = call.argument<String>("packageName")?.trim()
                        val mins = call.argument<Int>("limitMinutes") ?: 0
                        if (pkg.isNullOrEmpty() || mins < 0) {
                            result.error(
                                "INVALID_ARGUMENT",
                                "packageName must be non-empty and minutes must be >= 0",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        val locked = call.argument<Boolean>("locked") ?: false
                        val appName = call.argument<String>("appName")
                        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        val ed = prefs.edit().putBoolean("lock_$pkg", locked)
                        if (appName != null) {
                            ed.putString("name_$pkg", appName)
                        }
                        ed.apply()
                        WellbeingMonitorService.startIfNeeded(this)
                        result.success(true)
                    }
                    "startWellbeingService" -> {
                        WellbeingMonitorService.cleanupRemovedNotifications(this)
                        result.success(true)
                    }
                    "setStrictBlock" -> {
                        val endMs = (call.argument<Number>("endTimestampMs")?.toLong()) ?: 0L
                        val targets = call.argument<List<*>>("lockedTargets") ?: emptyList<Any>()
                        val arr = org.json.JSONArray()
                        for (t in targets) {
                            val s = t?.toString()?.trim() ?: ""
                            if (s.isNotEmpty()) arr.put(s)
                        }
                        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        prefs.edit()
                            .putLong(WellbeingMonitorService.KEY_STRICT_END_MS, endMs)
                            .putString(WellbeingMonitorService.KEY_STRICT_TARGETS, arr.toString())
                            .apply()
                        result.success(true)
                    }
                    "stopWellbeingService" -> {
                        WellbeingMonitorService.stop(this)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FOCUS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startFocusService" -> {
                        val strictMode = call.argument<String>("strictMode") ?: "flexible"
                        val phaseTitle = call.argument<String>("phaseTitle") ?: "جلسة تركيز جارية"
                        FocusForegroundService.start(this, strictMode, phaseTitle)
                        result.success(true)
                    }
                    "stopFocusService" -> {
                        FocusForegroundService.stop(this)
                        result.success(true)
                    }
                    "scheduleLeaveCheck" -> {
                        val delayMs = (call.argument<Number>("delayMs")?.toLong()) ?: 5000L
                        FocusForegroundService.scheduleLeaveAlarm(this, delayMs)
                        result.success(true)
                    }
                    "cancelLeaveCheck" -> {
                        FocusForegroundService.cancelLeaveAlarm(this)
                        result.success(true)
                    }
                    "consumeNativeFocusFailure" -> {
                        val prefs = getSharedPreferences(FocusForegroundService.PREFS_NAME, Context.MODE_PRIVATE)
                        val failed = prefs.getBoolean(FocusForegroundService.KEY_FAILED, false)
                        val reason = prefs.getString(FocusForegroundService.KEY_FAILED_REASON, null)
                        if (failed) {
                            prefs.edit()
                                .putBoolean(FocusForegroundService.KEY_FAILED, false)
                                .remove(FocusForegroundService.KEY_FAILED_REASON)
                                .apply()
                        }
                        result.success(
                            mapOf(
                                "failed" to failed,
                                "reason" to (reason ?: "")
                            )
                        )
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LAUNCHER_ICON_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCurrentLauncherIcon" -> {
                        result.success(getCurrentEnabledAliasKey())
                    }
                    "setLauncherIcon" -> {
                        val themeKey = call.argument<String>("themeKey") ?: "mizan"
                        result.success(switchLauncherAlias(themeKey))
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ALARMS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "scheduleHabitAlarm" -> {
                        val args = call.arguments as? Map<*, *>
                        if (args != null) {
                            HabitAlarmManager.scheduleHabitAlarm(this, args)
                        }
                        result.success(true)
                    }
                    "cancelHabitAlarms" -> {
                        val habitId = call.argument<String>("habitId") ?: ""
                        if (habitId.isNotEmpty()) {
                            HabitAlarmManager.cancelHabitAlarms(this, habitId)
                        }
                        result.success(true)
                    }
                    "cancelAllHabitAlarms" -> {
                        HabitAlarmManager.cancelAllHabitAlarms(this)
                        result.success(true)
                    }
                    "setSnoozeMinutes" -> {
                        val minutes = (call.argument<Number>("minutes")?.toInt()) ?: 15
                        HabitAlarmManager.setSnoozeMinutes(this, minutes)
                        result.success(true)
                    }
                    "scheduleTestAlarm" -> {
                        val title = call.argument<String>("title") ?: "تجربة منبّه العادة"
                        val iconKey = call.argument<String>("iconKey") ?: "alarm"
                        val accentColor = (call.argument<Number>("accentColor")?.toInt())
                            ?: 0xFF7C6AF2.toInt()
                        val seconds = (call.argument<Number>("seconds")?.toInt()) ?: 10
                        val triggerMs = HabitAlarmManager.scheduleTestAlarmInSeconds(
                            this,
                            title,
                            iconKey,
                            accentColor,
                            seconds
                        )
                        result.success(triggerMs)
                    }
                    "consumePendingAlarmActions" -> {
                        result.success(HabitAlarmManager.consumePendingActions(this))
                    }
                    else -> result.notImplemented()
                }
            }

        val wakeCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WAKE_ALARMS_CHANNEL)
        wakeAlarmsChannel = wakeCh
        wakeCh.setMethodCallHandler { call, result ->
                when (call.method) {
                    "scheduleWakeAlarm" -> {
                        val args = call.arguments as? Map<*, *>
                        if (args != null) {
                            WakeAlarmManager.scheduleWakeAlarm(this, args)
                        }
                        result.success(true)
                    }
                    "cancelWakeAlarm" -> {
                        val alarmId = call.argument<String>("alarmId") ?: ""
                        if (alarmId.isNotEmpty()) {
                            WakeAlarmManager.cancelWakeAlarm(this, alarmId)
                        }
                        result.success(true)
                    }
                    "cancelAllWakeAlarms" -> {
                        val stopActiveRing = call.argument<Boolean>("stopActiveRing") ?: true
                        WakeAlarmManager.cancelAllWakeAlarms(this, stopActiveRing = stopActiveRing)
                        result.success(true)
                    }
                    "previewWakeAlarmSound" -> {
                        val soundType = call.argument<String>("soundType") ?: "intense"
                        val soundId = call.argument<String>("soundId") ?: "alarm_classic_beep"
                        val soundUri = call.argument<String>("soundUri")
                        val volumePercent = (call.argument<Number>("volumePercent")?.toInt()) ?: 80
                        val wakeStyle = call.argument<String>("wakeStyle") ?: "intense"
                        val gentleRampSeconds = (call.argument<Number>("gentleRampSeconds")?.toInt()) ?: 30
                        val extraLoudRampSeconds = (call.argument<Number>("extraLoudRampSeconds")?.toInt()) ?: 60
                        val durationMs = (call.argument<Number>("durationMs")?.toLong()) ?: 3000L
                        WakeAlarmAudioEngine.startPreview(
                            context = this,
                            soundType = soundType,
                            soundId = soundId,
                            soundUri = soundUri,
                            volumePercent = volumePercent,
                            wakeStyle = wakeStyle,
                            gentleRampSeconds = gentleRampSeconds,
                            extraLoudRampSeconds = extraLoudRampSeconds,
                            durationMs = durationMs
                        )
                        result.success(true)
                    }
                    "updatePreviewVolume" -> {
                        val volumePercent = (call.argument<Number>("volumePercent")?.toInt()) ?: 80
                        WakeAlarmAudioEngine.updatePreviewVolume(this, volumePercent)
                        result.success(true)
                    }
                    "stopWakeAlarmPreview" -> {
                        WakeAlarmAudioEngine.stopPreview(this)
                        result.success(true)
                    }
                    "pickDeviceAlarmTone" -> {
                        launchDeviceRingtonePicker(call.argument<String>("currentUri"), result)
                    }
                    "canScheduleExactAlarms" -> {
                        result.success(WakeAlarmManager.canScheduleExactAlarms(this))
                    }
                    "requestExactAlarmPermission" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            try {
                                val intent = Intent(
                                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                    Uri.parse("package:$packageName")
                                ).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(intent)
                            } catch (_: Exception) {
                            }
                        }
                        result.success(true)
                    }
                    "isSamsungDevice" -> {
                        val isSamsung = Build.MANUFACTURER.equals("samsung", ignoreCase = true) ||
                            Build.BRAND.equals("samsung", ignoreCase = true)
                        result.success(isSamsung)
                    }
                    "consumeFiredOneShotAlarmIds" -> {
                        result.success(WakeAlarmManager.consumeFiredOneShotIds(this))
                    }
                    "getActiveRingingAlarm" -> {
                        val active = WakeAlarmService.getActiveRingingAlarm(this)
                        if (active != null) {
                            applyWakeLockScreenFlags(true)
                        }
                        result.success(active)
                    }
                    "pauseWakeAlarmAudio" -> {
                        WakeAlarmAudioEngine.pauseRing(this)
                        result.success(true)
                    }
                    "resumeWakeAlarmAudio" -> {
                        WakeAlarmAudioEngine.resumeRing(this)
                        result.success(true)
                    }
                    "completeWakeAlarmRing" -> {
                        val alarmJson = call.argument<String>("alarmJson") ?: "{}"
                        val notifId = (call.argument<Number>("notifId")?.toInt())
                            ?: WakeAlarmService.NOTIFICATION_ID_BASE
                        val isWakeUpCheck = call.argument<Boolean>("isWakeUpCheck") ?: false
                        val action = if (isWakeUpCheck) {
                            WakeAlarmService.ACTION_DISMISS_FINAL
                        } else {
                            WakeAlarmService.ACTION_DISMISS
                        }
                        val svcIntent = Intent(this, WakeAlarmService::class.java).apply {
                            this.action = action
                            putExtra(WakeAlarmService.EXTRA_NOTIF_ID, notifId)
                            putExtra(WakeAlarmService.EXTRA_ALARM_JSON, alarmJson)
                        }
                        try {
                            startService(svcIntent)
                        } catch (_: Exception) {
                            WakeAlarmAudioEngine.stop(this)
                            WakeAlarmService.clearActiveRingingAlarm(this)
                        }
                        applyWakeLockScreenFlags(false)
                        result.success(true)
                    }
                    "keepWakeUpCheckActive" -> {
                        val alarmJson = call.argument<String>("alarmJson") ?: "{}"
                        val notifId = (call.argument<Number>("notifId")?.toInt())
                            ?: WakeAlarmService.NOTIFICATION_ID_BASE
                        val svcIntent = Intent(this, WakeAlarmService::class.java).apply {
                            this.action = WakeAlarmService.ACTION_KEEP_WAKEUP_CHECK
                            putExtra(WakeAlarmService.EXTRA_NOTIF_ID, notifId)
                            putExtra(WakeAlarmService.EXTRA_ALARM_JSON, alarmJson)
                        }
                        try {
                            startService(svcIntent)
                        } catch (_: Exception) {
                            WakeAlarmAudioEngine.stop(this)
                            WakeAlarmService.clearActiveRingingAlarm(this)
                        }
                        applyWakeLockScreenFlags(false)
                        result.success(true)
                    }
                    "snoozeWakeAlarmRing" -> {
                        val alarmJson = call.argument<String>("alarmJson") ?: "{}"
                        val notifId = (call.argument<Number>("notifId")?.toInt())
                            ?: WakeAlarmService.NOTIFICATION_ID_BASE
                        val svcIntent = Intent(this, WakeAlarmService::class.java).apply {
                            this.action = WakeAlarmService.ACTION_SNOOZE
                            putExtra(WakeAlarmService.EXTRA_NOTIF_ID, notifId)
                            putExtra(WakeAlarmService.EXTRA_ALARM_JSON, alarmJson)
                        }
                        try {
                            startService(svcIntent)
                        } catch (_: Exception) {
                            WakeAlarmAudioEngine.stop(this)
                            WakeAlarmService.clearActiveRingingAlarm(this)
                        }
                        applyWakeLockScreenFlags(false)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun launchDeviceRingtonePicker(currentUriStr: String?, result: MethodChannel.Result) {
        pendingRingtoneResult?.success(null)
        pendingRingtoneResult = result
        try {
            val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER).apply {
                putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
                putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                val existingUri = if (!currentUriStr.isNullOrBlank()) {
                    Uri.parse(currentUriStr)
                } else {
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                }
                putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, existingUri)
            }
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_CODE_RINGTONE_PICKER)
        } catch (_: Exception) {
            pendingRingtoneResult?.success(null)
            pendingRingtoneResult = null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_CODE_RINGTONE_PICKER) return
        val pending = pendingRingtoneResult ?: return
        pendingRingtoneResult = null

        if (resultCode != Activity.RESULT_OK || data == null) {
            pending.success(null)
            return
        }
        val pickedUri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            data.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        }
        if (pickedUri == null) {
            pending.success(null)
            return
        }
        val title = try {
            RingtoneManager.getRingtone(this, pickedUri)?.getTitle(this) ?: ""
        } catch (_: Exception) {
            ""
        }
        pending.success(
            mapOf(
                "uri" to pickedUri.toString(),
                "title" to title
            )
        )
    }

    override fun onDestroy() {
        WakeAlarmAudioEngine.stopPreview(this)
        super.onDestroy()
    }

    private fun mapToOrgJsonObject(map: Map<*, *>?): org.json.JSONObject {
        val obj = org.json.JSONObject()
        if (map == null) return obj
        for ((k, v) in map) {
            val key = k?.toString() ?: continue
            obj.put(key, toOrgJsonValue(v))
        }
        return obj
    }

    private fun toOrgJsonValue(value: Any?): Any {
        return when (value) {
            null -> org.json.JSONObject.NULL
            is org.json.JSONObject, is org.json.JSONArray -> value
            is Map<*, *> -> mapToOrgJsonObject(value)
            is Iterable<*> -> {
                val arr = org.json.JSONArray()
                for (item in value) {
                    arr.put(toOrgJsonValue(item))
                }
                arr
            }
            is Array<*> -> {
                val arr = org.json.JSONArray()
                for (item in value) {
                    arr.put(toOrgJsonValue(item))
                }
                arr
            }
            is Boolean, is Number, is String -> value
            else -> value.toString()
        }
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        // Return true ONLY when MizanAccessibilityService is actually bound and running.
        // Android 13–15 can keep the service listed in ENABLED_ACCESSIBILITY_SERVICES
        // even after killing/restricting it, which previously caused false positives.
        return MizanAccessibilityService.isRunning()
    }

    private fun getCurrentEnabledAliasKey(): String {
        val pm = packageManager
        for ((key, className) in ICON_ALIASES) {
            val state = pm.getComponentEnabledSetting(ComponentName(this, className))
            if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                return key
            }
        }
        return "mizan"
    }

    private fun switchLauncherAlias(themeKey: String): Boolean {
        val targetClass = ICON_ALIASES[themeKey] ?: ICON_ALIASES["mizan"] ?: return false
        val pm = packageManager
        try {
            // Enable target alias FIRST so the app never has zero enabled launcher aliases
            pm.setComponentEnabledSetting(
                ComponentName(this, targetClass),
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )
            for ((_, className) in ICON_ALIASES) {
                if (className != targetClass) {
                    pm.setComponentEnabledSetting(
                        ComponentName(this, className),
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                }
            }
            return true
        } catch (_: Exception) {
            return false
        }
    }

    private fun hasUsageStatsPermission(): Boolean {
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

    private fun openUsageAccessSettings() {
        val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun openOverlaySettings() {
        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:$packageName")
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private val iconCache = ConcurrentHashMap<String, ByteArray>()

    private fun getAppIconBytes(pkg: String): ByteArray? {
        iconCache[pkg]?.let { return it }
        return try {
            val drawable = packageManager.getApplicationIcon(pkg)
            val size = 72
            val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            drawable.setBounds(0, 0, size, size)
            drawable.draw(canvas)
            val stream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 90, stream)
            bitmap.recycle()
            val bytes = stream.toByteArray()
            iconCache[pkg] = bytes
            bytes
        } catch (_: Exception) {
            null
        }
    }

    private fun queryInstalledLaunchableApps(): List<Map<String, Any>> {
        val pm = packageManager
        val mainIntent = Intent(Intent.ACTION_MAIN, null).apply {
            addCategory(Intent.CATEGORY_LAUNCHER)
        }
        val resolveInfos = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.queryIntentActivities(mainIntent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.queryIntentActivities(mainIntent, 0)
        }

        val seen = mutableSetOf<String>()
        val apps = mutableListOf<Map<String, Any>>()
        for (info in resolveInfos) {
            val pkg = info.activityInfo.packageName ?: continue
            if (pkg == packageName || !seen.add(pkg)) continue
            val label = info.loadLabel(pm)?.toString() ?: pkg
            val entry = mutableMapOf<String, Any>(
                "packageName" to pkg,
                "appName" to label
            )
            getAppIconBytes(pkg)?.let { entry["iconBytes"] = it }
            apps.add(entry)
        }
        return apps.sortedBy { (it["appName"] as String).lowercase() }
    }

    private fun resolveDefaultLauncherPackage(): String? {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.resolveActivity(intent, PackageManager.ResolveInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.resolveActivity(intent, 0)
        }
        return info?.activityInfo?.packageName
    }

    private fun queryWebsiteUsageToday(): List<Map<String, Any>> {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val today = WellbeingMonitorService.todayKey()
        val raw = prefs.getString("web_daily_usage_$today", null) ?: return emptyList()
        val out = mutableListOf<Map<String, Any>>()
        try {
            val root = org.json.JSONObject(raw)
            val keys = root.keys()
            while (keys.hasNext()) {
                val domain = keys.next()
                val entry = root.optJSONObject(domain) ?: continue
                val sec = entry.optLong("sec", 0L).coerceAtLeast(0L)
                val opens = entry.optInt("opens", 0).coerceAtLeast(0)
                if (sec <= 0L && opens <= 0) continue
                out.add(
                    mapOf(
                        "domain" to domain,
                        "usedSeconds" to sec.toInt(),
                        "usedMinutes" to (sec / 60L).toInt(),
                        "launchCount" to opens
                    )
                )
            }
            out.sortByDescending { (it["usedSeconds"] as? Int) ?: 0 }
        } catch (_: Exception) {
        }
        return out
    }

    private fun calendarDayOfWeekFromIso(isoWeekday: Int): Int = when (isoWeekday) {
        1 -> Calendar.MONDAY
        2 -> Calendar.TUESDAY
        3 -> Calendar.WEDNESDAY
        4 -> Calendar.THURSDAY
        5 -> Calendar.FRIDAY
        6 -> Calendar.SATURDAY
        7 -> Calendar.SUNDAY
        else -> Calendar.SUNDAY
    }

    private fun computeRangeBounds(
        range: String,
        offset: Int,
        firstIsoWeekday: Int?
    ): Pair<Long, Long> {
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val nowMs = System.currentTimeMillis()
        val startTime: Long
        val endTime: Long
        when (range) {
            "week" -> {
                val targetFirstDay = firstIsoWeekday?.let { calendarDayOfWeekFromIso(it) }
                    ?: cal.firstDayOfWeek
                while (cal.get(Calendar.DAY_OF_WEEK) != targetFirstDay) {
                    cal.add(Calendar.DAY_OF_YEAR, -1)
                }
                cal.add(Calendar.DAY_OF_YEAR, offset * 7)
                startTime = cal.timeInMillis
                cal.add(Calendar.DAY_OF_YEAR, 7)
                endTime = minOf(cal.timeInMillis, nowMs)
            }
            "month" -> {
                cal.add(Calendar.MONTH, offset)
                cal.set(Calendar.DAY_OF_MONTH, 1)
                startTime = cal.timeInMillis
                cal.add(Calendar.MONTH, 1)
                endTime = minOf(cal.timeInMillis, nowMs)
            }
            else -> {
                cal.add(Calendar.DAY_OF_YEAR, offset)
                startTime = cal.timeInMillis
                cal.add(Calendar.DAY_OF_YEAR, 1)
                endTime = minOf(cal.timeInMillis, nowMs)
            }
        }
        return Pair(startTime, maxOf(startTime, endTime))
    }

    private fun queryUsageStatsForRange(
        range: String,
        offset: Int,
        firstIsoWeekday: Int? = null
    ): Map<String, Any> {
        if (!hasUsageStatsPermission()) {
            return mapOf(
                "apps" to emptyList<Map<String, Any>>(),
                "chartPoints" to emptyList<Int>()
            )
        }

        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val (startTime, endTime) = computeRangeBounds(range, offset, firstIsoWeekday)

        if (endTime <= startTime) {
            return mapOf(
                "apps" to emptyList<Map<String, Any>>(),
                "chartPoints" to emptyList<Int>()
            )
        }

        val launcherPkg = resolveDefaultLauncherPackage()
        val pm = packageManager
        val aggregatedMs = mutableMapOf<String, Long>()
        val launchCounts = mutableMapOf<String, Int>()
        val lastLeftAtMs = mutableMapOf<String, Long>()
        val launchDebounceMs = 10_000L

        val events = usm.queryEvents(startTime, endTime)
        val event = UsageEvents.Event()

        var activePkg: String? = null
        var activeStartMs = 0L
        var screenOn = true

        fun isExcludedSystemPkg(pkg: String?): Boolean {
            if (pkg.isNullOrEmpty()) return true
            if (pkg == "com.android.systemui") return true
            if (launcherPkg != null && pkg == launcherPkg) return true
            return false
        }

        fun closeSession(endMs: Long) {
            val pkg = activePkg ?: return
            val s = maxOf(activeStartMs, startTime)
            val e = minOf(endMs, endTime)
            if (e > s && !isExcludedSystemPkg(pkg)) {
                aggregatedMs[pkg] = (aggregatedMs[pkg] ?: 0L) + (e - s)
            }
            lastLeftAtMs[pkg] = endMs
            activePkg = null
        }

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            when (event.eventType) {
                UsageEvents.Event.SCREEN_NON_INTERACTIVE,
                UsageEvents.Event.KEYGUARD_SHOWN -> {
                    closeSession(event.timeStamp)
                    screenOn = false
                }
                UsageEvents.Event.SCREEN_INTERACTIVE -> {
                    screenOn = true
                }
                UsageEvents.Event.ACTIVITY_RESUMED -> {
                    if (activePkg != null && activePkg != event.packageName) {
                        closeSession(event.timeStamp)
                    }
                    if (screenOn && !isExcludedSystemPkg(event.packageName)) {
                        val pkg = event.packageName
                        if (activePkg != pkg) {
                            val lastLeft = lastLeftAtMs[pkg] ?: 0L
                            if (lastLeft == 0L || (event.timeStamp - lastLeft) >= launchDebounceMs) {
                                launchCounts[pkg] = (launchCounts[pkg] ?: 0) + 1
                            }
                        }
                        activePkg = pkg
                        activeStartMs = event.timeStamp
                    } else {
                        activePkg = null
                    }
                }
                UsageEvents.Event.ACTIVITY_PAUSED -> {
                    if (activePkg == event.packageName) {
                        closeSession(event.timeStamp)
                    }
                }
            }
        }
        if (screenOn) {
            closeSession(endTime)
        }

        val maxPeriodMinutes = if (range == "week") 7 * 24 * 60 else 24 * 60
        val results = mutableListOf<Map<String, Any>>()
        var totalMinutesAll = 0
        for ((pkg, totalMs) in aggregatedMs) {
            pm.getLaunchIntentForPackage(pkg) ?: continue
            val launches = launchCounts[pkg] ?: 0
            val usedSeconds = (totalMs / 1000L).toInt()
            val usedMinutes = (totalMs / 60000L).toInt().coerceAtMost(maxPeriodMinutes)
            if (launches <= 0 || usedSeconds <= 0) continue

            totalMinutesAll = (totalMinutesAll + usedMinutes).coerceAtMost(maxPeriodMinutes)
            val appName = try {
                val appInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    pm.getApplicationInfo(pkg, PackageManager.ApplicationInfoFlags.of(0))
                } else {
                    @Suppress("DEPRECATION")
                    pm.getApplicationInfo(pkg, 0)
                }
                pm.getApplicationLabel(appInfo).toString()
            } catch (_: Exception) {
                pkg
            }

            val entry = mutableMapOf<String, Any>(
                "packageName" to pkg,
                "appName" to appName,
                "usedMinutes" to usedMinutes,
                "usedSeconds" to usedSeconds,
                "launchCount" to launches
            )
            getAppIconBytes(pkg)?.let { entry["iconBytes"] = it }
            results.add(entry)
        }

        val sortedApps = results.sortedByDescending { (it["usedMinutes"] as? Int) ?: 0 }
        return mapOf(
            "apps" to sortedApps,
            "chartPoints" to emptyList<Int>()
        )
    }

    private fun queryUsageEventsForRange(
        range: String,
        offset: Int,
        firstIsoWeekday: Int? = null
    ): List<Map<String, Any>> {
        if (!hasUsageStatsPermission()) {
            return emptyList()
        }
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val (startTime, endTime) = computeRangeBounds(range, offset, firstIsoWeekday)
        val launcherPkg = resolveDefaultLauncherPackage()
        val events = usm.queryEvents(startTime, endTime)
        val event = UsageEvents.Event()
        val list = mutableListOf<Map<String, Any>>()
        var activePkg: String? = null
        var screenOn = true

        fun isExcluded(pkg: String?): Boolean {
            if (pkg.isNullOrEmpty()) return true
            if (pkg == "com.android.systemui") return true
            if (launcherPkg != null && pkg == launcherPkg) return true
            return false
        }

        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            when (event.eventType) {
                UsageEvents.Event.SCREEN_NON_INTERACTIVE,
                UsageEvents.Event.KEYGUARD_SHOWN -> {
                    activePkg?.let {
                        list.add(
                            mapOf(
                                "packageName" to it,
                                "timestampMs" to event.timeStamp,
                                "isResumed" to false
                            )
                        )
                    }
                    activePkg = null
                    screenOn = false
                }
                UsageEvents.Event.SCREEN_INTERACTIVE -> {
                    screenOn = true
                }
                UsageEvents.Event.ACTIVITY_RESUMED -> {
                    val prevActive = activePkg
                    if (prevActive != null && prevActive != event.packageName) {
                        list.add(
                            mapOf(
                                "packageName" to prevActive,
                                "timestampMs" to event.timeStamp,
                                "isResumed" to false
                            )
                        )
                        activePkg = null
                    }
                    if (screenOn && !isExcluded(event.packageName)) {
                        activePkg = event.packageName
                        list.add(
                            mapOf(
                                "packageName" to event.packageName,
                                "timestampMs" to event.timeStamp,
                                "isResumed" to true
                            )
                        )
                    }
                }
                UsageEvents.Event.ACTIVITY_PAUSED -> {
                    if (activePkg == event.packageName) {
                        list.add(
                            mapOf(
                                "packageName" to event.packageName,
                                "timestampMs" to event.timeStamp,
                                "isResumed" to false
                            )
                        )
                        activePkg = null
                    }
                }
            }
        }
        val remainingActive = activePkg
        if (screenOn && remainingActive != null) {
            list.add(
                mapOf(
                    "packageName" to remainingActive,
                    "timestampMs" to endTime,
                    "isResumed" to false
                )
            )
        }
        return list
    }

    private fun getCurrentForegroundPackage(): String? {
        if (!hasUsageStatsPermission()) return null
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val endTime = System.currentTimeMillis()
        val startTime = endTime - 60_000L
        val events = usm.queryEvents(startTime, endTime)
        val event = UsageEvents.Event()
        var lastPkg: String? = null
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            if (event.eventType == UsageEvents.Event.ACTIVITY_RESUMED) {
                lastPkg = event.packageName
            }
        }
        return lastPkg
    }
}
