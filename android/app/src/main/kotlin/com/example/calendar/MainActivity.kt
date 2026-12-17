package com.example.calendar

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent

class MainActivity : FlutterActivity() {
    private var widgetChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "auto_scheduler/widgets")
        widgetChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeLaunchAction" -> {
                    val action = intent.getStringExtra("scheduler_action")
                    intent.removeExtra("scheduler_action")
                    result.success(action)
                }
                "update" -> {
                    val title = call.argument<String>("title") ?: "Open Auto Scheduler to sync"
                    val agenda = call.argument<String>("agenda") ?: ""
                    getSharedPreferences("scheduler_widget", MODE_PRIVATE).edit()
                        .putString("title", title).putString("agenda", agenda).apply()
                    ScheduleWidgetProvider.refresh(this)
                    result.success(null)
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
