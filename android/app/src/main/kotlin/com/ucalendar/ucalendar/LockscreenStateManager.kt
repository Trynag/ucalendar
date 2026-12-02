package com.ucalendar.ucalendar

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.time.Duration
import java.time.LocalDateTime
import java.time.OffsetDateTime
import kotlin.math.ceil

data class NativeTask(
    val id: Long,
    val titulo: String,
    val fechaEntrega: String,
    val estado: Int,
    val fechaFormateada: String,
    val fechaHoraFormateada: String = ""
)

/**
 * Gestor del estado de tareas para la pantalla de bloqueo y widget de escritorio.
 * Mantiene la lista en memoria y en SharedPreferences para garantizar
 * persistencia inmediata a través de BroadcastReceivers y ciclos del sistema,
 * recalculando dinámicamente el estado (color) según la fecha actual aunque la app esté cerrada.
 */
object LockscreenStateManager {
    private const val PREFS_NAME = "ucalendar_lockscreen_prefs"
    private const val KEY_CURRENT_PAGE = "current_page"
    private const val KEY_HOME_CURRENT_PAGE = "home_current_page"
    private const val KEY_TASKS_JSON = "tasks_json"

    private val tasks = mutableListOf<NativeTask>()
    var currentPage: Int = 0
        private set
    var homeCurrentPage: Int = 0
        private set

    /**
     * Calcula dinámicamente el estado de una tarea según su fecha de entrega ISO-8601 y la hora actual:
     * - 4 (Gris - Vencido): fechaEntrega es anterior a now()
     * - 1 (Verde - Plazo holgado): diasRestantes > 14
     * - 2 (Amarillo - Plazo medio): diasRestantes in 7..14
     * - 3 (Rojo - Urgente / Crítico): diasRestantes in 0..6
     */
    fun calculateDynamicEstado(fechaEntregaIso: String, fallbackEstado: Int): Int {
        if (fechaEntregaIso.isBlank()) return fallbackEstado
        return try {
            val now = LocalDateTime.now()
            val delivery = try {
                LocalDateTime.parse(fechaEntregaIso)
            } catch (_: Exception) {
                OffsetDateTime.parse(fechaEntregaIso).toLocalDateTime()
            }

            if (delivery.isBefore(now)) {
                4 // Vencido
            } else {
                val diasRestantes = Duration.between(now, delivery).toDays()
                when {
                    diasRestantes > 14 -> 1 // Holgado
                    diasRestantes >= 7 -> 2 // Medio
                    else -> 3 // Urgente
                }
            }
        } catch (_: Exception) {
            fallbackEstado
        }
    }

    /**
     * Recalcula los estados de todas las tareas cargadas/almacenadas y persiste si hubo cambios.
     * Retorna la lista actualizada de tareas.
     */
    fun refreshDynamicTaskStates(context: Context): List<NativeTask> {
        synchronized(this) {
            if (tasks.isEmpty()) {
                loadFromPreferences(context)
            }
            var changed = false
            val updated = tasks.map { task ->
                val newEstado = calculateDynamicEstado(task.fechaEntrega, task.estado)
                if (newEstado != task.estado) {
                    changed = true
                    task.copy(estado = newEstado)
                } else {
                    task
                }
            }
            if (changed) {
                tasks.clear()
                tasks.addAll(updated)
                saveToPreferences(context)
            }
            return tasks.toList()
        }
    }

    fun setTasks(context: Context, newTasks: List<NativeTask>) {
        synchronized(this) {
            tasks.clear()
            tasks.addAll(
                newTasks.map { task ->
                    task.copy(estado = calculateDynamicEstado(task.fechaEntrega, task.estado))
                }
            )

            // Ajustar páginas si exceden el nuevo total de páginas
            val maxPages = getTotalPages()
            if (currentPage >= maxPages && maxPages > 0) {
                currentPage = maxPages - 1
            } else if (maxPages == 0) {
                currentPage = 0
            }

            val maxHomePages = getHomeTotalPages()
            if (homeCurrentPage >= maxHomePages && maxHomePages > 0) {
                homeCurrentPage = maxHomePages - 1
            } else if (maxHomePages == 0) {
                homeCurrentPage = 0
            }

            saveToPreferences(context)
        }
    }

