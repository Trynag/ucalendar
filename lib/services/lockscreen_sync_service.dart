import '../models/task_model.dart';

/// Interfaz abstracta para el servicio de sincronización con la pantalla de bloqueo y widget de escritorio.
/// Aplica el principio de inversión de dependencias para aislar la capa de persistencia
/// e interfaz de usuario de las implementaciones nativas específicas de cada SO.
abstract class LockscreenSyncService {
  /// Inicializa los canales de comunicación y componentes del servicio nativo.
  Future<void> init();

  /// Serializa y actualiza la lista de tareas en los componentes nativos (bloqueo y escritorio).
  Future<void> updateLockscreenTasks(List<TaskModel> tasks);

  /// Detiene el servicio en primer plano y limpia la notificación/widget de bloqueo.
  Future<void> stopService();

  /// Abre la pantalla de configuración de notificaciones del canal en el sistema operativo.
  Future<void> openNotificationSettings();

  /// Solicita fijar el widget en la pantalla de inicio (Android 8.0+)
  Future<bool> pinHomeWidget();

  /// Fuerza la actualización de los widgets de la pantalla de inicio
  Future<void> updateHomeWidget();

  /// Registra el listener para eventos interactivos del widget (ej. pulsar '+')
  void setWidgetActionListener(Function(String action, int? taskId) listener);

  /// Consulta si hubo alguna acción pendiente al iniciar la app desde el widget
  Future<Map<String, dynamic>?> getPendingWidgetAction();

  /// Ejecuta la revisión diaria de fechas, actualiza colores del widget y envía notificación de urgentes
  Future<int> triggerDailyCheck({bool force = true});
}
