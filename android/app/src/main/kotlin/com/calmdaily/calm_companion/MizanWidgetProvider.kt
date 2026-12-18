package com.calmdaily.calm_companion

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.widget.RemoteViews
import androidx.annotation.Keep
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Keep
class MizanWidgetProvider : AppWidgetProvider() {

    companion object {
        const val PREFS_WIDGET = "mizan_widget_prefs"
        const val KEY_SELECTED_PERIOD = "selected_period"
        const val KEY_PENDING_TOGGLES = "pending_widget_toggles"

        const val ACTION_FILTER_PERIOD = "com.calmdaily.calm_companion.ACTION_FILTER_PERIOD"
        const val ACTION_REFRESH = "com.calmdaily.calm_companion.ACTION_REFRESH"
        const val ACTION_WIDGET_ITEM_CLICK = "com.calmdaily.calm_companion.ACTION_WIDGET_ITEM_CLICK"

        const val EXTRA_PERIOD = "extra_period"
        const val EXTRA_HABIT_ID = "extra_habit_id"
        const val EXTRA_ITEM_ACTION = "extra_item_action"

        fun getWidgetColorTheme(context: Context): String {
            return try {
                val flutterPrefs = context.getSharedPreferences(
                    "FlutterSharedPreferences",
                    Context.MODE_PRIVATE
                )
                flutterPrefs.getString("flutter.widget_color", "black") ?: "black"
            } catch (_: Exception) {
                "black"
            }
        }

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, MizanWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            for (id in ids) {
                updateAppWidget(context, manager, id)
            }
            try {
                manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_habits_list)
            } catch (_: Exception) {
            }
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val views = RemoteViews(context.packageName, R.layout.mizan_widget_layout)
            try {
                val prefs = context.getSharedPreferences(PREFS_WIDGET, Context.MODE_PRIVATE)
                val selectedPeriod = prefs.getString(KEY_SELECTED_PERIOD, "all") ?: "all"
                val colorTheme = getWidgetColorTheme(context)
                val isLight = colorTheme == "lightBlue"

                val bgRes = when (colorTheme) {
                    "darkBlue" -> R.drawable.widget_bg_dark_blue
                    "lightBlue" -> R.drawable.widget_bg_light_blue
                    else -> R.drawable.widget_bg_black
                }
                views.setInt(R.id.widget_root, "setBackgroundResource", bgRes)

                val activeTint = if (isLight) {
                    Color.argb(255, 15, 23, 42)
                } else {
                    Color.argb(255, 255, 255, 255)
                }
                val dimmedTint = if (isLight) {
                    Color.argb(115, 15, 23, 42)
                } else {
                    Color.argb(120, 255, 255, 255)
                }
                val refreshTint = if (isLight) {
                    Color.argb(190, 15, 23, 42)
                } else {
                    Color.argb(190, 255, 255, 255)
                }
                val emptyTextColor = if (isLight) {
                    Color.parseColor("#FF475569")
                } else {
                    Color.parseColor("#FFA1A1AA")
                }
                views.setTextColor(R.id.widget_empty_text, emptyTextColor)

                val pillDrawable = if (isLight) {
                    R.drawable.widget_period_pill_light
                } else {
                    R.drawable.widget_period_pill_dark
                }

                fun stylePeriodIcon(viewId: Int, periodKey: String) {
                    val active = selectedPeriod == periodKey
                    views.setInt(
                        viewId,
                        "setBackgroundResource",
                        if (active) pillDrawable else 0
                    )
                    views.setInt(
                        viewId,
                        "setColorFilter",
                        if (active) activeTint else dimmedTint
                    )
                }

                stylePeriodIcon(R.id.btn_period_morning, "morning")
                stylePeriodIcon(R.id.btn_period_afternoon, "afternoon")
                stylePeriodIcon(R.id.btn_period_evening, "evening")

                views.setInt(R.id.btn_widget_refresh, "setColorFilter", refreshTint)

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

                val serviceIntent = Intent(context, MizanWidgetService::class.java).apply {
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                    putExtra(EXTRA_PERIOD, selectedPeriod)
                    data = Uri.parse("mizan://widget/$appWidgetId/$selectedPeriod")
                }
                @Suppress("DEPRECATION")
                views.setRemoteAdapter(R.id.widget_habits_list, serviceIntent)
                views.setEmptyView(R.id.widget_habits_list, R.id.widget_empty_text)

                val launchIntent = context.packageManager
                    .getLaunchIntentForPackage(context.packageName)
                    ?.apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    }
                    ?: Intent(context, MainActivity::class.java).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    }
                val openAppPending = PendingIntent.getActivity(
                    context,
                    106,
                    launchIntent,
                    immutableFlags()
                )
                views.setOnClickPendingIntent(R.id.widget_empty_text, openAppPending)

                val clickTemplate = Intent(context, MizanWidgetProvider::class.java).apply {
                    action = ACTION_WIDGET_ITEM_CLICK
                }
                val mutableFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                } else {
                    PendingIntent.FLAG_UPDATE_CURRENT
                }
                val templatePending = PendingIntent.getBroadcast(
                    context,
                    105,
                    clickTemplate,
                    mutableFlags
                )
                views.setPendingIntentTemplate(R.id.widget_habits_list, templatePending)
            } catch (_: Exception) {
            }

            try {
                appWidgetManager.updateAppWidget(appWidgetId, views)
            } catch (_: Exception) {
                appWidgetManager.updateAppWidget(
                    appWidgetId,
                    RemoteViews(context.packageName, R.layout.mizan_widget_layout)
                )
            }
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

        fun consumePendingToggles(context: Context): List<Map<String, String>> {
            val prefs = context.getSharedPreferences(PREFS_WIDGET, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_PENDING_TOGGLES, null) ?: return emptyList()
            prefs.edit().remove(KEY_PENDING_TOGGLES).apply()
            val out = mutableListOf<Map<String, String>>()
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    out.add(
                        mapOf(
                            "id" to obj.optString("id"),
                            "date" to obj.optString("date")
                        )
                    )
                }
            } catch (_: Exception) {
            }
            return out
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
        try {
            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetIds, R.id.widget_habits_list)
        } catch (_: Exception) {
        }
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

            ACTION_WIDGET_ITEM_CLICK -> {
                val itemAction = intent.getStringExtra(EXTRA_ITEM_ACTION) ?: "toggle"
                if (itemAction == "open") {
                    val launchIntent = Intent(context, MainActivity::class.java).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    }
                    try {
                        context.startActivity(launchIntent)
                    } catch (_: Exception) {
                    }
                    return
                }
                val habitId = intent.getStringExtra(EXTRA_HABIT_ID) ?: return
                toggleSnapshotAndRecordPending(context, habitId)
                updateAllWidgets(context)
            }
        }
    }

    private fun toggleSnapshotAndRecordPending(context: Context, habitId: String) {
        val flutterPrefs = context.getSharedPreferences(
            "FlutterSharedPreferences",
            Context.MODE_PRIVATE
        )
        val rawSnapshot = flutterPrefs.getString("flutter.widget_snapshot", null) ?: return
        val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

        try {
            val arr = JSONArray(rawSnapshot)
            val list = mutableListOf<JSONObject>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                if (!obj.has("orderIndex")) {
                    obj.put("orderIndex", i)
                }
                if (obj.optString("id") == habitId) {
                    val wasDone = obj.optBoolean("done", false)
                    val streak = obj.optInt("streak", 0)
                    obj.put("done", !wasDone)
                    obj.put(
                        "streak",
                        if (!wasDone) streak + 1 else maxOf(0, streak - 1)
                    )
                }
                list.add(obj)
            }
            // Global rule: completed habits move immediately to the bottom while
            // preserving exact app orderIndex within incomplete and completed groups.
            list.sortWith(compareBy<JSONObject>({ it.optBoolean("done", false) }, { it.optInt("orderIndex", 0) }))
            val sortedArr = JSONArray()
            for (o in list) sortedArr.put(o)
            flutterPrefs.edit().putString("flutter.widget_snapshot", sortedArr.toString()).apply()

            val widgetPrefs = context.getSharedPreferences(PREFS_WIDGET, Context.MODE_PRIVATE)
            val existingRaw = widgetPrefs.getString(KEY_PENDING_TOGGLES, "[]") ?: "[]"
            val pendingArr = JSONArray(existingRaw)
            pendingArr.put(
                JSONObject().apply {
                    put("id", habitId)
                    put("date", todayKey)
                }
            )
            widgetPrefs.edit().putString(KEY_PENDING_TOGGLES, pendingArr.toString()).apply()
        } catch (_: Exception) {
        }
    }
}
