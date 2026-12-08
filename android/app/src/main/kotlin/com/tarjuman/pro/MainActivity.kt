package com.tarjuman.pro

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import java.io.File
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "tarjuman/live_translation"
    private val preferencesName = "tarjuman_live"
    private val exportRequestCode = 4107
    private var pendingExportPath: String? = null
    private var pendingExportResult: MethodChannel.Result? = null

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
                    "saveToDevice" -> {
                        val path = call.argument<String>("path")
                        val fileName = call.argument<String>("fileName")
                        val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                        if (path.isNullOrBlank() || fileName.isNullOrBlank() || !File(path).exists()) {
                            result.success(false)
                        } else {
                            pendingExportPath = path
                            pendingExportResult = result
                            startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = mimeType
                                putExtra(Intent.EXTRA_TITLE, fileName)
                            }, exportRequestCode)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != exportRequestCode) return
        val result = pendingExportResult
        val source = pendingExportPath
        pendingExportResult = null
        pendingExportPath = null
        if (result == null) return
        if (resultCode != RESULT_OK || data?.data == null || source == null) {
            result.success(false)
            return
        }
        try {
            contentResolver.openOutputStream(data.data!!)?.use { output ->
                File(source).inputStream().use { input -> input.copyTo(output) }
            } ?: error("تعذر فتح ملف الوجهة")
            result.success(true)
        } catch (_: Throwable) {
            result.success(false)
        }
    }

    private fun canDrawOverlays(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
    }
}
