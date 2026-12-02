import 'dart:io';
import '../models/task_model.dart';
import 'lockscreen_sync_service.dart';
import 'android/android_lockscreen_sync.dart';
import 'ios/ios_lockscreen_sync.dart';

/// Factory que resuelve la implementación concreta de LockscreenSyncService
/// según el sistema operativo en tiempo de ejecución.
class LockscreenServiceFactory {
  static LockscreenSyncService? _cachedInstance;

  static LockscreenSyncService getService() {
    if (_cachedInstance != null) {
      return _cachedInstance!;
    }

    if (Platform.isAndroid) {
      _cachedInstance = AndroidLockscreenSync();
    } else if (Platform.isIOS) {
      _cachedInstance = IosLockscreenSync();
    } else {
      // Fallback stub para plataformas no móviles (web, desktop, tests)
      _cachedInstance = _FallbackLockscreenSync();
    }

    return _cachedInstance!;
  }
}

/// Implementación no-op para entornos de pruebas o plataformas no compatibles
class _FallbackLockscreenSync implements LockscreenSyncService {
  @override
  Future<void> init() async {}

  @override
  Future<void> updateLockscreenTasks(List<TaskModel> tasks) async {}

  @override
  Future<void> stopService() async {}

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<bool> pinHomeWidget() async => false;

  @override
  Future<void> updateHomeWidget() async {}

  @override
  void setWidgetActionListener(Function(String action, int? taskId) listener) {}

  @override
  Future<Map<String, dynamic>?> getPendingWidgetAction() async => null;

  @override
  Future<int> triggerDailyCheck({bool force = true}) async => 0;
}