    fun getTasks(context: Context): List<NativeTask> {
        return refreshDynamicTaskStates(context)
    }

    fun getTotalPages(): Int {
        val total = tasks.size
        return if (total == 0) 1 else ceil(total / 2.0).toInt()
    }

    fun getHomeTotalPages(): Int {
        val total = tasks.size
        return if (total == 0) 1 else ceil(total / 4.0).toInt()
    }

    // Paginación Lockscreen
    fun nextPage(context: Context): Boolean {
        synchronized(this) {
            val totalPages = getTotalPages()
            if (currentPage < totalPages - 1) {
                currentPage++
                saveCurrentPage(context)
                return true
            }
            return false
        }
    }

    fun prevPage(context: Context): Boolean {
        synchronized(this) {
            if (currentPage > 0) {
                currentPage--
                saveCurrentPage(context)
                return true
            }
            return false
        }
    }

    fun resetPage(context: Context) {
        synchronized(this) {
            currentPage = 0
            saveCurrentPage(context)
        }
    }

    // Paginación Home Screen Widget (4 items por página)
    fun nextHomePage(context: Context): Boolean {
        synchronized(this) {
            val totalPages = getHomeTotalPages()
            if (homeCurrentPage < totalPages - 1) {
                homeCurrentPage++
                saveHomeCurrentPage(context)
                return true
            }
            return false
        }
    }

    fun prevHomePage(context: Context): Boolean {
        synchronized(this) {
            if (homeCurrentPage > 0) {
                homeCurrentPage--
                saveHomeCurrentPage(context)
                return true
            }
            return false
        }
    }

    fun resetHomePage(context: Context) {
        synchronized(this) {
            homeCurrentPage = 0
            saveHomeCurrentPage(context)
        }
    }

    private fun getPrefs(context: Context): SharedPreferences {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    private fun saveCurrentPage(context: Context) {
        getPrefs(context).edit().putInt(KEY_CURRENT_PAGE, currentPage).apply()
    }

    private fun saveHomeCurrentPage(context: Context) {
        getPrefs(context).edit().putInt(KEY_HOME_CURRENT_PAGE, homeCurrentPage).apply()
    }

    private fun saveToPreferences(context: Context) {
        val jsonArray = JSONArray()
        for (task in tasks) {
            val obj = JSONObject()
            obj.put("id", task.id)
            obj.put("titulo", task.titulo)
            obj.put("fecha_entrega", task.fechaEntrega)
            obj.put("estado", task.estado)
            obj.put("fecha_formateada", task.fechaFormateada)
            obj.put("fecha_hora_formateada", task.fechaHoraFormateada)
            jsonArray.put(obj)
        }
        getPrefs(context).edit()
            .putInt(KEY_CURRENT_PAGE, currentPage)
            .putInt(KEY_HOME_CURRENT_PAGE, homeCurrentPage)
            .putString(KEY_TASKS_JSON, jsonArray.toString())
            .apply()
    }

    private fun loadFromPreferences(context: Context) {
        val prefs = getPrefs(context)
        currentPage = prefs.getInt(KEY_CURRENT_PAGE, 0)
        homeCurrentPage = prefs.getInt(KEY_HOME_CURRENT_PAGE, 0)
        val jsonString = prefs.getString(KEY_TASKS_JSON, null) ?: return

        try {
            val jsonArray = JSONArray(jsonString)
            tasks.clear()
            for (i in 0 until jsonArray.length()) {
                val obj = jsonArray.getJSONObject(i)
                tasks.add(
                    NativeTask(
                        id = obj.optLong("id", 0L),
                        titulo = obj.optString("titulo", ""),
                        fechaEntrega = obj.optString("fecha_entrega", ""),
                        estado = obj.optInt("estado", 1),
                        fechaFormateada = obj.optString("fecha_formateada", ""),
                        fechaHoraFormateada = obj.optString("fecha_hora_formateada", "")
                    )
                )
            }
        } catch (_: Exception) {
            // Ignorar errores de parsing y conservar lista vacía
        }
    }
}
