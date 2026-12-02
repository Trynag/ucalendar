package com.ucalendar.ucalendar

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receptor de Broadcast que procesa los eventos de paginación manual (< y >)
 * desde el layout nativo RemoteViews en la pantalla de bloqueo y barra de notificaciones.
 */
class TaskPaginationReceiver : BroadcastReceiver() {

    companion object {
        const val ACTION_PREV_PAGE = "com.ucalendar.ACTION_PREV_PAGE"
        const val ACTION_NEXT_PAGE = "com.ucalendar.ACTION_NEXT_PAGE"
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_PREV_PAGE -> {
                val changed = LockscreenStateManager.prevPage(context)
                if (changed) {
                    // Actualización en caliente inmediata de RemoteViews sin recrear el servicio
                    LockscreenNotificationHelper.updateNotification(context)
                }
            }
            ACTION_NEXT_PAGE -> {
                val changed = LockscreenStateManager.nextPage(context)
                if (changed) {
                    // Actualización en caliente inmediata de RemoteViews sin recrear el servicio
                    LockscreenNotificationHelper.updateNotification(context)
                }
            }
        }
    }
}
