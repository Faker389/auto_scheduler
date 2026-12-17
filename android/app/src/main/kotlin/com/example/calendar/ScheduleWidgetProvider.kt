package com.example.calendar

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.RemoteViews

/** A user-activated handoff to foreground capture; never records in background. */
class ScheduleWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { render(context, manager, it) }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager,
        id: Int, options: Bundle) {
        render(context, manager, id)
    }

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(ComponentName(context, ScheduleWidgetProvider::class.java))
                .forEach { render(context, manager, it) }
        }

        private fun launch(context: Context, action: String, requestCode: Int): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .setAction("com.example.calendar.$action")
                .putExtra("scheduler_action", action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(context, requestCode, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        private fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val preferences = context.getSharedPreferences("scheduler_widget", Context.MODE_PRIVATE)
            val width = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            val views = RemoteViews(context.packageName,
                if (width >= 250) R.layout.schedule_widget_medium else R.layout.schedule_widget_small)
            views.setTextViewText(R.id.widget_next, preferences.getString("title", "Open Auto Scheduler to sync"))
            if (width >= 250) {
                views.setTextViewText(R.id.widget_agenda, preferences.getString("agenda", ""))
                views.setOnClickPendingIntent(R.id.widget_add, launch(context, "add", 2))
            }
            views.setOnClickPendingIntent(R.id.widget_mic, launch(context, "voice", 1))
            views.setOnClickPendingIntent(R.id.widget_next, launch(context, "calendar", 3))
            manager.updateAppWidget(id, views)
        }
    }
}
