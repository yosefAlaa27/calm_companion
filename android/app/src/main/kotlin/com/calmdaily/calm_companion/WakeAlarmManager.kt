package com.calmdaily.calm_companion

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.annotation.Keep
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Native scheduler & persistence store for standalone Mizan 360 wake-up alarms.
 *
 * Uses disjoint request codes (`80_000..119_999`) and dedicated SharedPreferences
 * (`mizan_native_wake_alarms`) so it never collides with [HabitAlarmManager].
 * Honors per-user isolation on sign-out and boot rescheduling.
 */
@Keep
object WakeAlarmManager {
    private const val PREFS_WAKE = "mizan_native_wake_alarms"
    private const val KEY_ALARMS = "scheduled_wake_alarms_v1"
    private const val KEY_FIRED_ONESHOT = "fired_oneshot_wake_ids_v1"
    private const val REQUEST_CODE_BAND = 20_000
    private const val OFFSET_SNOOZE = 20_000
    private const val OFFSET_WAKEUP_CHECK = 40_000
    private const val OFFSET_SHOW_ACTIVITY = 70_000

    fun canScheduleExactAlarms(context: Context): Boolean {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return false
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.canScheduleExactAlarms()
        } else {
            true
        }
    }

    fun scheduleWakeAlarm(context: Context, args: Map<*, *>) {
        val id = args["id"]?.toString()?.trim() ?: return
        if (id.isEmpty()) return
        val enabled = args["enabled"] as? Boolean ?: true
        if (!enabled) {
            cancelWakeAlarm(context, id)
            return
        }

        val obj = buildAlarmJson(args, id)
        val triggerMs = computeNextTriggerMs(obj, System.currentTimeMillis())
        if (triggerMs <= 0L) return

        obj.put("alarmKey", id)
        obj.put("requestCode", stableRequestCode(id))
        obj.put("triggerMs", triggerMs)
        obj.put("isSnooze", false)
        obj.put("isWakeUpCheck", false)
        obj.put("snoozeCountUsed", 0)

        saveAndSetAlarm(context, id, obj)
    }

    fun scheduleWakeUpCheck(context: Context, alarmJsonStr: String) {
        val obj = try {
            JSONObject(alarmJsonStr)
        } catch (_: Exception) {
            return
        }
        val baseId = obj.optString("id", "wake_check").ifBlank { "wake_check" }
        val delayMin = obj.optInt("wakeUpCheckDelayMinutes", 5).coerceIn(1, 30)
        val key = "${baseId}_wakeup_check"
        val triggerMs = System.currentTimeMillis() + delayMin * 60_000L

        obj.put("alarmKey", key)
        obj.put("requestCode", stableRequestCode(key) + OFFSET_WAKEUP_CHECK)
        obj.put("triggerMs", triggerMs)
        obj.put("weekdays", JSONArray())
        obj.put("isSnooze", false)
        obj.put("isWakeUpCheck", true)

        saveAndSetAlarm(context, key, obj)
    }

    fun scheduleSnoozeAlarm(
        context: Context,
        alarmJsonStr: String,
        snoozeCountUsed: Int
    ) {
        val obj = try {
            JSONObject(alarmJsonStr)
        } catch (_: Exception) {
            return
        }
        val baseId = obj.optString("id", "wake_snooze").ifBlank { "wake_snooze" }
        val durationMin = obj.optInt("snoozeDurationMinutes", 5).coerceIn(1, 60)
        val key = "${baseId}_snooze"
        val triggerMs = System.currentTimeMillis() + durationMin * 60_000L

        obj.put("alarmKey", key)
        obj.put("requestCode", stableRequestCode(key) + OFFSET_SNOOZE)
        obj.put("triggerMs", triggerMs)
        obj.put("weekdays", JSONArray())
        obj.put("isSnooze", true)
        obj.put("snoozeCountUsed", snoozeCountUsed)

        saveAndSetAlarm(context, key, obj)
    }

    fun cancelWakeAlarm(context: Context, alarmId: String) {
        val prefs = context.getSharedPreferences(PREFS_WAKE, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        val toRemove = mutableListOf<String>()
        val iter = root.keys()
        while (iter.hasNext()) {
            val key = iter.next()
            val entry = root.optJSONObject(key)
            if (key == alarmId || key == "${alarmId}_snooze" || key == "${alarmId}_wakeup_check" || entry?.optString("id") == alarmId) {
                val rc = entry?.optInt("requestCode", stableRequestCode(key)) ?: stableRequestCode(key)
                cancelPendingAlarm(context, rc, key)
                cancelAllBandsForKey(context, key)
                toRemove.add(key)
            }
        }
        for (k in toRemove) {
            root.remove(k)
        }
        prefs.edit().putString(KEY_ALARMS, root.toString()).apply()
    }

    /**
     * Cancels all scheduled wake-up alarms.
     *
     * When [stopActiveRing] is `false` (used during rescheduling / cold-start sync),
     * any currently ringing alarm audio and [WakeAlarmService] are preserved untouched
     * so background sync never silences an active alarm.
     */
    fun cancelAllWakeAlarms(context: Context, stopActiveRing: Boolean = true) {
        if (stopActiveRing) {
            WakeAlarmAudioEngine.stop(context)
            WakeAlarmService.stopIfRunning(context)
        }

        val prefs = context.getSharedPreferences(PREFS_WAKE, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        val iter = root.keys()
        while (iter.hasNext()) {
            val key = iter.next()
            val entry = root.optJSONObject(key)
            val rc = entry?.optInt("requestCode", stableRequestCode(key)) ?: stableRequestCode(key)
            cancelPendingAlarm(context, rc, key)
            cancelAllBandsForKey(context, key)
        }
        prefs.edit()
            .remove(KEY_ALARMS)
            .remove(KEY_FIRED_ONESHOT)
            .apply()
    }

    fun rescheduleAfterTrigger(context: Context, alarmKey: String) {
        val prefs = context.getSharedPreferences(PREFS_WAKE, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        val obj = root.optJSONObject(alarmKey) ?: return

        val weekdays = obj.optJSONArray("weekdays")
        val isOneShot = weekdays == null || weekdays.length() == 0
        val isWakeUpCheck = obj.optBoolean("isWakeUpCheck", false)
        val isSnooze = obj.optBoolean("isSnooze", false)

        if (isOneShot || isWakeUpCheck || isSnooze) {
            root.remove(alarmKey)
            prefs.edit().putString(KEY_ALARMS, root.toString()).apply()
            if (!isWakeUpCheck && !isSnooze) {
                val alarmId = obj.optString("id", "")
                if (alarmId.isNotEmpty()) {
                    recordFiredOneShotId(prefs, alarmId)
                }
            }
            return
        }

        val nextMs = computeNextTriggerMs(obj, System.currentTimeMillis() + 61_000L)
        if (nextMs > 0L) {
            obj.put("triggerMs", nextMs)
            saveAndSetAlarm(context, alarmKey, obj)
        }
    }

    /**
     * Called by [BootCompletedReceiver] after reboot, app update, or time/timezone change.
     * Validates every alarm against the active user's FlutterSharedPreferences data.
     */
    fun rescheduleAll(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_WAKE, Context.MODE_PRIVATE)
        val existingRoot = readAlarmsJson(prefs)
        val activeUserAlarms = loadActiveUserEnabledAlarms(context)
        val now = System.currentTimeMillis()
        val updated = JSONObject()

        // Cancel any previously scheduled native alarm no longer belonging to active user
        val oldKeys = existingRoot.keys()
        while (oldKeys.hasNext()) {
            val key = oldKeys.next()
            val obj = existingRoot.optJSONObject(key) ?: continue
            val isWakeUpCheck = obj.optBoolean("isWakeUpCheck", false)
            val isSnooze = obj.optBoolean("isSnooze", false)
            val id = obj.optString("id", "")
            val keepTransient = ((isWakeUpCheck || isSnooze) && activeUserAlarms.containsKey(id)) &&
                obj.optLong("triggerMs", 0L) > now
            if (keepTransient) {
                updated.put(key, obj)
                setSystemAlarm(context, obj)
            } else if (!activeUserAlarms.containsKey(id)) {
                val rc = obj.optInt("requestCode", stableRequestCode(key))
                cancelPendingAlarm(context, rc, key)
                cancelAllBandsForKey(context, key)
            }
        }

        // Schedule every enabled alarm belonging to the active user
        for ((id, alarmObj) in activeUserAlarms) {
            val triggerMs = computeNextTriggerMs(alarmObj, now)
            if (triggerMs > 0L) {
                alarmObj.put("alarmKey", id)
                alarmObj.put("requestCode", stableRequestCode(id))
                alarmObj.put("triggerMs", triggerMs)
                alarmObj.put("isSnooze", false)
                alarmObj.put("isWakeUpCheck", false)
                alarmObj.put("snoozeCountUsed", 0)
                updated.put(id, alarmObj)
                setSystemAlarm(context, alarmObj)
            }
        }

        if (updated.length() == 0) {
            prefs.edit().remove(KEY_ALARMS).apply()
        } else {
            prefs.edit().putString(KEY_ALARMS, updated.toString()).apply()
        }
    }

    fun consumeFiredOneShotIds(context: Context): List<String> {
        val prefs = context.getSharedPreferences(PREFS_WAKE, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_FIRED_ONESHOT, null) ?: return emptyList()
        prefs.edit().remove(KEY_FIRED_ONESHOT).apply()
        val out = mutableListOf<String>()
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val id = arr.optString(i, "")
                if (id.isNotEmpty()) out.add(id)
            }
        } catch (_: Exception) {
        }
        return out
    }

    private fun recordFiredOneShotId(prefs: android.content.SharedPreferences, alarmId: String) {
        val arr = try {
            JSONArray(prefs.getString(KEY_FIRED_ONESHOT, "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        arr.put(alarmId)
        prefs.edit().putString(KEY_FIRED_ONESHOT, arr.toString()).apply()
    }

    private fun loadActiveUserEnabledAlarms(context: Context): Map<String, JSONObject> {
        return try {
            val fp = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val prefix = fp.getString("flutter.active_prefix", "guest_") ?: "guest_"
            val raw = fp.getString("flutter.${prefix}mizan_wake_alarms_v1", null)
                ?: return emptyMap()
            if (raw.isBlank()) return emptyMap()
            val arr = JSONArray(raw)
            val result = mutableMapOf<String, JSONObject>()
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                val id = item.optString("id", "").trim()
                val enabled = item.optBoolean("enabled", false)
                if (id.isNotEmpty() && enabled) {
                    result[id] = item
                }
            }
            result
        } catch (_: Exception) {
            emptyMap()
        }
    }

    private fun buildAlarmJson(args: Map<*, *>, id: String): JSONObject {
        val obj = JSONObject()
        obj.put("id", id)
        obj.put("hour", ((args["hour"] as? Number)?.toInt() ?: 7).coerceIn(0, 23))
        obj.put("minute", ((args["minute"] as? Number)?.toInt() ?: 0).coerceIn(0, 59))
        val wdArr = JSONArray()
        val rawDays = args["weekdays"] as? List<*>
        rawDays?.forEach { (it as? Number)?.toInt()?.let { d -> if (d in 1..7) wdArr.put(d) } }
        obj.put("weekdays", wdArr)
        obj.put("enabled", args["enabled"] as? Boolean ?: true)
        obj.put("label", args["label"]?.toString() ?: "")
        obj.put("soundType", args["soundType"]?.toString() ?: "intense")
        obj.put("soundId", args["soundId"]?.toString() ?: "alarm_classic_beep")
        obj.put("soundTitle", args["soundTitle"]?.toString() ?: "")
        obj.put("soundUri", args["soundUri"]?.toString() ?: "")
        obj.put("volumePercent", ((args["volumePercent"] as? Number)?.toInt() ?: 80).coerceIn(10, 100))
        obj.put("wakeStyle", args["wakeStyle"]?.toString() ?: "intense")
        obj.put("gentleRampSeconds", ((args["gentleRampSeconds"] as? Number)?.toInt() ?: 30).coerceIn(5, 180))
        obj.put("extraLoudRampSeconds", ((args["extraLoudRampSeconds"] as? Number)?.toInt() ?: 60).coerceIn(10, 300))
        obj.put("snoozeEnabled", args["snoozeEnabled"] as? Boolean ?: true)
        obj.put("snoozeDurationMinutes", ((args["snoozeDurationMinutes"] as? Number)?.toInt() ?: 5).coerceIn(1, 60))
        obj.put("snoozeMaxCount", ((args["snoozeMaxCount"] as? Number)?.toInt() ?: 3).coerceIn(1, 10))
        obj.put("maxRingMinutes", ((args["maxRingMinutes"] as? Number)?.toInt() ?: 10).coerceIn(1, 60))
        obj.put("wakeUpCheckEnabled", args["wakeUpCheckEnabled"] as? Boolean ?: false)
        obj.put("wakeUpCheckDelayMinutes", ((args["wakeUpCheckDelayMinutes"] as? Number)?.toInt() ?: 5).coerceIn(1, 30))
        obj.put("wakeUpCheckTimeoutSeconds", ((args["wakeUpCheckTimeoutSeconds"] as? Number)?.toInt() ?: 60).coerceIn(15, 180))
        obj.put("skipOnceDateKey", args["skipOnceDateKey"]?.toString() ?: "")
        obj.put("wallpaperPath", args["wallpaperPath"]?.toString() ?: "")
        val missionsArr = JSONArray()
        val rawMissions = args["missions"] as? List<*>
        rawMissions?.forEach { item ->
            if (item is Map<*, *>) {
                val mObj = JSONObject()
                mObj.put("type", item["type"]?.toString() ?: "math")
                mObj.put("rounds", ((item["rounds"] as? Number)?.toInt() ?: 3).coerceIn(1, 6))
                mObj.put("targetPhrase", item["targetPhrase"]?.toString() ?: "")
                mObj.put("problemCount", 2)
                mObj.put("mathDifficulty", item["mathDifficulty"]?.toString() ?: "normal")
                mObj.put("targetCount", ((item["targetCount"] as? Number)?.toInt() ?: 25).coerceIn(10, 100))
                mObj.put("sensitivity", item["sensitivity"]?.toString() ?: "medium")
                mObj.put("targetLabel", item["targetLabel"]?.toString() ?: "")
                missionsArr.put(mObj)
            }
        }
        obj.put("missions", missionsArr)
        return obj
    }

    private fun saveAndSetAlarm(context: Context, key: String, obj: JSONObject) {
        val prefs = context.getSharedPreferences(PREFS_WAKE, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        root.put(key, obj)
        prefs.edit().putString(KEY_ALARMS, root.toString()).apply()
        setSystemAlarm(context, obj)
    }

    private fun setSystemAlarm(context: Context, obj: JSONObject) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val triggerMs = obj.optLong("triggerMs", 0L)
        if (triggerMs <= 0L) return

        val key = obj.optString("alarmKey", obj.optString("id"))
        val requestCode = obj.optInt("requestCode", stableRequestCode(key))

        val fireIntent = Intent(context, WakeAlarmReceiver::class.java).apply {
            action = WakeAlarmReceiver.ACTION_FIRE_WAKE_ALARM
            putExtra(WakeAlarmService.EXTRA_ALARM_KEY, key)
            putExtra(WakeAlarmService.EXTRA_REQUEST_CODE, requestCode)
            putExtra(WakeAlarmService.EXTRA_ALARM_JSON, obj.toString())
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val firePi = PendingIntent.getBroadcast(context, requestCode, fireIntent, piFlags)

        val showIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val showPi = PendingIntent.getActivity(
            context,
            requestCode + OFFSET_SHOW_ACTIVITY,
            showIntent,
            piFlags
        )

        try {
            if (canScheduleExactAlarms(context)) {
                val info = AlarmManager.AlarmClockInfo(triggerMs, showPi)
                am.setAlarmClock(info, firePi)
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, firePi)
            } else {
                am.set(AlarmManager.RTC_WAKEUP, triggerMs, firePi)
            }
        } catch (_: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerMs, firePi)
            }
        } catch (_: Exception) {
        }
    }

    private fun cancelPendingAlarm(context: Context, requestCode: Int, key: String) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val intent = Intent(context, WakeAlarmReceiver::class.java).apply {
            action = WakeAlarmReceiver.ACTION_FIRE_WAKE_ALARM
            putExtra(WakeAlarmService.EXTRA_ALARM_KEY, key)
        }
        val piFlags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        val pi = PendingIntent.getBroadcast(context, requestCode, intent, piFlags)
        if (pi != null) {
            am.cancel(pi)
            pi.cancel()
        }
    }

    private fun cancelAllBandsForKey(context: Context, key: String) {
        val base = stableRequestCode(key)
        cancelPendingAlarm(context, base, key)
        cancelPendingAlarm(context, base + OFFSET_SNOOZE, key)
        cancelPendingAlarm(context, base + OFFSET_WAKEUP_CHECK, key)
    }

    private fun computeNextTriggerMs(obj: JSONObject, fromMs: Long): Long {
        val hour = obj.optInt("hour", 7).coerceIn(0, 23)
        val minute = obj.optInt("minute", 0).coerceIn(0, 59)

        val cal = Calendar.getInstance().apply {
            timeInMillis = fromMs
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        if (cal.timeInMillis <= fromMs) {
            cal.add(Calendar.DAY_OF_YEAR, 1)
        }

        val skipOnce = obj.optString("skipOnceDateKey", "").trim()
        val arr = obj.optJSONArray("weekdays")
        val allowed = mutableSetOf<Int>()
        if (arr != null) {
            for (i in 0 until arr.length()) {
                val d = arr.optInt(i, -1)
                if (d in 1..7) allowed.add(d)
            }
        }

        for (i in 0 until 14) {
            val dayOk = allowed.isEmpty() || allowed.size == 7 || allowed.contains(isoWeekday(cal))
            val dateKey = String.format(
                java.util.Locale.US,
                "%04d-%02d-%02d",
                cal.get(Calendar.YEAR),
                cal.get(Calendar.MONTH) + 1,
                cal.get(Calendar.DAY_OF_MONTH)
            )
            if (dayOk && (skipOnce.isEmpty() || dateKey != skipOnce)) {
                return cal.timeInMillis
            }
            cal.add(Calendar.DAY_OF_YEAR, 1)
        }
        return cal.timeInMillis
    }

    private fun isoWeekday(cal: Calendar): Int = when (cal.get(Calendar.DAY_OF_WEEK)) {
        Calendar.MONDAY -> 1
        Calendar.TUESDAY -> 2
        Calendar.WEDNESDAY -> 3
        Calendar.THURSDAY -> 4
        Calendar.FRIDAY -> 5
        Calendar.SATURDAY -> 6
        Calendar.SUNDAY -> 7
        else -> 1
    }

    private fun readAlarmsJson(prefs: android.content.SharedPreferences): JSONObject {
        val raw = prefs.getString(KEY_ALARMS, null) ?: return JSONObject()
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            JSONObject()
        }
    }

    private fun stableRequestCode(key: String): Int =
        80_000 + (key.hashCode() and 0x7FFFFFFF) % REQUEST_CODE_BAND
}
