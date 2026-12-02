package com.ucalendar.ucalendar

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.content.ContextCompat

/**
 * Foreground Service encargado de mantener activa la notificación persistente
 * de UCalendar en la pantalla de bloqueo con visibilidad pública.
 */
class LockscreenForegroundService : Service {

    constructor() : super()

    companion object {
        const val ACTION_START = "com.ucalendar.ACTION_START"
        const val ACTION_UPDATE = "com.ucalendar.ACTION_UPDATE"
        const val ACTION_STOP = "com.ucalendar.ACTION_STOP"
        private const val TAG = "LockscreenService"

        var isRunning: Boolean = false
            private set

        fun start(context: Context) {
            try {
                val intent = Intent(context, LockscreenForegroundService::class.java).apply {
                    action = ACTION_START
                }
                ContextCompat.startForegroundService(context, intent)
            } catch (e: Exception) {
                Log.e(TAG, "Error iniciando ForegroundService: ${e.message}", e)
            }
        }

        fun update(context: Context) {
            try {
                if (isRunning) {
                    LockscreenNotificationHelper.updateNotification(context)
                } else {
                    start(context)
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error actualizando ForegroundService: ${e.message}", e)
            }
        }

        fun stop(context: Context) {
            try {
                val intent = Intent(context, LockscreenForegroundService::class.java).apply {
                    action = ACTION_STOP
                }
                context.stopService(intent)
            } catch (e: Exception) {
                Log.e(TAG, "Error deteniendo ForegroundService: ${e.message}", e)
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        try {
            LockscreenNotificationHelper.createNotificationChannel(this)
        } catch (e: Exception) {
            Log.e(TAG, "Error creando canal de notificación en onCreate: ${e.message}", e)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            when (intent?.action) {
                ACTION_STOP -> {
                    stopForegroundService()
                    return START_NOT_STICKY
                }
                else -> {
                    startForegroundNotification()
                    return START_STICKY
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Excepción en onStartCommand: ${e.message}", e)
            return START_NOT_STICKY
        }
    }

    private fun startForegroundNotification() {
        try {
            val notification = LockscreenNotificationHelper.buildNotification(this)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    LockscreenNotificationHelper.NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
                )
            } else {
                startForeground(LockscreenNotificationHelper.NOTIFICATION_ID, notification)
            }
            isRunning = true
        } catch (e: Exception) {
            Log.e(TAG, "Error ejecutando startForeground: ${e.message}", e)
            isRunning = false
        }
    }

    private fun stopForegroundService() {
        isRunning = false
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error en stopForeground: ${e.message}", e)
        }
        stopSelf()
    }

    override fun onDestroy() {
        isRunning = false
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
