/// Resultado resumido de una ejecución en segundo plano (`RF-BG-08`).
enum BackgroundRunOutcome {
  ok('ok'),
  partial('partial'),
  failed('failed'),
  reauthRequired('reauth_required');

  const BackgroundRunOutcome(this.wireValue);
  final String wireValue;

  static BackgroundRunOutcome? tryParse(String? value) {
    if (value == null) return null;
    for (final item in BackgroundRunOutcome.values) {
      if (item.wireValue == value) return item;
    }
    return null;
  }
}

/// Preferencias opt-in de servicios en segundo plano (`RF-BG-09`).
class BackgroundPreferences {
  const BackgroundPreferences({
    this.bgSyncEnabled = true,
    this.syncNotificationsEnabled = false,
    this.streakReminderEnabled = false,
    this.streakStartHour = 18,
    this.streakEndHour = 20,
  });

  final bool bgSyncEnabled;
  final bool syncNotificationsEnabled;
  final bool streakReminderEnabled;
  final int streakStartHour;
  final int streakEndHour;

  BackgroundPreferences copyWith({
    bool? bgSyncEnabled,
    bool? syncNotificationsEnabled,
    bool? streakReminderEnabled,
    int? streakStartHour,
    int? streakEndHour,
  }) => BackgroundPreferences(
    bgSyncEnabled: bgSyncEnabled ?? this.bgSyncEnabled,
    syncNotificationsEnabled:
        syncNotificationsEnabled ?? this.syncNotificationsEnabled,
    streakReminderEnabled: streakReminderEnabled ?? this.streakReminderEnabled,
    streakStartHour: streakStartHour ?? this.streakStartHour,
    streakEndHour: streakEndHour ?? this.streakEndHour,
  );
}

/// Trazabilidad persistida de la última ejecución en segundo plano (`RF-BG-08`, `RNF-BG-16`).
class BackgroundSyncStatus {
  const BackgroundSyncStatus({
    this.lastRunAt,
    this.lastOutcome,
    this.lastSyncedCount = 0,
    this.needsReauth = false,
    this.lastStreakReminderDate,
  });

  final DateTime? lastRunAt;
  final BackgroundRunOutcome? lastOutcome;
  final int lastSyncedCount;
  final bool needsReauth;
  final String? lastStreakReminderDate;

  BackgroundSyncStatus copyWith({
    DateTime? lastRunAt,
    BackgroundRunOutcome? lastOutcome,
    int? lastSyncedCount,
    bool? needsReauth,
    String? lastStreakReminderDate,
    bool clearNeedsReauth = false,
  }) => BackgroundSyncStatus(
    lastRunAt: lastRunAt ?? this.lastRunAt,
    lastOutcome: lastOutcome ?? this.lastOutcome,
    lastSyncedCount: lastSyncedCount ?? this.lastSyncedCount,
    needsReauth: clearNeedsReauth ? false : (needsReauth ?? this.needsReauth),
    lastStreakReminderDate:
        lastStreakReminderDate ?? this.lastStreakReminderDate,
  );
}

/// Reporte de ejecución de un ciclo de sincronización en segundo plano (`SSB-01`).
class BackgroundSyncSummary {
  const BackgroundSyncSummary({
    this.synced = 0,
    this.failed = 0,
    this.remaining = 0,
    this.confirmedRewardTitle,
    this.shouldRetry = false,
    this.reauthRequired = false,
  });

  final int synced;
  final int failed;
  final int remaining;
  final String? confirmedRewardTitle;
  final bool shouldRetry;
  final bool reauthRequired;

  BackgroundRunOutcome get outcome {
    if (reauthRequired) return BackgroundRunOutcome.reauthRequired;
    if (failed > 0 && synced > 0) return BackgroundRunOutcome.partial;
    if (failed > 0) return BackgroundRunOutcome.failed;
    if (shouldRetry && synced == 0) return BackgroundRunOutcome.partial;
    return BackgroundRunOutcome.ok;
  }
}
