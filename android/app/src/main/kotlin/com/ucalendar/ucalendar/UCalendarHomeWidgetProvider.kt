package com.ucalendar.ucalendar

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.time.LocalDate
import java.util.Calendar

class UCalendarHomeWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_PREV_PAGE = "com.ucalendar.ACTION_HOME_WIDGET_PREV"
        const val ACTION_NEXT_PAGE = "com.ucalendar.ACTION_HOME_WIDGET_NEXT"
        const val ACTION_REFRESH = "com.ucalendar.ACTION_HOME_WIDGET_REFRESH"
        const val ACTION_DAILY_CHECK = "com.ucalendar.ACTION_DAILY_TASK_CHECK"

        const val URGENT_CHANNEL_ID = "ucalendar_urgent_daily_alerts"
        const val URGENT_NOTIFICATION_ID = 2002
        private const val ALARM_REQUEST_CODE = 501
        private const val PREFS_NAME = "ucalendar_daily_check_prefs"
        private const val KEY_LAST_URGENT_NOTIF_DATE = "last_urgent_notif_date"
        private const val TAG = "UCalendarWidget"

        fun createUrgentNotificationChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val notificationManager =
                    context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

                val name = "Alertas Diarias de Entregas Urgentes"
                val descriptionText =
                    "Notificaciones diarias cuando tienes entregas próximas en estado urgente"
                val importance = NotificationManager.IMPORTANCE_HIGH
                val channel = NotificationChannel(URGENT_CHANNEL_ID, name, importance).apply {
                    description = descriptionText
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    enableVibration(true)
                    enableLights(true)
                    lightColor = 0xFFDC2626.toInt()
                }
                notificationManager.createNotificationChannel(channel)
            }
        }

        /**
         * Programa una revisión diaria automática mediante AlarmManager para actualizar
         * los colores de los items del widget y notificar si hay entregas urgentes,
         * incluso cuando la app lleva días o semanas cerrada.
         */
        fun scheduleDailyCheck(context: Context) {
            try {
                createUrgentNotificationChannel(context)
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return

                val intent = Intent(context, UCalendarHomeWidgetProvider::class.java).apply {
                    action = ACTION_DAILY_CHECK
                }
                val pendingIntent = PendingIntent.getBroadcast(
                    context,
                    ALARM_REQUEST_CODE,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )

                val nextTrigger = Calendar.getInstance().apply {
                    val currentHour = get(Calendar.HOUR_OF_DAY)
                    if (currentHour < 8) {
                        set(Calendar.HOUR_OF_DAY, 8)
                        set(Calendar.MINUTE, 0)
                        set(Calendar.SECOND, 0)
                    } else {
                        add(Calendar.DAY_OF_YEAR, 1)
                        set(Calendar.HOUR_OF_DAY, 0)
                        set(Calendar.MINUTE, 1)
                        set(Calendar.SECOND, 0)
                    }
                }

                alarmManager.setInexactRepeating(
                    AlarmManager.RTC_WAKEUP,
                    nextTrigger.timeInMillis,
                    AlarmManager.INTERVAL_HALF_DAY,
                    pendingIntent
                )
            } catch (e: Exception) {
                Log.e(TAG, "Error programando revisión diaria: ${e.message}", e)
            }
        }

        /**
         * Verifica si existen entregas urgentes y envía la notificación diaria
         * solo si no se ha notificado hoy. A diferencia de [performDailyCheck],
         * NO reactualiza widgets ni la notificación del lockscreen, por lo que es
         * seguro llamarlo tras cada guardado sin duplicar trabajo.
         */
        fun notifyUrgentIfNeeded(context: Context) {
            try {
                val tasks = LockscreenStateManager.getTasks(context)
                val urgentCount = tasks.count { it.estado == 3 }
                if (urgentCount > 0) {
                    val todayStr = LocalDate.now().toString()
                    val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    val lastNotifiedDate = prefs.getString(KEY_LAST_URGENT_NOTIF_DATE, "")

                    if (lastNotifiedDate != todayStr) {
                        sendUrgentNotification(context, urgentCount)
                        prefs.edit().putString(KEY_LAST_URGENT_NOTIF_DATE, todayStr).apply()
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error en notifyUrgentIfNeeded: ${e.message}", e)
            }
        }

        /**
         * Revisa la fecha de las entregas, recalcula el estado (colores) de cada item,
         * actualiza los widgets y envía notificación si hay entregas en estado urgente (estado == 3).
         */
        fun performDailyCheck(context: Context, forceNotify: Boolean = false): Int {
            return try {
                // 1. Recalcular estados dinámicamente según la fecha actual
                val tasks = LockscreenStateManager.refreshDynamicTaskStates(context)

                // 2. Actualizar el Widget de inicio y el de pantalla de bloqueo con los nuevos colores
                updateAllWidgets(context)
                if (LockscreenForegroundService.isRunning) {
                    LockscreenNotificationHelper.updateNotification(context)
                }

                // 3. Notificar urgentes pendientes (una vez por día, o forzado)
                val urgentCount = tasks.count { it.estado == 3 }
                if (urgentCount > 0) {
                    val todayStr = LocalDate.now().toString()
                    val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    val lastNotifiedDate = prefs.getString(KEY_LAST_URGENT_NOTIF_DATE, "")

                    if (forceNotify || lastNotifiedDate != todayStr) {
                        sendUrgentNotification(context, urgentCount)
                        prefs.edit().putString(KEY_LAST_URGENT_NOTIF_DATE, todayStr).apply()
                    }
                }
                urgentCount
            } catch (e: Exception) {
                Log.e(TAG, "Error en performDailyCheck: ${e.message}", e)
                0
            }
        }

        /**
         * Envía la notificación de entregas urgentes:
         * Título: "3 trabajos urgentes" (o "1 trabajo urgente")
         * Contenido: "Revisa tu calendario, ya tienes entregas cerca."
         */
        fun sendUrgentNotification(context: Context, urgentCount: Int) {
            try {
                createUrgentNotificationChannel(context)

                val openAppIntent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }
                val openAppPendingIntent = PendingIntent.getActivity(
                    context,
                    202,
                    openAppIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )

                val title = if (urgentCount == 1) {
                    "1 trabajo urgente"
                } else {
                    "$urgentCount trabajos urgentes"
                }
                val body = "Revisa tu calendario, ya tienes entregas cerca."

                val notification = NotificationCompat.Builder(context, URGENT_CHANNEL_ID)
                    .setSmallIcon(R.drawable.ic_notification)
                    .setContentTitle(title)
                    .setContentText(body)
                    .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                    .setPriority(NotificationCompat.PRIORITY_HIGH)
                    .setCategory(NotificationCompat.CATEGORY_REMINDER)
                    .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                    .setAutoCancel(true)
                    .setColor(0xFFDC2626.toInt())
                    .setContentIntent(openAppPendingIntent)
                    .build()

                NotificationManagerCompat.from(context).notify(URGENT_NOTIFICATION_ID, notification)
            } catch (e: SecurityException) {
                Log.w(TAG, "Permiso POST_NOTIFICATIONS pendiente: ${e.message}")
            } catch (e: Exception) {
                Log.e(TAG, "Error enviando notificación urgente: ${e.message}", e)
            }
        }

        fun updateAllWidgets(context: Context) {
            val appWidgetManager = AppWidgetManager.getInstance(context) ?: return
            val component = ComponentName(context, UCalendarHomeWidgetProvider::class.java)
            val appWidgetIds = appWidgetManager.getAppWidgetIds(component)
            if (appWidgetIds != null && appWidgetIds.isNotEmpty()) {
                for (appWidgetId in appWidgetIds) {
                    val views = buildRemoteViews(context, appWidgetId)
                    appWidgetManager.updateAppWidget(appWidgetId, views)
                }
            }
        }

        fun buildRemoteViews(context: Context, appWidgetId: Int): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.calendar_home_widget)
            val tasks = LockscreenStateManager.getTasks(context)
            val currentPage = LockscreenStateManager.homeCurrentPage
            val totalPages = LockscreenStateManager.getHomeTotalPages()

            // 1. Resumen de estado (ej. "2 urgentes" / "Al día • 4 tareas")
            val urgentCount = tasks.count { it.estado == 3 }
            val overdueCount = tasks.count { it.estado == 4 }
            if (tasks.isEmpty()) {
                views.setTextViewText(R.id.home_widget_status_summary, "Sin tareas")
                views.setTextColor(R.id.home_widget_status_summary, Color.parseColor("#94A3B8"))
            } else if (urgentCount > 0) {
                views.setTextViewText(R.id.home_widget_status_summary, "$urgentCount urgente${if (urgentCount > 1) "s" else ""}")
                views.setTextColor(R.id.home_widget_status_summary, Color.parseColor("#FCA5B3"))
            } else if (overdueCount > 0) {
                views.setTextViewText(R.id.home_widget_status_summary, "$overdueCount vencida${if (overdueCount > 1) "s" else ""}")
                views.setTextColor(R.id.home_widget_status_summary, Color.parseColor("#CBD5E1"))
            } else {
                views.setTextViewText(R.id.home_widget_status_summary, "Al día • ${tasks.size}")
                views.setTextColor(R.id.home_widget_status_summary, Color.parseColor("#A8DCAB"))
            }

            // 3. Paginación y botones de navegación
            views.setTextViewText(
                R.id.home_widget_page_indicator,
                "${currentPage + 1} / $totalPages"
            )

            // Botón Anterior
            val prevIntent = Intent(context, UCalendarHomeWidgetProvider::class.java).apply {
                action = ACTION_PREV_PAGE
            }
            val prevPending = PendingIntent.getBroadcast(
                context,
                301,
                prevIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.home_widget_btn_prev, prevPending)

            // Botón Siguiente
            val nextIntent = Intent(context, UCalendarHomeWidgetProvider::class.java).apply {
                action = ACTION_NEXT_PAGE
            }
            val nextPending = PendingIntent.getBroadcast(
                context,
                302,
                nextIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.home_widget_btn_next, nextPending)

            // Botón Rápido de Agregar Tarea (+)
            val addIntent = Intent(context, MainActivity::class.java).apply {
                action = "com.ucalendar.ACTION_ADD_TASK"
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val addPending = PendingIntent.getActivity(
                context,
                303,
                addIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.home_widget_btn_add, addPending)

            // 4. Poblar las tarjetas de tareas (hasta 4 slots por página en lista vertical compacta)
            if (tasks.isEmpty()) {
                views.setViewVisibility(R.id.home_widget_cards_container, View.GONE)
                views.setViewVisibility(R.id.home_widget_empty_state, View.VISIBLE)
                views.setOnClickPendingIntent(R.id.home_widget_empty_state, addPending)
            } else {
                views.setViewVisibility(R.id.home_widget_cards_container, View.VISIBLE)
                views.setViewVisibility(R.id.home_widget_empty_state, View.GONE)

                val pageSize = 4
                val startIndex = currentPage * pageSize
                val pageTaskCount = (tasks.size - startIndex).coerceIn(0, 4)

                // Control de visibilidad de las filas
                views.setViewVisibility(
                    R.id.home_widget_row_1,
                    if (pageTaskCount >= 1) View.VISIBLE else View.GONE
                )
                views.setViewVisibility(
                    R.id.home_widget_row_2,
                    if (pageTaskCount >= 3) View.VISIBLE else View.GONE
                )

                val slotIds = intArrayOf(
                    R.id.home_widget_slot_1,
                    R.id.home_widget_slot_2,
                    R.id.home_widget_slot_3,
                    R.id.home_widget_slot_4
                )
                val titleIds = intArrayOf(
                    R.id.home_widget_title_1,
                    R.id.home_widget_title_2,
                    R.id.home_widget_title_3,
                    R.id.home_widget_title_4
                )
                val dateIds = intArrayOf(
                    R.id.home_widget_date_1,
                    R.id.home_widget_date_2,
                    R.id.home_widget_date_3,
                    R.id.home_widget_date_4
                )

                for (i in 0 until 4) {
                    val taskIndex = startIndex + i
                    val slotId = slotIds[i]
                    if (taskIndex < tasks.size) {
                        val task = tasks[taskIndex]
                        views.setViewVisibility(slotId, View.VISIBLE)
                        views.setTextViewText(titleIds[i], task.titulo)
                        
                        val dateText = if (task.fechaHoraFormateada.isNotEmpty()) {
                            task.fechaHoraFormateada
                        } else {
                            task.fechaFormateada
                        }
                        views.setTextViewText(dateIds[i], dateText)

                        applyTaskVisualState(views, slotId, i + 1, task.estado)

                        // Intent al hacer tap en Slot (Abre la app con foco en la tarea)
                        val taskIntent = Intent(context, MainActivity::class.java).apply {
                            action = "com.ucalendar.ACTION_VIEW_TASK"
                            putExtra("task_id", task.id)
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                        }
                        val taskPending = PendingIntent.getActivity(
                            context,
                            (400 + taskIndex),
                            taskIntent,
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                        )
                        views.setOnClickPendingIntent(slotId, taskPending)
                    } else {
                        // Ocultar slots no utilizados para no ocupar espacio horizontal o vertical
                        views.setViewVisibility(slotId, View.GONE)
                    }
                }
            }

            return views
        }

        private fun applyTaskVisualState(views: RemoteViews, slotId: Int, slotIndex: Int, estado: Int) {
            val indId = when (slotIndex) {
                1 -> R.id.home_widget_indicator_1
                2 -> R.id.home_widget_indicator_2
                3 -> R.id.home_widget_indicator_3
                else -> R.id.home_widget_indicator_4
            }
            val dateId = when (slotIndex) {
                1 -> R.id.home_widget_date_1
                2 -> R.id.home_widget_date_2
                3 -> R.id.home_widget_date_3
                else -> R.id.home_widget_date_4
            }

            val bgRes = when (estado) {
                1 -> R.drawable.shape_home_card_bg_state_1
                2 -> R.drawable.shape_home_card_bg_state_2
                3 -> R.drawable.shape_home_card_bg_state_3
                else -> R.drawable.shape_home_card_bg_state_4
            }

            val indRes = when (estado) {
                1 -> R.drawable.shape_indicator_state_1
                2 -> R.drawable.shape_indicator_state_2
                3 -> R.drawable.shape_indicator_state_3
                else -> R.drawable.shape_indicator_state_4
            }

            val dateColor = when (estado) {
                1 -> Color.parseColor("#D8ECD9")
                2 -> Color.parseColor("#F5EBD7")
                3 -> Color.parseColor("#FCE6EA")
                else -> Color.parseColor("#E5EBF5")
            }

            // Aplicar fondo directamente al contenedor del slot
            views.setInt(slotId, "setBackgroundResource", bgRes)
            views.setImageViewResource(indId, indRes)
            views.setTextColor(dateId, dateColor)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        // Aprovechar cada actualización periódica del sistema (30 min) para revisar cambios de día/urgencia
        performDailyCheck(context, forceNotify = false)
        scheduleDailyCheck(context)
        for (appWidgetId in appWidgetIds) {
            val views = buildRemoteViews(context, appWidgetId)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_PREV_PAGE -> {
                LockscreenStateManager.prevHomePage(context)
                updateAllWidgets(context)
            }
            ACTION_NEXT_PAGE -> {
                LockscreenStateManager.nextHomePage(context)
                updateAllWidgets(context)
            }
            ACTION_REFRESH -> {
                performDailyCheck(context, forceNotify = false)
            }
            ACTION_DAILY_CHECK,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> {
                performDailyCheck(context, forceNotify = false)
                scheduleDailyCheck(context)
            }
            else -> {
                super.onReceive(context, intent)
            }
        }
    }
}
