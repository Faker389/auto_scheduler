package com.example.calendar

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.widget.RemoteViews

/** RemoteViews cannot host an EditText: these controls open foreground capture. */
class CaptureWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { render(context, manager, it) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle
    ) = render(context, manager, id)

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(ComponentName(context, CaptureWidgetProvider::class.java))
                .forEach { render(context, manager, it) }
        }

        private fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val views = RemoteViews(context.packageName, R.layout.schedule_widget_capture)
            views.setOnClickPendingIntent(R.id.widget_prompt, WidgetIntents.launch(context, "capture", id))
            views.setOnClickPendingIntent(R.id.widget_send, WidgetIntents.launch(context, "capture", id))
            views.setOnClickPendingIntent(R.id.widget_mic, WidgetIntents.launch(context, "voice", id))
            manager.updateAppWidget(id, views)
        }
    }
}
