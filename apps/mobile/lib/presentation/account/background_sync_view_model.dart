import 'package:flutter/foundation.dart';

import '../../data/notifications/local_notifications_service.dart';
import '../../data/preferences/background_preferences_store.dart';
import '../../domain/entities/background_sync_status.dart';
import '../../domain/services/background_work_scheduler.dart';

/// ViewModel de preferencias opt-in y estado de servicios en segundo plano
/// para la pestaña Perfil del modo conectado (`RF-BG-08`, `RF-BG-09`).
class BackgroundSyncViewModel extends ChangeNotifier {
  BackgroundSyncViewModel({
    required this.preferencesStore,
    required this.scheduler,
    required this.notifications,
  });

  final BackgroundPreferencesStore preferencesStore;
  final BackgroundWorkScheduler scheduler;
  final LocalNotificationSink notifications;

  BackgroundPreferences preferences = const BackgroundPreferences();
  BackgroundSyncStatus status = const BackgroundSyncStatus();
  bool loading = false;
  bool busy = false;
  String? notice;
  bool _disposed = false;

  Future<void> load() async {
    if (_disposed) return;
    loading = true;
    _notify();
    try {
      preferences = await preferencesStore.loadPreferences();
      status = await preferencesStore.loadStatus();
      await _reconcileSchedules();
    } catch (_) {
      // No bloquear la UI si preferencias no está disponible aún.
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<void> refreshStatus() async {
    if (_disposed) return;
    try {
      status = await preferencesStore.loadStatus();
      _notify();
    } catch (_) {}
  }

  Future<void> setBgSyncEnabled(bool enabled) async {
    if (busy || _disposed) return;
    busy = true;
    notice = null;
    _notify();
    try {
      preferences = preferences.copyWith(bgSyncEnabled: enabled);
      await preferencesStore.savePreferences(preferences);
      if (enabled) {
        await scheduler.schedulePeriodicCatalogRefresh();
        await scheduler.scheduleOutboxSync();
      } else {
        await scheduler.cancelPeriodicCatalogRefresh();
      }
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> setSyncNotificationsEnabled(bool enabled) async {
    if (busy || _disposed) return;
    busy = true;
    notice = null;
    _notify();
    try {
      if (enabled) {
        final granted = await notifications.requestPermission();
        if (!granted) {
          preferences = preferences.copyWith(syncNotificationsEnabled: false);
          await preferencesStore.savePreferences(preferences);
          notice = 'Permiso de notificaciones denegado. La sincronización en segundo plano seguirá activa en silencio.';
          return;
        }
      }
      preferences = preferences.copyWith(syncNotificationsEnabled: enabled);
      await preferencesStore.savePreferences(preferences);
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> setStreakReminderEnabled(bool enabled) async {
    if (busy || _disposed) return;
    busy = true;
    notice = null;
    _notify();
    try {
      if (enabled) {
        final granted = await notifications.requestPermission();
        if (!granted) {
          preferences = preferences.copyWith(streakReminderEnabled: false);
          await preferencesStore.savePreferences(preferences);
          await scheduler.cancelStreakReminder();
          notice = 'Activa el permiso de notificaciones para recibir el recordatorio diario de racha.';
          return;
        }
        preferences = preferences.copyWith(streakReminderEnabled: true);
        await preferencesStore.savePreferences(preferences);
        await scheduler.scheduleDailyStreakReminder();
      } else {
        preferences = preferences.copyWith(streakReminderEnabled: false);
        await preferencesStore.savePreferences(preferences);
        await scheduler.cancelStreakReminder();
      }
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> setStreakWindow(int start, int end) async {
    if (busy || _disposed) return;
    if (start < 8 || end > 20 || start > end) {
      notice = 'Elige una franja entre las 08:00 y las 20:59.';
      _notify();
      return;
    }
    busy = true;
    notice = null;
    _notify();
    try {
      final next = preferences.copyWith(
        streakStartHour: start,
        streakEndHour: end,
      );
      await preferencesStore.savePreferences(next);
      preferences = next;
      if (next.streakReminderEnabled) {
        await scheduler.cancelStreakReminder();
        await scheduler.scheduleDailyStreakReminder();
      }
      notice = 'Horario guardado en este dispositivo.';
    } catch (_) {
      notice = 'No se pudo guardar el horario. Reintenta.';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> _reconcileSchedules() async {
    await scheduler.scheduleWeeklyMaintenance();
    if (preferences.bgSyncEnabled) {
      await scheduler.schedulePeriodicCatalogRefresh();
    } else {
      await scheduler.cancelPeriodicCatalogRefresh();
    }
    if (preferences.streakReminderEnabled) {
      await scheduler.scheduleDailyStreakReminder();
    } else {
      await scheduler.cancelStreakReminder();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
