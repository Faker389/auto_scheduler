package com.example.calendar

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.os.Build

class MainActivity : FlutterActivity() {
    private var widgetChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "auto_scheduler/widgets")
        widgetChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeLaunchAction" -> {
                    val action = intent.getStringExtra("scheduler_action")
                    val payload = action?.let { mapOf(
                        "action" to it,
                        "calendarId" to intent.getStringExtra("scheduler_calendar"),
                        "date" to intent.getStringExtra("scheduler_date")
                    ) }
                    intent.removeExtra("scheduler_action")
                    intent.removeExtra("scheduler_calendar")
                    intent.removeExtra("scheduler_date")
                    result.success(payload)
                }
                "update" -> {
                    val snapshot = call.argument<String>("snapshot") ?: "{}"
                    val uid = call.argument<String>("uid") ?: ""
                    val prefs = WidgetIntents.preferences(this)
                    val edit = prefs.edit()
                    if (prefs.getString("uid", "") != uid) edit.clear()
                    edit.remove("title").remove("agenda")
                        .putString("uid", uid).putString("snapshot", snapshot)
                        .putLong("updatedAt", System.currentTimeMillis()).apply()
                    ScheduleWidgetProvider.refresh(this)
                    result.success(null)
                }
                "pin" -> {
                    val manager = AppWidgetManager.getInstance(this)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && manager.isRequestPinAppWidgetSupported) {
                        val provider = if (call.argument<String>("kind") == "capture")
                            CaptureWidgetProvider::class.java else ScheduleWidgetProvider::class.java
                        result.success(manager.requestPinAppWidget(ComponentName(this, provider), null, null))
                    } else result.success(false)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = intent.getStringExtra("scheduler_action")
        if (action != null) {
            widgetChannel?.invokeMethod("widgetAction", action)
        }
    }
}
