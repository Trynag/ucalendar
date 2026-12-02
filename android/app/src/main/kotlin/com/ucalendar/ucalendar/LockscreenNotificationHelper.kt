package com.ucalendar.ucalendar

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

object LockscreenNotificationHelper {
    // Canal v2 con IMPORTANCE_HIGH para forzar renderizado permanente en pantalla de bloqueo
    const val CHANNEL_ID = "ucalendar_lockscreen_v2"
    const val NOTIFICATION_ID = 1001
    private const val TAG = "LockscreenNotifHelper"

    fun createNotificationChannel(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notificationManager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

            // Eliminar canal antiguo con IMPORTANCE_LOW que el sistema ocultaba en lockscreen
            try {
                notificationManager.deleteNotificationChannel("ucalendar_lockscreen_channel")
            } catch (_: Exception) {}

            val name = "Entregas en Pantalla de Bloqueo"
            val descriptionText = "Notificación persistente con visibilidad pública y alta prioridad en la pantalla de bloqueo"
            
            // IMPORTANCE_HIGH: Obligatorio en Android para garantizar que se proyecte en la pantalla de bloqueo
            val importance = NotificationManager.IMPORTANCE_HIGH
            val channel = NotificationChannel(CHANNEL_ID, name, importance).apply {
                description = descriptionText
                // VISIBILITY_PUBLIC: renderizado íntegro sin ocultar contenido en el lockscreen
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setShowBadge(true)
                // Silencioso para no generar ruidos molestos cada vez que se presiona < o >
                setSound(null, null)
                enableVibration(false)
                enableLights(true)
                lightColor = 0xFF34D399.toInt()
                setBypassDnd(true)
            }
            notificationManager.createNotificationChannel(channel)
        }
    }

    fun buildRemoteViews(context: Context): RemoteViews {
        val remoteViews = RemoteViews(context.packageName, R.layout.lockscreen_widget)
        val tasks = LockscreenStateManager.getTasks(context)
        val currentPage = LockscreenStateManager.currentPage
        val totalPages = LockscreenStateManager.getTotalPages()

        // 1. Configurar barra de navegación
        remoteViews.setTextViewText(
            R.id.page_indicator,
            "${currentPage + 1} / $totalPages"
        )

        // PendingIntent para botón Anterior (<)
        val prevIntent = Intent(context, TaskPaginationReceiver::class.java).apply {
            action = TaskPaginationReceiver.ACTION_PREV_PAGE
        }
        val prevPendingIntent = PendingIntent.getBroadcast(
            context,
            101,
            prevIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        remoteViews.setOnClickPendingIntent(R.id.btn_prev, prevPendingIntent)

        // PendingIntent para botón Siguiente (>)
        val nextIntent = Intent(context, TaskPaginationReceiver::class.java).apply {
            action = TaskPaginationReceiver.ACTION_NEXT_PAGE
        }
        val nextPendingIntent = PendingIntent.getBroadcast(
            context,
            102,
            nextIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        remoteViews.setOnClickPendingIntent(R.id.btn_next, nextPendingIntent)

        // 2. Poblar slots de tareas
        if (tasks.isEmpty()) {
            remoteViews.setViewVisibility(R.id.tasks_container, View.GONE)
            remoteViews.setViewVisibility(R.id.tv_empty_state, View.VISIBLE)
            remoteViews.setTextViewText(R.id.tv_empty_state, "No hay entregas pendientes")
        } else {
            remoteViews.setViewVisibility(R.id.tasks_container, View.VISIBLE)
            remoteViews.setViewVisibility(R.id.tv_empty_state, View.GONE)

            val idx1 = currentPage * 2
            val idx2 = currentPage * 2 + 1

            // Slot 1
            if (idx1 < tasks.size) {
                val task1 = tasks[idx1]
                remoteViews.setViewVisibility(R.id.task_slot_1, View.VISIBLE)
                remoteViews.setTextViewText(R.id.task_title_1, task1.titulo)
                remoteViews.setTextViewText(R.id.task_date_1, task1.fechaFormateada)
                remoteViews.setImageViewResource(
                    R.id.task_bg_1,
                    getCardBackgroundResource(task1.estado)
                )
                remoteViews.setImageViewResource(
                    R.id.task_indicator_1,
                    getIndicatorResource(task1.estado)
                )
            } else {
                remoteViews.setViewVisibility(R.id.task_slot_1, View.INVISIBLE)
            }

            // Slot 2
            if (idx2 < tasks.size) {
                val task2 = tasks[idx2]
                remoteViews.setViewVisibility(R.id.task_slot_2, View.VISIBLE)
                remoteViews.setTextViewText(R.id.task_title_2, task2.titulo)
                remoteViews.setTextViewText(R.id.task_date_2, task2.fechaFormateada)
                remoteViews.setImageViewResource(
                    R.id.task_bg_2,
                    getCardBackgroundResource(task2.estado)
                )
                remoteViews.setImageViewResource(
                    R.id.task_indicator_2,
                    getIndicatorResource(task2.estado)
                )
            } else {
                remoteViews.setViewVisibility(R.id.task_slot_2, View.INVISIBLE)
            }
        }

        return remoteViews
    }

    fun buildNotification(context: Context): Notification {
        createNotificationChannel(context)

        val openAppIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openAppPendingIntent = PendingIntent.getActivity(
            context,
            100,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return try {
            val remoteViews = buildRemoteViews(context)
            NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_notification)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                // Máxima visibilidad y prioridad para asegurar proyección en la pantalla de bloqueo
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
                .setCustomContentView(remoteViews)
                .setCustomBigContentView(remoteViews)
                .setContentIntent(openAppPendingIntent)
                .build()
        } catch (e: Exception) {
            Log.e(TAG, "Error construyendo RemoteViews customizado: ${e.message}", e)
            NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle("UCalendar • Entregas")
                .setContentText("Servicio de pantalla de bloqueo activo")
                .setOngoing(true)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setContentIntent(openAppPendingIntent)
                .build()
        }
    }

    fun updateNotification(context: Context) {
        try {
            val notification = buildNotification(context)
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification)
        } catch (e: SecurityException) {
            Log.w(TAG, "Permiso POST_NOTIFICATIONS pendiente en Android 13+: ${e.message}")
        } catch (e: Exception) {
            Log.e(TAG, "Error en updateNotification: ${e.message}", e)
        }
    }

    private fun getCardBackgroundResource(estado: Int): Int {
        return when (estado) {
            1 -> R.drawable.shape_card_state_1
            2 -> R.drawable.shape_card_state_2
            3 -> R.drawable.shape_card_state_3
            4 -> R.drawable.shape_card_state_4
            else -> R.drawable.shape_card_state_3
        }
    }

    private fun getIndicatorResource(estado: Int): Int {
        return when (estado) {
            1 -> R.drawable.shape_indicator_state_1
            2 -> R.drawable.shape_indicator_state_2
            3 -> R.drawable.shape_indicator_state_3
            4 -> R.drawable.shape_indicator_state_4
            else -> R.drawable.shape_indicator_state_3
        }
    }
}
