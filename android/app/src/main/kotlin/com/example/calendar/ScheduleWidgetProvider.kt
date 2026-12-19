package com.example.calendar

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/** Calendar navigation is local to each widget; opening a day resumes the workspace. */
class ScheduleWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { render(context, manager, it) }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager,
        id: Int, options: Bundle) {
        render(context, manager, id)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val edit = WidgetIntents.preferences(context).edit()
        ids.forEach { edit.remove("calendar_$it").remove("month_$it") }
        edit.apply()
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action != WidgetIntents.NAVIGATE) return
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        val manager = AppWidgetManager.getInstance(context)
        if (id !in manager.getAppWidgetIds(ComponentName(context, javaClass))) return
        val prefs = WidgetIntents.preferences(context)
        val calendars = WidgetIntents.snapshot(context).optJSONArray("calendars")
        val edit = prefs.edit()
        when (intent.getStringExtra("command")) {
            "calendar" -> {
                val ids = listOf("") + (0 until (calendars?.length() ?: 0))
                    .map { calendars!!.getJSONObject(it).getString("id") }
                val index = ids.indexOf(prefs.getString("calendar_$id", "")).coerceAtLeast(0)
                edit.putString("calendar_$id", ids[(index + 1) % ids.size])
            }
            "previous" -> edit.putInt("month_$id", (prefs.getInt("month_$id", 0) - 1).coerceAtLeast(-120))
            "next" -> edit.putInt("month_$id", (prefs.getInt("month_$id", 0) + 1).coerceAtMost(120))
            "today" -> edit.putInt("month_$id", 0)
        }
        edit.apply()
        render(context, manager, id)
    }

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(ComponentName(context, ScheduleWidgetProvider::class.java))
                .forEach { render(context, manager, it) }
            CaptureWidgetProvider.refresh(context)
        }

        private fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val prefs = WidgetIntents.preferences(context)
            val data = WidgetIntents.snapshot(context)
            val calendars = data.optJSONArray("calendars")
            var selected = prefs.getString("calendar_$id", "") ?: ""
            val selectedCalendar = (0 until (calendars?.length() ?: 0))
                .map { calendars!!.getJSONObject(it) }.firstOrNull { it.optString("id") == selected }
            if (selectedCalendar == null) selected = ""
            val now = Calendar.getInstance()
            val month = Calendar.getInstance().apply {
                set(Calendar.DAY_OF_MONTH, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                add(Calendar.MONTH, prefs.getInt("month_$id", 0))
            }
            val end = (month.clone() as Calendar).apply { add(Calendar.MONTH, 1) }
            val raw = data.optJSONArray("events")
            val events = (0 until (raw?.length() ?: 0)).map { raw!!.getJSONObject(it) }
                .filter { selected.isEmpty() || it.optString("calendarId") == selected }
                .filter { it.optLong("start") < end.timeInMillis && it.optLong("end") > month.timeInMillis }
                .sortedBy { it.optLong("start") }
            val views = RemoteViews(context.packageName, R.layout.schedule_widget_calendar)
            val calendarName = selectedCalendar?.optString("name") ?: context.getString(R.string.widget_all_calendars)
            views.setTextViewText(R.id.widget_calendar_name, "$calendarName ▾")
            views.setContentDescription(R.id.widget_calendar_name, "$calendarName. Switch calendar")
            views.setTextViewText(R.id.widget_month, SimpleDateFormat("MMMM yyyy", Locale.getDefault()).format(month.time))
            views.setOnClickPendingIntent(R.id.widget_calendar_name, WidgetIntents.navigate(context, id, "calendar"))
            views.setOnClickPendingIntent(R.id.widget_previous, WidgetIntents.navigate(context, id, "previous"))
            views.setOnClickPendingIntent(R.id.widget_next_month, WidgetIntents.navigate(context, id, "next"))
            views.setOnClickPendingIntent(R.id.widget_month, WidgetIntents.navigate(context, id, "today"))
            views.setOnClickPendingIntent(R.id.widget_new_event, WidgetIntents.launch(context, "add", id, selected))
            views.setOnClickPendingIntent(R.id.widget_status, WidgetIntents.launch(context, "calendar", id, selected))
            views.removeAllViews(R.id.widget_weeks)
            val cells = intArrayOf(R.id.day_0, R.id.day_1, R.id.day_2, R.id.day_3, R.id.day_4, R.id.day_5, R.id.day_6)
            // Monday-first grid; local Calendar arithmetic handles DST and month boundaries.
            val first = (month.get(Calendar.DAY_OF_WEEK) + 5) % 7
            val count = month.getActualMaximum(Calendar.DAY_OF_MONTH)
            for (week in 0 until (first + count + 6) / 7) {
                val row = RemoteViews(context.packageName, R.layout.schedule_widget_week)
                for (column in 0..6) {
                    val day = week * 7 + column - first + 1
                    val cell = cells[column]
                    if (day !in 1..count) {
                        row.setTextViewText(cell, "")
                        continue
                    }
                    val date = (month.clone() as Calendar).apply { set(Calendar.DAY_OF_MONTH, day) }
                    val next = (date.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, 1) }
                    val hasEvents = events.any { it.optLong("start") < next.timeInMillis && it.optLong("end") > date.timeInMillis }
                    val today = date.get(Calendar.YEAR) == now.get(Calendar.YEAR) &&
                        date.get(Calendar.DAY_OF_YEAR) == now.get(Calendar.DAY_OF_YEAR)
                    row.setTextViewText(cell, "$day${if (hasEvents) " •" else ""}")
                    row.setTextColor(cell, if (today) 0xFFA99BFF.toInt() else 0xFFF5F5F7.toInt())
                    row.setContentDescription(cell, SimpleDateFormat("EEEE, MMMM d", Locale.getDefault()).format(date.time) +
                        if (hasEvents) ", has events" else ", no events in preview")
                    val dateText = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(date.time)
                    row.setOnClickPendingIntent(cell, WidgetIntents.launch(context, "calendar", id, selected, dateText))
                }
                views.addView(R.id.widget_weeks, row)
            }
            val heightKey = if (context.resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT)
                AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT
            val height = manager.getAppWidgetOptions(id).getInt(heightKey, 250)
            val agenda = events.filter { it.optLong("end") > now.timeInMillis || prefs.getInt("month_$id", 0) != 0 }
                .take(if (height >= 400) 5 else 3)
                .joinToString("\n") {
                    val format = if (it.optBoolean("allDay")) "d MMM" else "d MMM HH:mm"
                    "${SimpleDateFormat(format, Locale.getDefault()).format(java.util.Date(it.optLong("start")))}  ${it.optString("title")}"
                }
            views.setViewVisibility(R.id.widget_calendar_agenda,
                if (height >= 330 && data.optBoolean("shareDetails")) View.VISIBLE else View.GONE)
            views.setTextViewText(R.id.widget_calendar_agenda, agenda.ifEmpty { context.getString(R.string.widget_no_events) })
            views.setOnClickPendingIntent(R.id.widget_calendar_agenda, WidgetIntents.launch(context, "calendar", id, selected))
            val status = when {
                !data.optBoolean("signedIn") -> context.getString(R.string.widget_sign_in)
                data.optBoolean("syncError") -> "Sync unavailable · Tap to retry"
                !data.optBoolean("shareDetails") -> context.getString(R.string.widget_enable_details)
                else -> {
                    val updated = SimpleDateFormat("d MMM HH:mm", Locale.getDefault())
                        .format(java.util.Date(prefs.getLong("updatedAt", 0)))
                    val label = when {
                        data.optBoolean("limited") -> "Partial preview"
                        data.optBoolean("fromCache") -> "Cached"
                        else -> "Updated"
                    }
                    "$label $updated · Tap to sync"
                }
            }
            views.setTextViewText(R.id.widget_status, status)
            manager.updateAppWidget(id, views)
        }
    }
}

/** Explicit intents keep widget instances and day taps independent. */
internal object WidgetIntents {
    const val NAVIGATE = "com.example.calendar.WIDGET_NAVIGATE"
    fun preferences(context: Context) = context.getSharedPreferences("scheduler_widget", Context.MODE_PRIVATE)
    fun snapshot(context: Context): JSONObject = try {
        JSONObject(preferences(context).getString("snapshot", "{}") ?: "{}")
    } catch (_: Exception) { JSONObject() }

    fun launch(context: Context, action: String, id: Int, calendar: String = "", date: String = ""): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setData(Uri.Builder().scheme("autoscheduler").authority("widget")
                .appendPath("$id").appendPath(action).appendPath(calendar).appendPath(date).build())
            .putExtra("scheduler_action", action)
            .putExtra("scheduler_calendar", calendar)
            .putExtra("scheduler_date", date)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun navigate(context: Context, id: Int, command: String): PendingIntent {
        val intent = Intent(context, ScheduleWidgetProvider::class.java)
            .setAction(NAVIGATE)
            .setData(Uri.parse("autoscheduler://navigate/$id/$command"))
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            .putExtra("command", command)
        return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
}
