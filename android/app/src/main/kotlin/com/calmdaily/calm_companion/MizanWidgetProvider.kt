package com.calmdaily.calm_companion

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MizanWidgetProvider : AppWidgetProvider() {

    companion object {
        const val PREFS_WIDGET = "mizan_widget_prefs"
        const val KEY_SELECTED_PERIOD = "selected_period"

        const val ACTION_FILTER_PERIOD = "com.calmdaily.calm_companion.ACTION_FILTER_PERIOD"
        const val ACTION_REFRESH = "com.calmdaily.calm_companion.ACTION_REFRESH"
        const val ACTION_TOGGLE_HABIT = "com.calmdaily.calm_companion.ACTION_TOGGLE_HABIT"

        const val EXTRA_PERIOD = "extra_period"
        const val EXTRA_HABIT_ID = "extra_habit_id"

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, MizanWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            for (id in ids) {
                updateAppWidget(context, manager, id)
            }
            manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_habits_list)
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences(PREFS_WIDGET, Context.MODE_PRIVATE)
            val selectedPeriod = prefs.getString(KEY_SELECTED_PERIOD, "all") ?: "all"

            val views = RemoteViews(context.packageName, R.layout.mizan_widget_layout)

            // Period glowing circles with active selection ring
            views.setInt(
                R.id.btn_period_morning,
                "setBackgroundResource",
                if (selectedPeriod == "morning") R.drawable.glow_morning_active else R.drawable.glow_morning
            )
            views.setInt(
                R.id.btn_period_afternoon,
                "setBackgroundResource",
                if (selectedPeriod == "afternoon") R.drawable.glow_afternoon_active else R.drawable.glow_afternoon
            )
            views.setInt(
                R.id.btn_period_evening,
                "setBackgroundResource",
                if (selectedPeriod == "evening") R.drawable.glow_evening_active else R.drawable.glow_evening
            )

            val label = when (selectedPeriod) {
                "morning" -> "الصباح"
                "afternoon" -> "الظهر"
                "evening" -> "المساء"
                else -> "ميزان 360"
            }
            views.setTextViewText(R.id.widget_period_label, label)

            // Wire period clicks
            views.setOnClickPendingIntent(
                R.id.btn_period_morning,
                periodPendingIntent(context, "morning", 101)
            )
            views.setOnClickPendingIntent(
                R.id.btn_period_afternoon,
                periodPendingIntent(context, "afternoon", 102)
            )
            views.setOnClickPendingIntent(
                R.id.btn_period_evening,
                periodPendingIntent(context, "evening", 103)
            )

            // Wire refresh button
            val refreshIntent = Intent(context, MizanWidgetProvider::class.java).apply {
                action = ACTION_REFRESH
            }
            val refreshPending = PendingIntent.getBroadcast(
                context,
                104,
                refreshIntent,
                immutableFlags()
            )
            views.setOnClickPendingIntent(R.id.btn_widget_refresh, refreshPending)

            // Wire RemoteViewsService for scrollable ListView
            val serviceIntent = Intent(context, MizanWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            @Suppress("DEPRECATION")
            views.setRemoteAdapter(R.id.widget_habits_list, serviceIntent)
            views.setEmptyView(R.id.widget_habits_list, R.id.widget_empty_text)

            // PendingIntentTemplate for ListView item clicks (must be FLAG_MUTABLE on Android 12+)
            val toggleTemplate = Intent(context, MizanWidgetProvider::class.java).apply {
                action = ACTION_TOGGLE_HABIT
            }
            val mutableFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val templatePending = PendingIntent.getBroadcast(
                context,
                105,
                toggleTemplate,
                mutableFlags
            )
            views.setPendingIntentTemplate(R.id.widget_habits_list, templatePending)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        private fun periodPendingIntent(
            context: Context,
            period: String,
            requestCode: Int
        ): PendingIntent {
            val intent = Intent(context, MizanWidgetProvider::class.java).apply {
                action = ACTION_FILTER_PERIOD
                putExtra(EXTRA_PERIOD, period)
            }
            return PendingIntent.getBroadcast(context, requestCode, intent, immutableFlags())
        }

        private fun immutableFlags(): Int {
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
        appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetIds, R.id.widget_habits_list)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_FILTER_PERIOD -> {
                val period = intent.getStringExtra(EXTRA_PERIOD) ?: return
                val prefs = context.getSharedPreferences(PREFS_WIDGET, Context.MODE_PRIVATE)
                val current = prefs.getString(KEY_SELECTED_PERIOD, "all") ?: "all"
                val next = if (current == period) "all" else period
                prefs.edit().putString(KEY_SELECTED_PERIOD, next).apply()
                updateAllWidgets(context)
            }

            ACTION_REFRESH -> {
                updateAllWidgets(context)
            }

            ACTION_TOGGLE_HABIT -> {
                val habitId = intent.getStringExtra(EXTRA_HABIT_ID) ?: return
                toggleHabitInFlutterPrefs(context, habitId)
                updateAllWidgets(context)
            }
        }
    }

    private fun toggleHabitInFlutterPrefs(context: Context, habitId: String) {
        val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val prefix = flutterPrefs.getString("flutter.active_prefix", "guest_") ?: "guest_"
        val key = "flutter.${prefix}mizan_habits_v4"
        val raw = flutterPrefs.getString(key, null) ?: return

        val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                if (obj.optString("id") != habitId) continue

                val completedDates = obj.optJSONArray("completedDates") ?: JSONArray()
                var alreadyDoneIndex = -1
                for (j in 0 until completedDates.length()) {
                    if (completedDates.optString(j) == todayKey) {
                        alreadyDoneIndex = j
                        break
                    }
                }

                val isMeasurable = obj.optBoolean("isMeasurable", false)
                val targetValue = obj.optInt("targetValue", 1)
                val progressObj = obj.optJSONObject("dailyProgress") ?: JSONObject()

                if (alreadyDoneIndex >= 0) {
                    val updated = JSONArray()
                    for (j in 0 until completedDates.length()) {
                        if (j != alreadyDoneIndex) updated.put(completedDates.get(j))
                    }
                    obj.put("completedDates", updated)
                    if (isMeasurable) {
                        progressObj.put(todayKey, 0)
                        obj.put("dailyProgress", progressObj)
                    }
                } else {
                    completedDates.put(todayKey)
                    obj.put("completedDates", completedDates)
                    if (isMeasurable && targetValue > 0) {
                        progressObj.put(todayKey, targetValue)
                        obj.put("dailyProgress", progressObj)
                    }
                }
                break
            }
            flutterPrefs.edit().putString(key, arr.toString()).apply()
        } catch (_: Exception) {
        }
    }
}
