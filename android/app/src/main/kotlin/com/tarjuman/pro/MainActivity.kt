package com.tarjuman.pro

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "tarjuman/live_translation"
    private val preferencesName = "tarjuman_live"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isOverlayAvailable" -> result.success(canDrawOverlays())
                    "requestOverlayPermission" -> {
                        if (canDrawOverlays()) {
                            result.success(true)
                        } else {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName")
                            )
                            startActivity(intent)
                            result.success(false)
                        }
                    }
                    "setLiveTranslationEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        if (enabled && !canDrawOverlays()) {
                            result.success(false)
                        } else {
                            getSharedPreferences(preferencesName, MODE_PRIVATE)
                                .edit().putBoolean("enabled", enabled).apply()
                            val serviceIntent = Intent(this, LiveAssistantService::class.java)
                            try {
                                if (enabled) {
                                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                        startForegroundService(serviceIntent)
                                    } else {
                                        startService(serviceIntent)
                                    }
                                } else {
                                    stopService(serviceIntent)
                                }
                                result.success(true)
                            } catch (error: Throwable) {
                                getSharedPreferences(preferencesName, MODE_PRIVATE)
                                    .edit().putBoolean("enabled", false).apply()
                                result.success(false)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun canDrawOverlays(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
    }
}
