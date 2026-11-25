package com.calmdaily.calm_companion

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.calmdaily.mizan/wellbeing"
        private const val PREFS_NAME = "mizan_native_wellbeing"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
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
                    "getUsageStats" -> {
                        result.success(queryDailyUsageStats())
                    }
                    "getForegroundApp" -> {
                        result.success(getCurrentForegroundPackage())
                    }
                    "setAppLimit" -> {
                        val pkg = call.argument<String>("packageName")
                        val mins = call.argument<Int>("limitMinutes") ?: 0
                        if (pkg != null) {
                            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                            if (mins <= 0) {
                                prefs.edit().remove("limit_$pkg").apply()
                            } else {
                                prefs.edit().putInt("limit_$pkg", mins).apply()
                            }
                        }
                        result.success(true)
                    }
                    "setFocusLock" -> {
                        val pkg = call.argument<String>("packageName")
                        val locked = call.argument<Boolean>("locked") ?: false
                        if (pkg != null) {
                            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                            prefs.edit().putBoolean("lock_$pkg", locked).apply()
                        }
                        result.success(true)
                    }
                    "triggerShieldOverlay" -> {
                        // Brings Mizan 360 to foreground as a protective shield if overlay permission is granted
                        val intent = Intent(this, MainActivity::class.java).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                            putExtra("shield_package", call.argument<String>("packageName"))
                            putExtra("shield_app_name", call.argument<String>("appName"))
                            putExtra("shield_mode", call.argument<String>("mode"))
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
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

    private fun queryDailyUsageStats(): List<Map<String, Any>> {
        if (!hasUsageStatsPermission()) {
            return emptyList()
        }

        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val startTime = cal.timeInMillis
        val endTime = System.currentTimeMillis()

        val stats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, startTime, endTime)
            ?: return emptyList()

        val pm = packageManager
        val aggregated = mutableMapOf<String, Long>()
        for (usageStat in stats) {
            val totalMs = usageStat.totalTimeInForeground
            if (totalMs > 0) {
                val pkg = usageStat.packageName
                aggregated[pkg] = (aggregated[pkg] ?: 0L) + totalMs
            }
        }

        val results = mutableListOf<Map<String, Any>>()
        for ((pkg, totalMs) in aggregated) {
            if (pkg == packageName) continue
            // Only include launchable user apps with at least 1 minute of foreground usage
            val launchIntent = pm.getLaunchIntentForPackage(pkg) ?: continue
            val usedMinutes = (totalMs / 60000L).toInt()
            if (usedMinutes <= 0) continue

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

            results.add(
                mapOf(
                    "packageName" to pkg,
                    "appName" to appName,
                    "usedMinutes" to usedMinutes
                )
            )
        }

        return results.sortedByDescending { (it["usedMinutes"] as? Int) ?: 0 }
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
