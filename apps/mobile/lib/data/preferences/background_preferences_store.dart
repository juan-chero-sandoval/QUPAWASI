import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/background_sync_status.dart';

/// Persiste preferencias opt-in y trazabilidad de servicios en segundo plano
/// usando claves versionadas `qupawasi.v1.bg.*` (`RF-BG-08`, `RF-BG-09`).
class BackgroundPreferencesStore {
  BackgroundPreferencesStore([SharedPreferencesAsync? prefs])
    : _prefs = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _prefs;

  static const bgSyncEnabledKey = 'qupawasi.v1.bg.syncEnabled';
  static const syncNotificationsKey = 'qupawasi.v1.bg.syncNotifications';
  static const streakReminderKey = 'qupawasi.v1.bg.streakReminder';
  static const streakStartHourKey = 'qupawasi.v1.bg.streakStartHour';
  static const streakEndHourKey = 'qupawasi.v1.bg.streakEndHour';
  static const lastRunAtKey = 'qupawasi.v1.bg.lastRunAt';
  static const lastOutcomeKey = 'qupawasi.v1.bg.lastOutcome';
  static const lastSyncedCountKey = 'qupawasi.v1.bg.lastSyncedCount';
  static const needsReauthKey = 'qupawasi.v1.bg.needsReauth';
  static const lastStreakReminderDateKey =
      'qupawasi.v1.bg.lastStreakReminderDate';

  Future<BackgroundPreferences> loadPreferences() async {
    final bgSync = await _prefs.getBool(bgSyncEnabledKey) ?? true;
    final syncNotif = await _prefs.getBool(syncNotificationsKey) ?? false;
    final streakRem = await _prefs.getBool(streakReminderKey) ?? false;
    var start = await _prefs.getInt(streakStartHourKey) ?? 18;
    var end = await _prefs.getInt(streakEndHourKey) ?? 20;
    if (start < 8 || start > 20 || end < start || end > 20) {
      start = 18;
      end = 20;
    }
    return BackgroundPreferences(
      streakStartHour: start,
      streakEndHour: end,
      bgSyncEnabled: bgSync,
      syncNotificationsEnabled: syncNotif,
      streakReminderEnabled: streakRem,
    );
  }

  Future<void> savePreferences(BackgroundPreferences preferences) async {
    if (preferences.streakStartHour < 8 ||
        preferences.streakEndHour > 20 ||
        preferences.streakStartHour > preferences.streakEndHour) {
      throw ArgumentError('Horario de recordatorio inválido');
    }
    await _prefs.setInt(streakStartHourKey, preferences.streakStartHour);
    await _prefs.setInt(streakEndHourKey, preferences.streakEndHour);
    await _prefs.setBool(bgSyncEnabledKey, preferences.bgSyncEnabled);
    await _prefs.setBool(
      syncNotificationsKey,
      preferences.syncNotificationsEnabled,
    );
    await _prefs.setBool(streakReminderKey, preferences.streakReminderEnabled);
  }

  Future<BackgroundSyncStatus> loadStatus() async {
    final rawAt = await _prefs.getString(lastRunAtKey);
    final rawOutcome = await _prefs.getString(lastOutcomeKey);
    final count = await _prefs.getInt(lastSyncedCountKey) ?? 0;
    final needsReauth = await _prefs.getBool(needsReauthKey) ?? false;
    final lastStreakDate = await _prefs.getString(lastStreakReminderDateKey);
    return BackgroundSyncStatus(
      lastRunAt: rawAt != null ? DateTime.tryParse(rawAt) : null,
      lastOutcome: BackgroundRunOutcome.tryParse(rawOutcome),
      lastSyncedCount: count,
      needsReauth: needsReauth,
      lastStreakReminderDate: lastStreakDate,
    );
  }

  Future<void> recordRun({
    required DateTime runAtUtc,
    required BackgroundRunOutcome outcome,
    required int syncedCount,
    bool needsReauth = false,
  }) async {
    await _prefs.setString(lastRunAtKey, runAtUtc.toUtc().toIso8601String());
    await _prefs.setString(lastOutcomeKey, outcome.wireValue);
    await _prefs.setInt(lastSyncedCountKey, syncedCount);
    await _prefs.setBool(needsReauthKey, needsReauth);
  }

  Future<void> clearNeedsReauth() async {
    await _prefs.setBool(needsReauthKey, false);
  }

  Future<void> recordStreakReminderSent(String dateKey) async {
    await _prefs.setString(lastStreakReminderDateKey, dateKey);
  }

  /// Limpia estado transitorio de la sesión cerrada (`RF-BG-13`) sin borrar
  /// preferencias generales del dispositivo.
  Future<void> clearSessionStatus() async {
    await _prefs.remove(lastRunAtKey);
    await _prefs.remove(lastOutcomeKey);
    await _prefs.remove(lastSyncedCountKey);
    await _prefs.remove(needsReauthKey);
    await _prefs.remove(lastStreakReminderDateKey);
  }
}
