package com.calmdaily.calm_companion

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.annotation.Keep
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

@Keep
object HabitAlarmManager {
    private const val PREFS_ALARMS = "mizan_native_alarms"
    private const val KEY_ALARMS = "scheduled_alarms_v1"
    private const val KEY_PENDING_ACTIONS = "pending_habit_actions_v1"
    private const val KEY_SNOOZE_MINUTES = "snooze_minutes_v1"

    fun setSnoozeMinutes(context: Context, minutes: Int) {
        val clamped = minutes.coerceIn(1, 240)
        context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
            .edit()
            .putInt(KEY_SNOOZE_MINUTES, clamped)
            .apply()
    }

    fun getSnoozeMinutes(context: Context): Int {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        if (prefs.contains(KEY_SNOOZE_MINUTES)) {
            return prefs.getInt(KEY_SNOOZE_MINUTES, 15).coerceIn(1, 240)
        }
        return try {
            val fp = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val prefix = fp.getString("flutter.active_prefix", "guest_") ?: "guest_"
            val raw = fp.all["flutter.${prefix}mizan_snooze_minutes"]
            val value = when (raw) {
                is Int -> raw
                is Long -> raw.toInt()
                is Number -> raw.toInt()
                else -> 15
            }
            value.coerceIn(1, 240)
        } catch (_: Exception) {
            15
        }
    }

    fun formatSnoozeLabel(context: Context, isAr: Boolean, longForm: Boolean = false): String {
        val m = getSnoozeMinutes(context)
        return if (isAr) {
            when {
                m == 1 -> "ذكّرني بعد دقيقة"
                m == 2 -> "ذكّرني بعد دقيقتين"
                m in 3..10 -> "ذكّرني بعد $m دقائق"
                else -> "ذكّرني بعد $m دقيقة"
            }
        } else {
            if (longForm) {
                if (m == 1) "Remind me again in 1 minute" else "Remind me again in $m minutes"
            } else {
                "Remind in $m min"
            }
        }
    }

    fun scheduleHabitAlarm(context: Context, args: Map<*, *>) {
        val obj = JSONObject()
        val habitId = args["habitId"]?.toString() ?: return
        obj.put("habitId", habitId)
        obj.put("title", args["title"]?.toString() ?: "تذكير عادة")
        obj.put("body", args["body"]?.toString() ?: "حان الآن وقت عادتك — خذ خطوة هادئة نحو هدفك.")
        obj.put("iconKey", args["iconKey"]?.toString() ?: "alarm")
        obj.put("accentColor", (args["accentColor"] as? Number)?.toInt() ?: 0xFF7C6AF2.toInt())
        obj.put("hour", (args["hour"] as? Number)?.toInt() ?: 8)
        obj.put("minute", (args["minute"] as? Number)?.toInt() ?: 0)
        obj.put("frequencyType", args["frequencyType"]?.toString() ?: "daily")
        obj.put("everyXDays", (args["everyXDays"] as? Number)?.toInt() ?: 1)
        obj.put("targetDateMs", (args["targetDateMs"] as? Number)?.toLong() ?: 0L)
        val weekdays = args["specificWeekdays"] as? List<*>
        val wdArray = JSONArray()
        weekdays?.forEach { (it as? Number)?.toInt()?.let { w -> wdArray.put(w) } }
        obj.put("specificWeekdays", wdArray)
        obj.put("oneShot", args["oneShot"] as? Boolean ?: false)

        val explicitTriggerMs = (args["triggerMs"] as? Number)?.toLong() ?: 0L
        val triggerMs = if (explicitTriggerMs > System.currentTimeMillis()) {
            explicitTriggerMs
        } else {
            computeNextTriggerMs(obj, System.currentTimeMillis())
        }
        if (triggerMs <= 0L) return

        val key = args["alarmKey"]?.toString() ?: habitId
        obj.put("alarmKey", key)
        obj.put("alarmId", stableAlarmId(key))
        obj.put("triggerMs", triggerMs)

        saveAndSetAlarm(context, key, obj)
    }

