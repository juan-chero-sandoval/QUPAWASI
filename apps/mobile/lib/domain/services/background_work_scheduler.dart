/// Contrato abstracto de programación de servicios en segundo plano (`RNF-BG-14`).
/// La capa de dominio no importa `workmanager` ni plugins nativos.
abstract class BackgroundWorkScheduler {
  const BackgroundWorkScheduler();

  /// Identificadores estables de tareas únicas en Android WorkManager.
  static const outboxSyncTask = 'qupawasi.bg.outbox_sync';
  static const expeditedSyncTask = 'qupawasi.bg.expedited_sync';
  static const catalogRefreshTask = 'qupawasi.bg.catalog_refresh';
  static const streakReminderTask = 'qupawasi.bg.streak_reminder';
  static const localMaintenanceTask = 'qupawasi.bg.local_maintenance';

  Future<void> initialize();

  /// `SSB-01`: programa sincronización diferida única con restricción de red.
  Future<void> scheduleOutboxSync();

  /// `SSB-05`: programa trabajo expedito corto al pasar a segundo plano con pendientes.
  Future<void> scheduleExpeditedSync();

  /// `SSB-02`: registra refresco periódico de catálogo y caché (cada 12 h por defecto).
  Future<void> schedulePeriodicCatalogRefresh({
    Duration frequency = const Duration(hours: 12),
  });

  Future<void> cancelPeriodicCatalogRefresh();

  /// `SSB-03`: registra verificación periódica de racha diaria.
  Future<void> scheduleDailyStreakReminder();

  Future<void> cancelStreakReminder();

  /// `SSB-04`: registra mantenimiento semanal de SQLite.
  Future<void> scheduleWeeklyMaintenance();

  /// `RF-BG-13`: cancela absolutamente todas las tareas activas (cierre de sesión).
  Future<void> cancelAll();
}

/// Implementación inerte usada en la compilación académica offline (`RF-BG-15`)
/// y en pruebas unitarias sin dependencias de Android.
class NoopBackgroundWorkScheduler extends BackgroundWorkScheduler {
  const NoopBackgroundWorkScheduler();

  @override
  Future<void> initialize() async {}

  @override
  Future<void> scheduleOutboxSync() async {}

  @override
  Future<void> scheduleExpeditedSync() async {}

  @override
  Future<void> schedulePeriodicCatalogRefresh({
    Duration frequency = const Duration(hours: 12),
  }) async {}

  @override
  Future<void> cancelPeriodicCatalogRefresh() async {}

  @override
  Future<void> scheduleDailyStreakReminder() async {}

  @override
  Future<void> cancelStreakReminder() async {}

  @override
  Future<void> scheduleWeeklyMaintenance() async {}

  @override
  Future<void> cancelAll() async {}
}
