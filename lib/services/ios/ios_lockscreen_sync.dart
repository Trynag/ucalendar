import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../models/task_model.dart';
import '../lockscreen_sync_service.dart';

/// Stub de sincronización preparado para iOS.
/// Diseñado para transferir datos serializados hacia el contenedor compartido
/// de AppGroup (NSUserDefaults / WidgetKit) cuando se habilite el soporte en iOS.
class IosLockscreenSync implements LockscreenSyncService {
  static const String appGroupId = 'group.com.ucalendar.shared';
  static const String tasksStorageKey = 'widget_tasks_json';

  @override
  Future<void> init() async {
    // Stub: Configuración inicial de AppGroup / canal con WidgetKit
    debugPrint('[IosLockscreenSync] Inicializado para AppGroup: $appGroupId');
  }

  @override
  Future<void> updateLockscreenTasks(List<TaskModel> tasks) async {
    // Stub: En producción con iOS, esto escribiría en NSUserDefaults con SuiteName appGroupId
    // y llamaría a WidgetCenter.shared.reloadAllTimelines() mediante MethodChannel o plugin nativo.
    final sortedTasks = List<TaskModel>.from(tasks)
      ..sort((a, b) => a.fechaEntrega.compareTo(b.fechaEntrega));

    final serializedJson = jsonEncode(
      sortedTasks.map((t) => t.toNativeMap()).toList(),
    );

    debugPrint('[IosLockscreenSync] Serializados ${tasks.length} entregas para WidgetKit: $serializedJson');
  }

  @override
  Future<void> updateHomeWidget() async {
    debugPrint('[IosLockscreenSync] WidgetCenter.shared.reloadAllTimelines() stub');
  }

  @override
  Future<bool> pinHomeWidget() async {
    // En iOS los widgets se añaden desde la galería de widgets (Smart Stack / Jiggle mode)
    return false;
  }

  @override
  void setWidgetActionListener(Function(String action, int? taskId) listener) {}

  @override
  Future<Map<String, dynamic>?> getPendingWidgetAction() async => null;

  @override
  Future<void> stopService() async {
    // Stub: Limpieza del storage de WidgetKit
    debugPrint('[IosLockscreenSync] Limpiando datos de WidgetKit en AppGroup: $appGroupId');
  }

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<int> triggerDailyCheck({bool force = true}) async => 0;
}
