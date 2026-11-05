package com.example.ring

import android.content.Intent
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val SCREEN_CHANNEL = "ring/screen_capture"
    private val CALL_CHANNEL = "ring/call_service"
    // Suggestion #5 通知（人類決定 2026-11-05「走 local」）：本地通知 v0——
    // 零 pub 依賴（platform channel ＋ 原生 NotificationManager）。
    // 固有限制（披露）：無 FCM → App 進程未運行時無法收推播。
    private val NOTIFY_CHANNEL = "ring/local_notifications"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NOTIFY_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    try {
                        val args = call.arguments as Map<*, *>
                        val title = args["title"] as? String ?: "RING" // 定稿待人類
                        val body = args["body"] as? String ?: ""
                        val roomKey = args["room"] as? String ?: "ring"
                        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val ch = NotificationChannel(
                                "ring_messages",
                                "RING 訊息", // 文案草案，待人類定稿
                                NotificationManager.IMPORTANCE_DEFAULT
                            )
                            nm.createNotificationChannel(ch)
                        }
                        // Android 13+（TIRAMISU）需 POST_NOTIFICATIONS runtime 權限；
                        // 未授權 → 回 false（Dart 端靜默不重試；權限畫面請_user 自行開啟）。
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) !=
                            android.content.pm.PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            Notification.Builder(this, "ring_messages")
                        } else {
                            @Suppress("DEPRECATION") Notification.Builder(this)
                        }
                        builder.setSmallIcon(R.mipmap.ic_launcher)
                            .setContentTitle(title)
                            .setContentText(body)
                            .setAutoCancel(true)
                        nm.notify(roomKey.hashCode(), builder.build())
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHOW_FAILED", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SCREEN_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    try {
                        val intent = Intent(this, ScreenCaptureForegroundService::class.java)
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("START_FAILED", e.message, null)
                    }
                }
                "stop" -> {
                    try {
                        stopService(Intent(this, ScreenCaptureForegroundService::class.java))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("STOP_FAILED", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CALL_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    try {
                        val intent = Intent(this, CallForegroundService::class.java)
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                            startForegroundService(intent)
                        } else {
                            startService(intent)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("START_FAILED", e.message, null)
                    }
                }
                "stop" -> {
                    try {
                        stopService(Intent(this, CallForegroundService::class.java))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("STOP_FAILED", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
