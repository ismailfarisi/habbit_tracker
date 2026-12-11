package com.ismailfarisi.habit_tracker

import android.app.NotificationManager
import android.app.PendingIntent
import android.os.Build
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "daily_discipline/reminders").setMethodCallHandler { call, result ->
            val manager = getSystemService(NotificationManager::class.java)
            when (call.method) {
                "fullScreenAllowed" -> result.success(Build.VERSION.SDK_INT < 34 || manager.canUseFullScreenIntent())
                "blockedChannels" -> result.success(if (Build.VERSION.SDK_INT >= 26) {
                    manager.notificationChannels.filter { it.importance == NotificationManager.IMPORTANCE_NONE }
                        .associate { it.id to it.name.toString() }
                } else emptyMap<String, String>())
                "pendingIds" -> {
                    val intent = Intent().setClassName(this, "com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver")
                    val flags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                    val ids = (call.arguments as? List<*>)?.filterIsInstance<Int>().orEmpty()
                    result.success(ids.filter { PendingIntent.getBroadcast(this, it, intent, flags) != null })
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "daily_discipline/screen_time").setMethodCallHandler { call, result ->
            when (call.method) {
                "hasAccess" -> result.success(ScreenTime.hasAccess(this))
                "openUsageAccess" -> {
                    ScreenTime.openUsageAccess(this)
                    result.success(null)
                }
                "openWellbeing" -> result.success(ScreenTime.openWellbeing(this))
                "today" -> {
                    val limit = call.arguments as? Int ?: 10
                    Thread {
                        val apps = runCatching { ScreenTime.today(this, limit) }.getOrDefault(emptyList())
                        runOnUiThread { result.success(apps) }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
        // Earlier versions kept an app blocker's settings here; nothing reads them any more.
        if (Build.VERSION.SDK_INT >= 24) deleteSharedPreferences("focus_guard")
    }
}
