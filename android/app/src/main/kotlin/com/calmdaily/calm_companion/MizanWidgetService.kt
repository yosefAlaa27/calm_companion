package com.calmdaily.calm_companion

import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

class MizanWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return MizanWidgetRemoteViewsFactory(applicationContext)
    }
}

private data class WidgetHabitItem(
    val id: String,
    val title: String,
    val isDone: Boolean
)

private class MizanWidgetRemoteViewsFactory(
    private val context: Context
) : RemoteViewsService.RemoteViewsFactory {

    private val items = mutableListOf<WidgetHabitItem>()

    override fun onCreate() {}

    override fun onDataSetChanged() {
        items.clear()
        val widgetPrefs = context.getSharedPreferences(
            MizanWidgetProvider.PREFS_WIDGET,
            Context.MODE_PRIVATE
        )
        val selectedPeriod = widgetPrefs.getString(
            MizanWidgetProvider.KEY_SELECTED_PERIOD,
            "all"
        ) ?: "all"

        val flutterPrefs = context.getSharedPreferences(
            "FlutterSharedPreferences",
            Context.MODE_PRIVATE
        )
        val prefix = flutterPrefs.getString("flutter.active_prefix", "guest_") ?: "guest_"
        val raw = flutterPrefs.getString("flutter.${prefix}mizan_habits_v4", null) ?: return

        val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        val cal = Calendar.getInstance()
        val calDay = cal.get(Calendar.DAY_OF_WEEK)
        // Dart weekday: Mon=1 .. Sun=7
        val dartWeekday = if (calDay == Calendar.SUNDAY) 7 else calDay - 1

        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                if (!isDueToday(obj, todayKey, dartWeekday)) continue
                if (selectedPeriod != "all" && !matchesPeriod(obj, selectedPeriod)) continue

                val id = obj.optString("id")
                val title = obj.optString("title")
                val isDone = isCompletedToday(obj, todayKey)
                items.add(WidgetHabitItem(id = id, title = title, isDone = isDone))
            }
        } catch (_: Exception) {
        }
    }

    private fun isDueToday(obj: JSONObject, todayKey: String, dartWeekday: Int): Boolean {
        return when (obj.optString("frequencyType", "daily")) {
            "once" -> obj.optString("targetDate", "").startsWith(todayKey)
            "weeklyDays" -> {
                val days = obj.optJSONArray("specificWeekdays") ?: return true
                for (i in 0 until days.length()) {
                    if (days.optInt(i) == dartWeekday) return true
                }
                false
            }
            else -> true
        }
    }

    private fun matchesPeriod(obj: JSONObject, selectedPeriod: String): Boolean {
        val periods = obj.optJSONArray("periods") ?: return selectedPeriod == "morning"
        for (i in 0 until periods.length()) {
            if (periods.optString(i) == selectedPeriod) return true
        }
        return false
    }

    private fun isCompletedToday(obj: JSONObject, todayKey: String): Boolean {
        val isMeasurable = obj.optBoolean("isMeasurable", false)
        val targetVal = obj.optInt("targetValue", 0)
        if (isMeasurable && targetVal > 0) {
            val progress = obj.optJSONObject("dailyProgress")
            if (progress != null && progress.optInt(todayKey, 0) >= targetVal) {
                return true
            }
        }
        val dates = obj.optJSONArray("completedDates") ?: return false
        for (i in 0 until dates.length()) {
            if (dates.optString(i) == todayKey) return true
        }
        return false
    }

    override fun onDestroy() {
        items.clear()
    }

    override fun getCount(): Int = items.size

    override fun getViewAt(position: Int): RemoteViews {
        val rv = RemoteViews(context.packageName, R.layout.mizan_widget_item)
        if (position < 0 || position >= items.size) return rv
        val item = items[position]

        rv.setTextViewText(R.id.widget_item_check, if (item.isDone) "✓" else "○")
        rv.setTextViewText(R.id.widget_item_title, item.title)

        val fillIn = Intent().apply {
            putExtra(MizanWidgetProvider.EXTRA_HABIT_ID, item.id)
        }
        rv.setOnClickFillInIntent(R.id.widget_item_root, fillIn)
        return rv
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long = position.toLong()

    override fun hasStableIds(): Boolean = true
}