    fun scheduleTestAlarmInSeconds(
        context: Context,
        title: String,
        iconKey: String,
        accentColor: Int,
        seconds: Int
    ): Long {
        val triggerMs = System.currentTimeMillis() + (seconds.coerceIn(3, 300) * 1000L)
        val key = "test_alarm_${System.currentTimeMillis()}"
        val obj = JSONObject().apply {
            put("alarmKey", key)
            put("alarmId", stableAlarmId(key))
            put("habitId", "test_alarm")
            put("title", title.ifBlank { "تجربة منبّه العادة" })
            put("body", "هذا تنبيه تجريبي للتأكد من عمل المنبّه بملء الشاشة.")
            put("iconKey", iconKey.ifBlank { "alarm" })
            put("accentColor", accentColor)
            put("oneShot", true)
            put("isTest", true)
            put("triggerMs", triggerMs)
        }
        saveAndSetAlarm(context, key, obj)
        return triggerMs
    }

    fun scheduleSnoozeAlarm(
        context: Context,
        habitId: String,
        title: String,
        body: String,
        iconKey: String,
        accentColor: Int,
        minutes: Int = 15
    ) {
        val triggerMs = System.currentTimeMillis() + minutes * 60_000L
        val key = "${habitId}_snooze"
        val obj = JSONObject().apply {
            put("alarmKey", key)
            put("alarmId", stableAlarmId(key))
            put("habitId", habitId)
            put("title", title)
            put("body", body)
            put("iconKey", iconKey)
            put("accentColor", accentColor)
            put("oneShot", true)
            put("triggerMs", triggerMs)
        }
        saveAndSetAlarm(context, key, obj)
    }

