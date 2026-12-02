import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../models/task_model.dart';
import '../lockscreen_sync_service.dart';

/// Implementación concreta de sincronización para Android.
/// Se comunica con la capa nativa mediante MethodChannel ('com.ucalendar/lockscreen')
/// para alimentar el Foreground Service con RemoteViews paginado y el Home-Screen AppWidget.
class AndroidLockscreenSync implements LockscreenSyncService {
  static const MethodChannel _channel = MethodChannel('com.ucalendar/lockscreen');
  Function(String action, int? taskId)? _widgetActionListener;

  @override
  Future<void> init() async {
    try {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onWidgetAction') {
          final Map<dynamic, dynamic>? args = call.arguments as Map<dynamic, dynamic>?;
          final action = args?['action'] as String? ?? '';
          final taskId = (args?['taskId'] as num?)?.toInt();
          _widgetActionListener?.call(action, taskId);
        }
      });

      await _channel.invokeMethod('init');
    } on PlatformException catch (e) {
      debugPrint('[AndroidLockscreenSync] Error en init(): ${e.message}');
    }
  }

  @override
  void setWidgetActionListener(Function(String action, int? taskId) listener) {
    _widgetActionListener = listener;
  }

  @override
  Future<Map<String, dynamic>?> getPendingWidgetAction() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('getPendingWidgetAction');
      return res;
    } on PlatformException catch (e) {
      debugPrint('[AndroidLockscreenSync] Error en getPendingWidgetAction(): ${e.message}');
      return null;
    }
  }

  @override
  Future<void> updateLockscreenTasks(List<TaskModel> tasks) async {
    try {
      // Asegurar ordenamiento estricto por proximidad cronológica ascendente
      final sortedTasks = List<TaskModel>.from(tasks)
        ..sort((a, b) => a.fechaEntrega.compareTo(b.fechaEntrega));

      final List<Map<String, dynamic>> payload =
          sortedTasks.map((task) => task.toNativeMap()).toList();

      await _channel.invokeMethod('updateTasks', {
        'tasks': payload,
      });
    } on PlatformException catch (e) {
      debugPrint('[AndroidLockscreenSync] Error en updateLockscreenTasks(): ${e.message}');
    }
  }

  @override
  Future<void> updateHomeWidget() async {
    try {
      await _channel.invokeMethod('updateHomeWidget');
    } on PlatformException catch (e) {
      debugPrint('[AndroidLockscreenSync] Error en updateHomeWidget(): ${e.message}');
    }
  }

  @override
  Future<bool> pinHomeWidget() async {
    try {
      final result = await _channel.invokeMethod<bool>('pinHomeWidget');
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('[AndroidLockscreenSync] Error en pinHomeWidget(): ${e.message}');
      return false;
    }
  }

  @override
  Future<void> stopService() async {
    try {
      await _channel.invokeMethod('stopService');
    } on PlatformException catch (e) {
      debugPrint('[AndroidLockscreenSync] Error en stopService(): ${e.message}');
    }
  }

  @override
  Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } on PlatformException catch (e) {
      debugPrint('[AndroidLockscreenSync] Error abriendo ajustes de notificación: ${e.message}');
    }
  }

  @override
  Future<int> triggerDailyCheck({bool force = true}) async {
    try {
      final count = await _channel.invokeMethod<int>('triggerDailyCheck', {'force': force});
      return count ?? 0;
    } on PlatformException catch (e) {
      debugPrint('[AndroidLockscreenSync] Error en triggerDailyCheck(): ${e.message}');
      return 0;
    }
  }
}
