import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:workmanager/workmanager.dart';

import '../../domain/services/background_work_scheduler.dart';
import 'background_dispatcher.dart';
import '../preferences/background_preferences_store.dart';

/// Adaptador Android/iOS sobre `workmanager` que implementa `SSB-01`..`SSB-05`
/// sin colocar jamás secretos ni datos personales en `inputData` (`RNF-BG-09`).
class WorkmanagerScheduler extends BackgroundWorkScheduler {
  WorkmanagerScheduler();

  bool _initialized = false;

  bool get _supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Future<void> initialize() async {
    if (_initialized || !_supported) return;
    try {
      await Workmanager().initialize(qupawasiBackgroundDispatcher);
      _initialized = true;
    } catch (_) {
      // Degradación elegante si el entorno no soporta el canal nativo.
    }
  }

  @override
  Future<void> scheduleOutboxSync() async {
    if (!_supported) return;
    await initialize();
    try {
      await Workmanager().registerOneOffTask(
        BackgroundWorkScheduler.outboxSyncTask,
        BackgroundWorkScheduler.outboxSyncTask,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingWorkPolicy.replace,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(seconds: 30),
      );
    } catch (_) {}
  }

  @override
  Future<void> scheduleExpeditedSync() async {
    if (!_supported) return;
    await initialize();
    try {
      await Workmanager().registerOneOffTask(
        BackgroundWorkScheduler.expeditedSyncTask,
        BackgroundWorkScheduler.expeditedSyncTask,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingWorkPolicy.replace,
        expedited: true,
        outOfQuotaPolicy: OutOfQuotaPolicy.runAsNonExpeditedWorkRequest,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(seconds: 30),
      );
    } catch (_) {}
  }

  @override
  Future<void> schedulePeriodicCatalogRefresh({
    Duration frequency = const Duration(hours: 12),
  }) async {
    if (!_supported) return;
    await initialize();
    try {
      await Workmanager().registerPeriodicTask(
        BackgroundWorkScheduler.catalogRefreshTask,
        BackgroundWorkScheduler.catalogRefreshTask,
        frequency: frequency,
        constraints: Constraints(
          networkType: NetworkType.connected,
          requiresBatteryNotLow: true,
        ),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 5),
      );
    } catch (_) {}
  }

  @override
  Future<void> cancelPeriodicCatalogRefresh() async {
    if (!_supported) return;
    try {
      await Workmanager().cancelByUniqueName(
        BackgroundWorkScheduler.catalogRefreshTask,
      );
    } catch (_) {}
  }

  @override
  Future<void> scheduleDailyStreakReminder() async {
    if (!_supported) return;
    await initialize();
    try {
      final prefs = await BackgroundPreferencesStore().loadPreferences();
      final now = DateTime.now();
      var first = DateTime(now.year, now.month, now.day, prefs.streakStartHour);
      if (now.hour > prefs.streakEndHour) {
        first = DateTime(
          now.year,
          now.month,
          now.day + 1,
          prefs.streakStartHour,
        );
      }
      final delay = first.isAfter(now) ? first.difference(now) : Duration.zero;
      // Solo caché local; el evaluador respeta la franja y un aviso diario.
      await Workmanager().registerPeriodicTask(
        BackgroundWorkScheduler.streakReminderTask,
        BackgroundWorkScheduler.streakReminderTask,
        frequency: const Duration(minutes: 15),
        initialDelay: delay,
        constraints: Constraints(requiresBatteryNotLow: true),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (_) {}
  }

  @override
  Future<void> cancelStreakReminder() async {
    if (!_supported) return;
    try {
      await Workmanager().cancelByUniqueName(
        BackgroundWorkScheduler.streakReminderTask,
      );
    } catch (_) {}
  }

  @override
  Future<void> scheduleWeeklyMaintenance() async {
    if (!_supported) return;
    await initialize();
    try {
      await Workmanager().registerPeriodicTask(
        BackgroundWorkScheduler.localMaintenanceTask,
        BackgroundWorkScheduler.localMaintenanceTask,
        frequency: const Duration(days: 7),
        constraints: Constraints(
          requiresBatteryNotLow: true,
          requiresDeviceIdle: true,
        ),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (_) {}
  }

  @override
  Future<void> cancelAll() async {
    if (!_supported) return;
    try {
      await Workmanager().cancelAll();
    } catch (_) {}
  }
}
