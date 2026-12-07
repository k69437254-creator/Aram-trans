package com.tarjuman.pro

import android.app.Service
import android.content.Intent
import android.graphics.PixelFormat
import android.os.IBinder
import android.provider.Settings
import android.view.Gravity
import android.view.WindowManager
import android.widget.TextView

class LiveAssistantService : Service() {
    private var windowManager: WindowManager? = null
    private var bubble: TextView? = null

    override fun onCreate() {
        super.onCreate()
        try {
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                startForeground(1001, LiveNotification.create(this))
            }
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.M &&
                !Settings.canDrawOverlays(this)) {
                stopSelf()
                return
            }
            windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
            bubble = TextView(this).apply {
            text = "ترجم"
            textSize = 12f
            setTextColor(0xFF231806.toInt())
            setBackgroundColor(0xFFE9C26E.toInt())
            setPadding(22, 14, 22, 14)
            setOnClickListener {
                startActivity(packageManager.getLaunchIntentForPackage(packageName)?.apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                })
            }
            }
            val type = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE
        }
            val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.CENTER_VERTICAL or Gravity.START
                x = 10
            }
            windowManager?.addView(bubble, params)
        } catch (_: Throwable) {
            bubble = null
            windowManager = null
            stopSelf()
        }
    }

    override fun onDestroy() {
        try {
            bubble?.let { windowManager?.removeView(it) }
        } catch (_: Throwable) {
            // The system may already have removed the overlay during shutdown.
        }
        bubble = null
        windowManager = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}

object LiveNotification {
    fun create(context: android.content.Context): android.app.Notification {
        val channelId = "tarjuman_live"
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            val manager = context.getSystemService(android.app.NotificationManager::class.java)
            manager.createNotificationChannel(
                android.app.NotificationChannel(channelId, "ترجمة ترجمان الحية", android.app.NotificationManager.IMPORTANCE_LOW)
            )
        }
        return android.app.Notification.Builder(context, channelId)
            .setSmallIcon(com.tarjuman.pro.R.mipmap.ic_launcher)
            .setContentTitle("ترجمة ترجمان الحية مفعلة")
            .setContentText("اضغط زر المساعد لفتح ترجمة الصفحة الحالية")
            .setOngoing(true)
            .build()
    }
}
