package com.almulim.app.al_mulim

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs

/** ودجت العد التنازلي؛ يقرأ ما يكتبه Flutter في SharedPreferences. */
class CountdownWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids)
    }

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, CountdownWidget::class.java),
            )
            render(context, manager, ids)
        }

        private fun render(context: Context, manager: AppWidgetManager, ids: IntArray) {
            if (ids.isEmpty()) return
            val prefs = context.getSharedPreferences(
                "FlutterSharedPreferences",
                Context.MODE_PRIVATE,
            )
            val title = prefs.getString("flutter.countdown_widget_title", "") ?: ""
            val days = daysUntil(prefs.getString("flutter.countdown_widget_date", "") ?: "")

            val views = RemoteViews(context.packageName, R.layout.countdown_widget)
            views.setTextViewText(
                R.id.countdown_title,
                if (days == null) "اختر عداداً من التطبيق" else title,
            )
            views.setTextViewText(R.id.countdown_days, days?.let { abs(it).toString() } ?: "—")
            views.setTextViewText(
                R.id.countdown_unit,
                when {
                    days == null -> ""
                    days == 0L -> "اليوم الموعود"
                    days < 0 -> "يوماً مضت"
                    else -> "يوماً باقية"
                },
            )
            views.setOnClickPendingIntent(
                R.id.countdown_root,
                PendingIntent.getActivity(
                    context,
                    0,
                    Intent(context, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            manager.updateAppWidget(ids, views)
        }

        // التاريخان في UTC حتى لا يُنقص التوقيت الصيفي يوماً
        private fun daysUntil(key: String): Long? {
            val format = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            format.timeZone = TimeZone.getTimeZone("UTC")
            val target = runCatching { format.parse(key) }.getOrNull() ?: return null
            val now = Calendar.getInstance()
            val today = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
                clear()
                set(now[Calendar.YEAR], now[Calendar.MONTH], now[Calendar.DAY_OF_MONTH])
            }
            return (target.time - today.timeInMillis) / 86_400_000L
        }
    }
}
