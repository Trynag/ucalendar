package com.ucalendar.ucalendar

import android.Manifest
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    private val CHANNEL = "com.ucalendar/lockscreen"
    private val NOTIFICATION_PERMISSION_CODE = 2001
    private val TAG_NATIVE = "UCalendarNative"

    // Executor de un solo hilo: TODO el I/O pesado (SharedPreferences, RemoteViews,
    // notificaciones, IPC de widgets) corre FUERA del hilo principal para no congelar la UI.
    private val backgroundExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    private var flutterMethodChannel: MethodChannel? = null
    private var pendingWidgetAction: String? = null
    private var pendingTaskId: Long? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent == null) return

        val action = intent.action
        if (action == "com.ucalendar.ACTION_ADD_TASK") {
            pendingWidgetAction = "add_task"
            pendingTaskId = null
            dispatchPendingWidgetAction()
        } else if (action == "com.ucalendar.ACTION_VIEW_TASK") {
            pendingWidgetAction = "view_task"
            pendingTaskId = intent.getLongExtra("task_id", -1L)
            dispatchPendingWidgetAction()
        }
    }

    private fun dispatchPendingWidgetAction() {
        val action = pendingWidgetAction ?: return
        val channel = flutterMethodChannel ?: return

        val payload = HashMap<String, Any?>()
        payload["action"] = action
        if (pendingTaskId != null && pendingTaskId != -1L) {
            payload["taskId"] = pendingTaskId
        }

        channel.invokeMethod("onWidgetAction", payload)
        pendingWidgetAction = null
        pendingTaskId = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Inicializar canal de notificación temprano (en background: implica I/O e IPC)
        backgroundExecutor.execute {
            try {
                LockscreenNotificationHelper.createNotificationChannel(this)
            } catch (e: Exception) {
                Log.e(TAG_NATIVE, "Error creando canal temprano: ${e.message}", e)
            }
        }

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        flutterMethodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "init" -> {
                    checkNotificationPermission()
                    dispatchPendingWidgetAction()
                    // Creación de canales y programación de alarma con IPC/disco: en background.
                    backgroundExecutor.execute {
                        try {
                            LockscreenNotificationHelper.createNotificationChannel(this)
                            UCalendarHomeWidgetProvider.createUrgentNotificationChannel(this)
                            UCalendarHomeWidgetProvider.scheduleDailyCheck(this)
                        } catch (e: Exception) {
                            Log.e(TAG_NATIVE, "Error en init background: ${e.message}", e)
                        }
                    }
                    result.success(true)
                }

                "updateTasks" -> {
                    try {
                        val rawTasks = call.argument<List<Map<String, Any>>>("tasks")
                        if (rawTasks != null) {
                            val nativeTasks = rawTasks.map { item ->
                                val id = (item["id"] as? Number)?.toLong() ?: 0L
                                val titulo = item["titulo"] as? String ?: ""
                                val fechaEntrega = item["fecha_entrega"] as? String ?: ""
                                val estado = (item["estado"] as? Number)?.toInt() ?: 1
                                val fechaFormateada = item["fecha_formateada"] as? String ?: ""
                                val fechaHoraFormateada = item["fecha_hora_formateada"] as? String ?: ""
                                NativeTask(
                                    id = id,
                                    titulo = titulo,
                                    fechaEntrega = fechaEntrega,
                                    estado = estado,
                                    fechaFormateada = fechaFormateada,
                                    fechaHoraFormateada = fechaHoraFormateada
                                )
                            }

                            // I/O pesado (prefs, notificación, RemoteViews, IPC de widgets)
                            // fuera del hilo principal. Sin trabajo duplicado:
                            // - LockscreenForegroundService.update ya refresca la notificación
                            //   del lockscreen (antes performDailyCheck la actualizaba 2ª vez).
                            // - scheduleDailyCheck se programa en init/onUpdate, no en cada guardado.
                            backgroundExecutor.execute {
                                try {
                                    LockscreenStateManager.setTasks(this, nativeTasks)
                                    LockscreenForegroundService.update(this)
                                    UCalendarHomeWidgetProvider.updateAllWidgets(this)
                                    UCalendarHomeWidgetProvider.notifyUrgentIfNeeded(this)
                                } catch (e: Exception) {
                                    Log.e(TAG_NATIVE, "Error en updateTasks background: ${e.message}", e)
                                }
                            }
                            result.success(true)
                        } else {
                            result.error("INVALID_ARGUMENTS", "Lista de tareas nula", null)
                        }
                    } catch (e: Exception) {
                        result.error("UPDATE_ERROR", e.message, null)
                    }
                }

                "triggerDailyCheck" -> {
                    val force = call.argument<Boolean>("force") ?: true
                    val urgentCount = UCalendarHomeWidgetProvider.performDailyCheck(this, forceNotify = force)
                    result.success(urgentCount)
                }

                "updateHomeWidget" -> {
                    UCalendarHomeWidgetProvider.updateAllWidgets(this)
                    result.success(true)
                }

                "pinHomeWidget" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val appWidgetManager = getSystemService(AppWidgetManager::class.java)
                        val provider = ComponentName(this, UCalendarHomeWidgetProvider::class.java)
                        if (appWidgetManager != null && appWidgetManager.isRequestPinAppWidgetSupported) {
                            val pinned = appWidgetManager.requestPinAppWidget(provider, null, null)
                            result.success(pinned)
                        } else {
                            result.success(false)
                        }
                    } else {
                        result.success(false)
                    }
                }

                "getPendingWidgetAction" -> {
                    val action = pendingWidgetAction
                    val taskId = pendingTaskId
                    pendingWidgetAction = null
                    pendingTaskId = null

                    if (action != null) {
                        val map = HashMap<String, Any?>()
                        map["action"] = action
                        if (taskId != null && taskId != -1L) {
                            map["taskId"] = taskId
                        }
                        result.success(map)
                    } else {
                        result.success(null)
                    }
                }

                "stopService" -> {
                    LockscreenForegroundService.stop(this)
                    result.success(true)
                }

                "requestNotificationPermission" -> {
                    val granted = checkNotificationPermission()
                    result.success(granted)
                }

                "openNotificationSettings" -> {
                    openChannelNotificationSettings()
                    result.success(true)
                }

                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    private fun checkNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val permission = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            )
            if (permission != PackageManager.PERMISSION_GRANTED) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    NOTIFICATION_PERMISSION_CODE
                )
                return false
            }
        }
        return true
    }

    private fun openChannelNotificationSettings() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val intent = Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    putExtra(Settings.EXTRA_CHANNEL_ID, LockscreenNotificationHelper.CHANNEL_ID)
                }
                startActivity(intent)
            } else {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
                startActivity(intent)
            }
        } catch (_: Exception) {
            try {
                val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
                startActivity(intent)
            } catch (_: Exception) {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
                startActivity(intent)
            }
        }
    }
}
