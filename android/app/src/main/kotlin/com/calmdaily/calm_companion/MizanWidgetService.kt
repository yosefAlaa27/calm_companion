package com.calmdaily.calm_companion

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import androidx.annotation.Keep
import org.json.JSONArray

@Keep
class MizanWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return MizanWidgetRemoteViewsFactory(applicationContext)
    }
}

private data class WidgetHabitItem(
    val id: String,
    val iconKey: String,
    val accentColor: Int?,
    val name: String,
    val done: Boolean,
    val streak: Int
)

private class MizanWidgetRemoteViewsFactory(
    private val context: Context
) : RemoteViewsService.RemoteViewsFactory {

    private val items = mutableListOf<WidgetHabitItem>()
    private var isLightTheme = false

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
        isLightTheme = MizanWidgetProvider.getWidgetColorTheme(context) == "lightBlue"

        val rawSnapshot = try {
            val flutterPrefs = context.getSharedPreferences(
                "FlutterSharedPreferences",
                Context.MODE_PRIVATE
            )
            flutterPrefs.getString("flutter.widget_snapshot", null)
        } catch (_: Exception) {
            null
        }
        if (rawSnapshot.isNullOrBlank()) return

        try {
            val arr = JSONArray(rawSnapshot)
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                if (selectedPeriod != "all") {
                    val periods = obj.optJSONArray("periods")
                    val singlePeriod = obj.optString("period", "")
                    var matched = false
                    if (periods != null && periods.length() > 0) {
                        for (j in 0 until periods.length()) {
                            if (periods.optString(j) == selectedPeriod) {
                                matched = true
                                break
                            }
                        }
                    } else if (singlePeriod == selectedPeriod) {
                        matched = true
                    }
                    if (!matched) continue
                }

                val accentObj = if (obj.has("accentColor") && !obj.isNull("accentColor")) {
                    obj.optInt("accentColor")
                } else {
                    null
                }

                items.add(
                    WidgetHabitItem(
                        id = obj.optString("id"),
                        iconKey = obj.optString("iconKey", "check").ifEmpty { "check" },
                        accentColor = accentObj,
                        name = obj.optString("name", ""),
                        done = obj.optBoolean("done", false),
                        streak = obj.optInt("streak", 0)
                    )
                )
            }
        } catch (_: Exception) {
        }
    }

    private fun resolveIconRes(iconKey: String): Int =
        HabitIconMapper.resolveDrawable(iconKey)

    private fun adaptTintForWidget(rawColor: Int?, defaultColor: Int): Int {
        if (rawColor == null) return defaultColor
        val hsv = FloatArray(3)
        Color.colorToHSV(rawColor, hsv)
        if (isLightTheme) {
            // Ensure readable contrast on #DCEBFF light blue background
            if (hsv[2] > 0.65f) hsv[2] = 0.65f
            return Color.HSVToColor(hsv)
        } else {
            // Ensure readable visibility on dark #1C1C1E / #0F1B33 backgrounds
            if (hsv[2] < 0.72f) hsv[2] = 0.85f
            return Color.HSVToColor(hsv)
        }
    }

    override fun onDestroy() {
        items.clear()
    }

    override fun getCount(): Int = items.size

    override fun getViewAt(position: Int): RemoteViews {
        val rv = RemoteViews(context.packageName, R.layout.mizan_widget_item)
        if (position < 0 || position >= items.size) return rv
        val item = items[position]

        val textColor = if (isLightTheme) {
            Color.parseColor("#FF0F172A")
        } else {
            Color.parseColor("#FFFFFFFF")
        }
        val streakPillBg = if (isLightTheme) {
            R.drawable.widget_streak_pill_light
        } else {
            R.drawable.widget_streak_pill_dark
        }

        rv.setImageViewResource(R.id.widget_item_icon, resolveIconRes(item.iconKey))
        val iconTint = adaptTintForWidget(item.accentColor, textColor)
        rv.setInt(R.id.widget_item_icon, "setColorFilter", iconTint)

        rv.setTextViewText(R.id.widget_item_title, item.name)
        rv.setTextColor(R.id.widget_item_title, textColor)

        rv.setTextViewText(R.id.widget_item_streak, "🔥 ${item.streak}")
        rv.setTextColor(R.id.widget_item_streak, textColor)
        rv.setInt(R.id.widget_item_streak, "setBackgroundResource", streakPillBg)

        rv.setImageViewResource(
            R.id.widget_item_check,
            if (item.done) R.drawable.widget_checkbox_checked else R.drawable.widget_checkbox_unchecked
        )

        val toggleFillIn = Intent().apply {
            putExtra(MizanWidgetProvider.EXTRA_ITEM_ACTION, "toggle")
            putExtra(MizanWidgetProvider.EXTRA_HABIT_ID, item.id)
        }
        rv.setOnClickFillInIntent(R.id.widget_item_check, toggleFillIn)

        val openFillIn = Intent().apply {
            putExtra(MizanWidgetProvider.EXTRA_ITEM_ACTION, "open")
            putExtra(MizanWidgetProvider.EXTRA_HABIT_ID, item.id)
        }
        rv.setOnClickFillInIntent(R.id.widget_item_title, openFillIn)

        return rv
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long {
        if (position < 0 || position >= items.size) return position.toLong()
        return items[position].id.hashCode().toLong()
    }

    override fun hasStableIds(): Boolean = true
}
