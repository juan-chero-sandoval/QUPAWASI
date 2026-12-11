import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/background_sync_status.dart';
import '../../domain/entities/geo_position.dart';
import '../../domain/policies/institutional_account_policy.dart';
import '../../domain/services/streak_reminder_evaluator.dart';
import '../../presentation/account/connected_account_view_model.dart';
import '../local/connected_offline_store.dart';
import '../notifications/local_notifications_service.dart';
import '../preferences/background_preferences_store.dart';
import '../remote/supabase_account_repository.dart';

/// Ejecuta `SSB-01` en Dart puro (probable sin Android ni plugins nativos):
/// - Procesa `sync_outbox` FIFO e idempotente (`RF-BG-02`).
/// - Confirma `pendingReward` reutilizando `operationId` (`RF-BG-03`).
/// - Refresca `connected_cache` tras envíos exitosos (`RF-BG-04`).
/// - Notifica resumen opt-in sin romper el worker si fallan alertas (`RF-BG-05`, `RNF-BG-08`).
class OutboxSyncRunner {
  OutboxSyncRunner({
    required this.repository,
    required this.store,
    required this.preferencesStore,
    this.notifications = const NoopLocalNotificationSink(),
    this.accountEmail,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final SupabaseAccountRepository repository;
  final ConnectedSyncStore store;
  final BackgroundPreferencesStore preferencesStore;
  final LocalNotificationSink notifications;
  final String? accountEmail;
  final DateTime Function() _clock;

  static bool _isAuthFailure(Object error) =>
      error is AuthException ||
      (error is PostgrestException && error.code == '42501');

  Future<BackgroundSyncSummary> run({bool notifyOnResult = true}) async {
    final nowUtc = _clock().toUtc();
    if (accountEmail != null &&
        !InstitutionalAccountPolicy.allows(accountEmail)) {
      await preferencesStore.recordRun(
        runAtUtc: nowUtc,
        outcome: BackgroundRunOutcome.reauthRequired,
        syncedCount: 0,
        needsReauth: true,
      );
      return const BackgroundSyncSummary(
        reauthRequired: true,
        shouldRetry: false,
      );
    }

    var synced = 0;
    var failed = 0;
    var shouldRetry = false;
    var reauthRequired = false;
    String? confirmedRewardTitle;

    final outbox = await store.listOutbox(repository.userId);
    final pendingItems = outbox
        .where((item) => item.status == OutboxStatus.pending)
        .toList();

    for (final item in pendingItems) {
      try {
        switch (item.kind) {
          case OutboxKind.claimCapture:
            final captureId = item.payload['captureId'] as String;
            final lat = (item.payload['lat'] as num?)?.toDouble();
            final lng = (item.payload['lng'] as num?)?.toDouble();
            final pos = lat != null && lng != null
                ? GeoPosition(lat, lng)
                : null;
            await repository.claim(captureId, pos);
          case OutboxKind.updateNote:
            await repository.updateNote(
              item.payload['activityId'] as String,
              item.payload['note'] as String? ?? '',
            );
          case OutboxKind.redeemReward:
            await repository.redeem(
              PendingReward(
                item.payload['rewardId'] as String,
                item.payload['operationId'] as String,
              ),
            );
          case OutboxKind.cancelRedemption:
            await repository.cancel(item.payload['redemptionId'] as String);
        }
        await store.remove(item.id);
        synced++;
      } catch (failure) {
        if (_isAuthFailure(failure)) {
          reauthRequired = true;
          shouldRetry = false;
          break;
        }
        if (ConnectedAccountViewModel.isTransientError(failure)) {
          shouldRetry = true;
          break;
        }
        final message = accountError(failure);
        if (ConnectedAccountViewModel.isCooldownMessage(message)) {
          shouldRetry = true;
          break;
        }
        await store.markFailed(item.id, message);
        failed++;
      }
    }

    // Confirmar canje pendiente si la sesión sigue vigente (`RF-BG-03`).
    if (!reauthRequired && !shouldRetry) {
      final pendingReward = await repository.loadPending();
      if (pendingReward != null) {
        try {
          final result = await repository.redeem(pendingReward);
          confirmedRewardTitle =
              (result['reward_title'] as String?) ?? 'Recompensa';
        } catch (failure) {
          if (_isAuthFailure(failure)) {
            reauthRequired = true;
            shouldRetry = false;
          } else if (ConnectedAccountViewModel.isTransientError(failure)) {
            shouldRetry = true;
          } else {
            // `SupabaseAccountRepository.redeem` ya limpia `_pendingKey` ante P0001.
            failed++;
          }
        }
      }
    }

    // Refrescar `connected_cache` si hubo acreditaciones exitosas (`RF-BG-04`).
    if (!reauthRequired && (synced > 0 || confirmedRewardTitle != null)) {
      await _refreshCoreCache();
    }

    final remainingItems = await store.listOutbox(repository.userId);
    final remaining = remainingItems
        .where((item) => item.status == OutboxStatus.pending)
        .length;

    final summary = BackgroundSyncSummary(
      synced: synced,
      failed: failed,
      remaining: remaining,
      confirmedRewardTitle: confirmedRewardTitle,
      shouldRetry: shouldRetry,
      reauthRequired: reauthRequired,
    );

    await preferencesStore.recordRun(
      runAtUtc: nowUtc,
      outcome: summary.outcome,
      syncedCount: synced + (confirmedRewardTitle != null ? 1 : 0),
      needsReauth: reauthRequired,
    );

    if (notifyOnResult && !reauthRequired) {
      final prefs = await preferencesStore.loadPreferences();
      if (prefs.syncNotificationsEnabled) {
        if (synced > 0 || confirmedRewardTitle != null) {
          try {
            await notifications.showSyncSuccess(
              syncedCount: synced,
              confirmedRewardTitle: confirmedRewardTitle,
            );
          } catch (_) {
            // Degradación elegante (`RNF-BG-08`).
          }
        }
        if (failed > 0) {
          try {
            await notifications.showSyncReviewNeeded(failedCount: failed);
          } catch (_) {
            // Degradación elegante (`RNF-BG-08`).
          }
        }
      }
    }

    return summary;
  }

  Future<void> _refreshCoreCache() async {
    try {
      final profile = await repository.profile();
      await store.saveSection(repository.userId, 'profile', profile);
    } catch (_) {}
    try {
      final activity = await repository.activityPage(0);
      await store.saveSection(repository.userId, 'activity', activity);
    } catch (_) {}
    try {
      final redemptions = await repository.redemptionsPage(0);
      await store.saveSection(repository.userId, 'redemptions', redemptions);
    } catch (_) {}
  }
}

/// Ejecuta `SSB-02` (`RF-BG-07`): sincroniza primero pendientes si existen y
/// actualiza en silencio `connected_cache` para uso offline posterior.
class CatalogRefreshRunner {
  CatalogRefreshRunner({
    required this.repository,
    required this.store,
    required this.preferencesStore,
    this.notifications = const NoopLocalNotificationSink(),
    this.accountEmail,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final SupabaseAccountRepository repository;
  final ConnectedSyncStore store;
  final BackgroundPreferencesStore preferencesStore;
  final LocalNotificationSink notifications;
  final String? accountEmail;
  final DateTime Function() _clock;

  Future<BackgroundSyncSummary> run() async {
    final nowUtc = _clock().toUtc();
    if (accountEmail != null &&
        !InstitutionalAccountPolicy.allows(accountEmail)) {
      await preferencesStore.recordRun(
        runAtUtc: nowUtc,
        outcome: BackgroundRunOutcome.reauthRequired,
        syncedCount: 0,
        needsReauth: true,
      );
      return const BackgroundSyncSummary(reauthRequired: true);
    }

    final outbox = await store.listOutbox(repository.userId);
    final hasPendingOutbox = outbox.any(
      (i) => i.status == OutboxStatus.pending,
    );
    final hasPendingReward = (await repository.loadPending()) != null;

    var outboxSummary = const BackgroundSyncSummary();
    if (hasPendingOutbox || hasPendingReward) {
      outboxSummary = await OutboxSyncRunner(
        repository: repository,
        store: store,
        preferencesStore: preferencesStore,
        notifications: notifications,
        accountEmail: accountEmail,
        clock: _clock,
      ).run(notifyOnResult: true);
      if (outboxSummary.reauthRequired || outboxSummary.shouldRetry) {
        return outboxSummary;
      }
    }

    var sectionFailures = 0;
    var transientFailure = false;

    Future<void> refreshSection(
      String section,
      Future<Object> Function() reader,
    ) async {
      try {
        final data = await reader();
        await store.saveSection(repository.userId, section, data);
      } catch (failure) {
        if (ConnectedAccountViewModel.isTransientError(failure)) {
          transientFailure = true;
        } else {
          sectionFailures++;
        }
      }
    }

    await refreshSection('profile', repository.profile);
    await refreshSection('points', repository.points);
    await refreshSection('rewards', repository.rewards);
    await refreshSection('activity', () => repository.activityPage(0));
    await refreshSection('redemptions', () => repository.redemptionsPage(0));

    final summary = BackgroundSyncSummary(
      synced: outboxSummary.synced,
      failed: outboxSummary.failed + sectionFailures,
      remaining: outboxSummary.remaining,
      confirmedRewardTitle: outboxSummary.confirmedRewardTitle,
      shouldRetry: transientFailure,
    );
    await preferencesStore.recordRun(
      runAtUtc: nowUtc,
      outcome: summary.outcome,
      syncedCount: outboxSummary.synced,
      needsReauth: false,
    );
    return summary;
  }
}

/// Ejecuta `SSB-03` (`RF-BG-10`) leyendo solo caché local sin gastar red.
class StreakReminderRunner {
  StreakReminderRunner({
    required this.userId,
    required this.store,
    required this.preferencesStore,
    required this.notifications,
    this.evaluator = const StreakReminderEvaluator(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final String userId;
  final ConnectedSyncStore store;
  final BackgroundPreferencesStore preferencesStore;
  final LocalNotificationSink notifications;
  final StreakReminderEvaluator evaluator;
  final DateTime Function() _clock;

  Future<bool> run() async {
    final prefs = await preferencesStore.loadPreferences();
    if (!prefs.streakReminderEnabled) return false;

    final status = await preferencesStore.loadStatus();
    final snapshot = await store.loadSnapshot(userId);
    final streakDays = (snapshot.profile?['streak_days'] as int?) ?? 0;

    final recycleTimestamps = <DateTime>[];
    for (final row in snapshot.activity ?? const <Map<String, dynamic>>[]) {
      if (row['type'] != 'recycle') continue;
      final parsed = DateTime.tryParse('${row['created_at'] ?? ''}');
      if (parsed != null) recycleTimestamps.add(parsed.toLocal());
    }

    final outbox = await store.listOutbox(userId);
    final pendingCaptureTimestamps = outbox
        .where((item) => item.kind == OutboxKind.claimCapture)
        .map((item) => item.createdAt.toLocal());

    final decision = evaluator.evaluate(
      enabled: prefs.streakReminderEnabled,
      preferredStartHour: prefs.streakStartHour,
      preferredEndHour: prefs.streakEndHour,
      nowLocal: _clock().toLocal(),
      streakDays: streakDays,
      lastReminderDate: status.lastStreakReminderDate,
      recycleTimestampsLocal: recycleTimestamps,
      pendingCaptureTimestampsLocal: pendingCaptureTimestamps,
    );

    if (!decision.shouldNotify) return false;

    try {
      await notifications.showStreakReminder(
        title: decision.title!,
        body: decision.body!,
      );
    } catch (_) {
      return false;
    }
    await preferencesStore.recordStreakReminderSent(decision.todayKey);
    return true;
  }
}

/// Reporte del mantenimiento local semanal (`SSB-04` / `RF-BG-12`).
class LocalMaintenanceReport {
  const LocalMaintenanceReport({
    required this.purgedCacheRows,
    required this.expiredOutboxItems,
    required this.purgedDrafts,
  });

  final int purgedCacheRows;
  final int expiredOutboxItems;
  final int purgedDrafts;
}

/// Ejecuta `SSB-04` (`RF-BG-12`): limpia caché de otras cuentas, expira
/// capturas QR en cola > 24 h y depura borradores > 30 días sin afectar datos activos.
class LocalMaintenanceRunner {
  LocalMaintenanceRunner({
    required this.store,
    this.activeUserId,
    this.outboxCaptureMaxAge = const Duration(hours: 24),
    this.formDraftMaxAge = const Duration(days: 30),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ConnectedSyncStore store;
  final String? activeUserId;
  final Duration outboxCaptureMaxAge;
  final Duration formDraftMaxAge;
  final DateTime Function() _clock;

  Future<LocalMaintenanceReport> run() async {
    final now = _clock().toUtc();
    var purgedCache = 0;
    var expiredOutbox = 0;
    if (activeUserId != null && activeUserId!.isNotEmpty) {
      purgedCache = await store.purgeOtherUsersCache(activeUserId!);
      expiredOutbox = await store.expireStaleOutboxCaptures(
        activeUserId!,
        outboxCaptureMaxAge,
        now: now,
      );
    }
    final purgedDrafts = await store.purgeOldFormDrafts(
      formDraftMaxAge,
      now: now,
    );
    return LocalMaintenanceReport(
      purgedCacheRows: purgedCache,
      expiredOutboxItems: expiredOutbox,
      purgedDrafts: purgedDrafts,
    );
  }
}