    fun cancelHabitAlarms(context: Context, habitId: String) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        val keysToRemove = mutableListOf<String>()
        val iter = root.keys()
        while (iter.hasNext()) {
            val key = iter.next()
            val entry = root.optJSONObject(key)
            if (key == habitId || key.startsWith("${habitId}_") || entry?.optString("habitId") == habitId) {
                cancelPendingAlarm(context, stableAlarmId(key), key)
                keysToRemove.add(key)
            }
        }
        for (k in keysToRemove) {
            root.remove(k)
        }
        prefs.edit().putString(KEY_ALARMS, root.toString()).apply()
    }

    fun cancelAllHabitAlarms(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        val iter = root.keys()
        while (iter.hasNext()) {
            val key = iter.next()
            cancelPendingAlarm(context, stableAlarmId(key), key)
        }
        prefs.edit()
            .remove(KEY_ALARMS)
            .remove(KEY_PENDING_ACTIONS)
            .apply()
    }

    fun cancelSingleAlarmKey(context: Context, alarmKey: String) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        root.remove(alarmKey)
        prefs.edit().putString(KEY_ALARMS, root.toString()).apply()
        cancelPendingAlarm(context, stableAlarmId(alarmKey), alarmKey)
    }

    fun rescheduleAfterTrigger(context: Context, alarmKey: String) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        val obj = root.optJSONObject(alarmKey) ?: return
        if (obj.optBoolean("oneShot", false)) {
            root.remove(alarmKey)
            prefs.edit().putString(KEY_ALARMS, root.toString()).apply()
            return
        }
        val nextMs = computeNextTriggerMs(obj, System.currentTimeMillis() + 61_000L)
        if (nextMs > 0L) {
            obj.put("triggerMs", nextMs)
            saveAndSetAlarm(context, alarmKey, obj)
        }
    }

    fun rescheduleAll(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        val activeAlarmHabitIds = loadActiveAlarmHabitIds(context)
        val now = System.currentTimeMillis()
        val updated = JSONObject()
        val keys = root.keys()
        while (keys.hasNext()) {
            val key = keys.next()
            val obj = root.optJSONObject(key) ?: continue
            val habitId = obj.optString("habitId", "")
            val isTest = obj.optBoolean("isTest", false)
            if (!isTest && (habitId.isEmpty() || !activeAlarmHabitIds.contains(habitId))) {
                cancelPendingAlarm(context, stableAlarmId(key), key)
                continue
            }
            val triggerMs = if (obj.optBoolean("oneShot", false)) {
                val saved = obj.optLong("triggerMs", 0L)
                if (saved > now) saved else 0L
            } else {
                computeNextTriggerMs(obj, now)
            }
            if (triggerMs > 0L) {
                obj.put("triggerMs", triggerMs)
                updated.put(key, obj)
                setSystemAlarm(context, obj)
            }
        }
        if (updated.length() == 0) {
            prefs.edit().remove(KEY_ALARMS).apply()
        } else {
            prefs.edit().putString(KEY_ALARMS, updated.toString()).apply()
        }
    }

    private fun loadActiveAlarmHabitIds(context: Context): Set<String> {
        return try {
            val flutterPrefs = context.getSharedPreferences(
                "FlutterSharedPreferences",
                Context.MODE_PRIVATE
            )
            val prefix = flutterPrefs.getString("flutter.active_prefix", "guest_") ?: "guest_"
            val rawHabits = flutterPrefs.getString("flutter.${prefix}mizan_habits_v4", null)
                ?: return emptySet()
            if (rawHabits.isBlank()) return emptySet()
            val arr = JSONArray(rawHabits)
            val ids = mutableSetOf<String>()
            for (i in 0 until arr.length()) {
                val h = arr.optJSONObject(i) ?: continue
                val id = h.optString("id", "")
                val hasAlert = h.optBoolean("hasAlert", false)
                val isFullScreenAlarm = h.optBoolean("isFullScreenAlarm", false)
                if (id.isNotEmpty() && hasAlert && isFullScreenAlarm) {
                    ids.add(id)
                }
            }
            ids
        } catch (_: Exception) {
            emptySet()
        }
    }

    fun recordHabitDoneFromAlarm(context: Context, habitId: String, dateKey: String) {
        if (habitId.isBlank() || habitId == "test_alarm") return
        val effectiveDate = dateKey.ifBlank {
            SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        }
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val arr = try {
            JSONArray(prefs.getString(KEY_PENDING_ACTIONS, "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        arr.put(
            JSONObject().apply {
                put("habitId", habitId)
                put("date", effectiveDate)
                put("action", "done")
            }
        )
        prefs.edit().putString(KEY_PENDING_ACTIONS, arr.toString()).apply()

        // Also update home screen widget snapshot optimistically
        try {
            val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val snapRaw = flutterPrefs.getString("flutter.widget_snapshot", null)
            if (!snapRaw.isNullOrBlank()) {
                val snapArr = JSONArray(snapRaw)
                var changed = false
                for (i in 0 until snapArr.length()) {
                    val item = snapArr.optJSONObject(i) ?: continue
                    if (item.optString("id") == habitId && !item.optBoolean("done", false)) {
                        item.put("done", true)
                        item.put("streak", item.optInt("streak", 0) + 1)
                        changed = true
                    }
                }
                if (changed) {
                    flutterPrefs.edit().putString("flutter.widget_snapshot", snapArr.toString()).apply()
                    MizanWidgetProvider.updateAllWidgets(context)
                }
            }
        } catch (_: Exception) {
        }
    }

    fun consumePendingActions(context: Context): List<Map<String, String>> {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_PENDING_ACTIONS, null) ?: return emptyList()
        prefs.edit().remove(KEY_PENDING_ACTIONS).apply()
        val out = mutableListOf<Map<String, String>>()
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                out.add(
                    mapOf(
                        "habitId" to o.optString("habitId"),
                        "date" to o.optString("date"),
                        "action" to o.optString("action")
                    )
                )
            }
        } catch (_: Exception) {
        }
        return out
    }

    private fun saveAndSetAlarm(context: Context, key: String, obj: JSONObject) {
        val prefs = context.getSharedPreferences(PREFS_ALARMS, Context.MODE_PRIVATE)
        val root = readAlarmsJson(prefs)
        root.put(key, obj)
        prefs.edit().putString(KEY_ALARMS, root.toString()).apply()
        setSystemAlarm(context, obj)
    }

    private fun setSystemAlarm(context: Context, obj: JSONObject) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val triggerMs = obj.optLong("triggerMs", 0L)
        if (triggerMs <= 0L) return

        val key = obj.optString("alarmKey")
        val alarmId = obj.optInt("alarmId", stableAlarmId(key))
        val dateKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(triggerMs))

        val fireIntent = Intent(context, HabitAlarmReceiver::class.java).apply {
            action = HabitAlarmReceiver.ACTION_FIRE_ALARM
            putExtra(HabitAlarmService.EXTRA_ALARM_KEY, key)
            putExtra(HabitAlarmService.EXTRA_ALARM_ID, alarmId)
            putExtra(HabitAlarmService.EXTRA_HABIT_ID, obj.optString("habitId"))
            putExtra(HabitAlarmService.EXTRA_TITLE, obj.optString("title"))
            putExtra(HabitAlarmService.EXTRA_BODY, obj.optString("body"))
            putExtra(HabitAlarmService.EXTRA_ICON_KEY, obj.optString("iconKey", "alarm"))
            putExtra(HabitAlarmService.EXTRA_ACCENT_COLOR, obj.optInt("accentColor", 0xFF7C6AF2.toInt()))
            putExtra(HabitAlarmService.EXTRA_DATE_KEY, dateKey)
            putExtra(HabitAlarmService.EXTRA_IS_TEST, obj.optBoolean("isTest", false))
        }
        val piFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val firePi = PendingIntent.getBroadcast(context, alarmId, fireIntent, piFlags)

        val showIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        val showPi = PendingIntent.getActivity(context, alarmId + 10000, showIntent, piFlags)

        try {
            val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                am.canScheduleExactAlarms()
            } else {
                true
            }
            if (canExact) {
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

    private fun cancelPendingAlarm(context: Context, alarmId: Int, key: String) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, HabitAlarmReceiver::class.java).apply {
            action = HabitAlarmReceiver.ACTION_FIRE_ALARM
            putExtra(HabitAlarmService.EXTRA_ALARM_KEY, key)
        }
        val piFlags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        val pi = PendingIntent.getBroadcast(context, alarmId, intent, piFlags)
        if (pi != null) {
            am.cancel(pi)
            pi.cancel()
        }
    }

    private fun computeNextTriggerMs(obj: JSONObject, fromMs: Long): Long {
        val hour = obj.optInt("hour", 8).coerceIn(0, 23)
        val minute = obj.optInt("minute", 0).coerceIn(0, 59)
        val freq = obj.optString("frequencyType", "daily")
        val targetMs = obj.optLong("targetDateMs", 0L)

        if (freq == "once") {
            val c = Calendar.getInstance().apply {
                timeInMillis = if (targetMs > 0L) targetMs else fromMs
                set(Calendar.HOUR_OF_DAY, hour)
                set(Calendar.MINUTE, minute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            return if (c.timeInMillis > fromMs) c.timeInMillis else 0L
        }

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

        if (freq == "weeklyDays") {
            val arr = obj.optJSONArray("specificWeekdays")
            val allowed = mutableSetOf<Int>()
            if (arr != null) {
                for (i in 0 until arr.length()) {
                    allowed.add(arr.optInt(i))
                }
            }
            if (allowed.isNotEmpty()) {
                for (i in 0 until 8) {
                    if (allowed.contains(isoWeekday(cal))) {
                        return cal.timeInMillis
                    }
                    cal.add(Calendar.DAY_OF_YEAR, 1)
                }
            }
        } else if (freq == "everyXDays") {
            val step = obj.optInt("everyXDays", 1).coerceAtLeast(1)
            if (step > 1 && targetMs > 0L) {
                val base = Calendar.getInstance().apply {
                    timeInMillis = targetMs
                    set(Calendar.HOUR_OF_DAY, hour)
                    set(Calendar.MINUTE, minute)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                while (base.timeInMillis <= fromMs) {
                    base.add(Calendar.DAY_OF_YEAR, step)
                }
                return base.timeInMillis
            }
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

    private fun stableAlarmId(key: String): Int =
        30_000 + (key.hashCode() and 0x7FFFFFFF) % 40_000
}
