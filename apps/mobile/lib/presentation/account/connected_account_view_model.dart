import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../data/local/connected_offline_store.dart';
import '../../data/location/device_location.dart';
import '../../data/remote/supabase_account_repository.dart';
import '../../domain/entities/geo_position.dart';
import '../../domain/entities/recycling_point.dart';
import '../../domain/errors/local_data_exception.dart';
import '../../domain/policies/nearest_point.dart';

enum AccountSection { profile, activity, rewards, redemptions, points, pending }

enum SyncWriteOutcome { synced, queued, failed }

class SyncReport {
  const SyncReport({this.synced = 0, this.failed = 0, this.remaining = 0});

  final int synced;
  final int failed;
  final int remaining;
}

class ConnectedAccountViewModel extends ChangeNotifier {
  ConnectedAccountViewModel(
    this._repository, {
    this.offlineStore,
    Future<GeoPosition> Function()? locate,
    this.reconnectRetryDelays = const [
      Duration(milliseconds: 1500),
      Duration(seconds: 3),
    ],
  }) : _locate = locate ?? locateDevice;

  final SupabaseAccountRepository _repository;
  final ConnectedSyncStore? offlineStore;
  final Future<GeoPosition> Function() _locate;
  final List<Duration> reconnectRetryDelays;

  AccountRow? profile;
  List<AccountRow> activity = [];
  List<AccountRow> rewards = [];
  List<AccountRow> redemptions = [];
  List<AccountRow> points = [];
  PendingReward? pendingReward;
  List<OutboxItem> outbox = [];

  bool loading = false;
  bool working = false;
  bool syncing = false;
  bool syncingReward = false;
  bool moreActivity = false;
  bool moreRedemptions = false;
  bool _hydrated = false;
  bool _disposed = false;
  String? error;
  LocationRequirement? locationRequirement;
  final Map<AccountSection, String> sectionErrors = {};

  int get pendingSyncCount =>
      outbox.where((item) => item.status == OutboxStatus.pending).length;

  bool get hasFailedSync =>
      outbox.any((item) => item.status == OutboxStatus.failed);

  String? errorForTab(int tab) {
    if (error != null) return error;
    if (sectionErrors[AccountSection.profile] case final failure?) {
      return failure;
    }
    final sections = switch (tab) {
      0 || 1 => [AccountSection.activity],
      2 => [AccountSection.points],
      3 => [
        AccountSection.rewards,
        AccountSection.redemptions,
        AccountSection.pending,
      ],
      _ => <AccountSection>[],
    };
    for (final section in sections) {
      if (sectionErrors[section] case final failure?) return failure;
    }
    return null;
  }

  ({RecyclingPoint point, double meters})? nearest;

  Future<void> hydrateOffline() async {
    if (_disposed) return;
    try {
      pendingReward ??= await _repository.loadPending();
    } catch (_) {
      // No bloquear la hidratación si preferencias no responde aún.
    }
    final store = offlineStore;
    if (store == null || _disposed) {
      _notify();
      return;
    }
    try {
      if (!_hydrated) {
        final snapshot = await store.loadSnapshot(_repository.userId);
        if (_disposed) return;
        profile ??= snapshot.profile;
        if (activity.isEmpty && snapshot.activity != null) {
          activity = snapshot.activity!;
        }
        if (rewards.isEmpty && snapshot.rewards != null) {
          rewards = snapshot.rewards!;
        }
        if (redemptions.isEmpty && snapshot.redemptions != null) {
          redemptions = snapshot.redemptions!;
        }
        if (points.isEmpty && snapshot.points != null) {
          points = snapshot.points!;
        }
        _hydrated = true;
      }
      outbox = await store.listOutbox(_repository.userId);
      _notify();
    } catch (_) {
      // No bloquear la UI si el almacén local aún no está disponible.
    }
  }

  Future<void> findNearest() => _run(() async {
    locationRequirement = null;
    final candidates = points
        .map(
          (row) => RecyclingPoint(
            id: row['id'] as String,
            name: row['name'] as String,
            description: '',
            occupancy: 0,
            isDemo: false,
            latitude: (row['lat'] as num?)?.toDouble(),
            longitude: (row['lng'] as num?)?.toDouble(),
          ),
        )
        .toList();
    final position = await _locate();
    nearest = nearestPoints(
      candidates,
      position.latitude,
      position.longitude,
    ).firstOrNull;
    if (nearest == null) {
      throw const AccountFailure('No hay tachos con coordenadas válidas.');
    }
  });

  Future<void> refresh({bool offline = false}) async {
    if (loading || _disposed) return;
    loading = true;
    error = null;
    sectionErrors.clear();
    _notify();
    try {
      await hydrateOffline();
      if (offline || _disposed) return;

      // Enviar primero lo que quedó pendiente en SQLite al volver internet.
      if (pendingSyncCount > 0) {
        await syncPending(refreshAfter: false);
      }
      if (_disposed) return;

      // A failed history request must not hide a valid profile or catalog.
      await Future.wait([
        _load(AccountSection.profile, _repository.profile, (value) {
          profile = value;
          _cacheSection('profile', value);
        }),
        _load(AccountSection.activity, () => _repository.activityPage(0), (
          value,
        ) {
          activity = value;
          moreActivity = value.length == SupabaseAccountRepository.pageSize;
          _cacheSection('activity', value);
        }),
        _load(AccountSection.rewards, _repository.rewards, (value) {
          rewards = value;
          _cacheSection('rewards', value);
        }),
        _load(
          AccountSection.redemptions,
          () => _repository.redemptionsPage(0),
          (value) {
            redemptions = value;
            moreRedemptions =
                value.length == SupabaseAccountRepository.pageSize;
            _cacheSection('redemptions', value);
          },
        ),
        _load(AccountSection.points, _repository.points, (value) {
          points = value;
          _cacheSection('points', value);
        }),
        _load(
          AccountSection.pending,
          _repository.loadPending,
          (value) => pendingReward = value,
        ),
      ]);
    } finally {
      loading = false;
      _notify();
    }
  }

  void _cacheSection(String section, Object payload) {
    final store = offlineStore;
    if (store == null) return;
    unawaited(
      store
          .saveSection(_repository.userId, section, payload)
          .catchError((_) {}),
    );
  }

  Future<void> _load<T>(
    AccountSection section,
    Future<T> Function() read,
    void Function(T) assign,
  ) async {
    try {
      final value = await read();
      if (!_disposed) assign(value);
    } catch (failure) {
      if (!_disposed) sectionErrors[section] = accountError(failure);
    }
    _notify();
  }

  Future<void> nextPage({required bool redemptionsOnly}) => _run(() async {
    final current = redemptionsOnly ? redemptions : activity;
    final next = await (redemptionsOnly
        ? _repository.redemptionsPage(current.length)
        : _repository.activityPage(current.length));
    if (redemptionsOnly) {
      redemptions = [...current, ...next];
      moreRedemptions = next.length == SupabaseAccountRepository.pageSize;
      _cacheSection('redemptions', redemptions);
    } else {
      activity = [...current, ...next];
      moreActivity = next.length == SupabaseAccountRepository.pageSize;
      _cacheSection('activity', activity);
    }
  });

  /// Extrae y valida el UUID de captura de un QR, comprobando coincidencia de
  /// tacho cuando el QR trae JSON con `pointId`.
  static String parseCaptureId(String raw, {String? expectedPoint}) {
    var value = raw.trim();
    if (value.startsWith('{') && value.length <= 4096) {
      try {
        final map = jsonDecode(value);
        if (map is Map && map['type'] == 'qupawasi.deposit') {
          if (expectedPoint != null &&
              map['pointId'] != null &&
              map['pointId'] != expectedPoint) {
            throw const AccountFailure('El QR corresponde a otro tacho.');
          }
          value = (map['captureId'] ?? map['depositId']).toString();
        } else {
          value = '';
        }
      } on FormatException {
        value = '';
      }
    }
    if (RegExp(
      r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
      caseSensitive: false,
    ).hasMatch(value)) {
      return value;
    }
    throw const AccountFailure(
      'El QR debe contener el identificador de una captura del tacho.',
    );
  }

  Future<AccountRow> preview(String raw, {String? expectedPoint}) async {
    final id = parseCaptureId(raw, expectedPoint: expectedPoint);
    final result = await _repository.preview(id);
    if (expectedPoint != null && result['point_id'] != expectedPoint) {
      throw const AccountFailure('El QR corresponde a otro tacho.');
    }
    return result;
  }

  /// Guarda en SQLite (`sync_outbox`) una captura QR escaneada sin conexión
  /// para enviarla automáticamente cuando vuelva internet.
  Future<bool> queueOfflineCapture(
    String raw, {
    String? expectedPoint,
    String? pointName,
  }) async {
    final store = offlineStore;
    if (store == null) {
      error = 'No hay almacenamiento local disponible para guardar sin red.';
      _notify();
      return false;
    }
    final captureId = parseCaptureId(raw, expectedPoint: expectedPoint);
    final resolvedPointName =
        pointName ??
        points
            .where((p) => p['id'] == expectedPoint)
            .map((p) => p['name'] as String?)
            .firstOrNull ??
        'Tacho UNP';
    final now = DateTime.now().toUtc();
    await store.enqueue(
      OutboxItem(
        id: const Uuid().v4(),
        userId: _repository.userId,
        kind: OutboxKind.claimCapture,
        dedupKey: captureId,
        payload: {
          'captureId': captureId,
          'pointId': ?expectedPoint,
          'pointName': resolvedPointName,
        },
        status: OutboxStatus.pending,
        createdAt: now,
        updatedAt: now,
      ),
    );
    outbox = await store.listOutbox(_repository.userId);
    _notify();
    return true;
  }

  Future<bool> claim(AccountRow capture) async {
    final outcome = await claimOrQueue(capture);
    return outcome == SyncWriteOutcome.synced;
  }

  Future<SyncWriteOutcome> claimOrQueue(AccountRow capture) async {
    if (working || loading || _disposed) return SyncWriteOutcome.failed;
    working = true;
    error = null;
    locationRequirement = null;
    _notify();
    try {
      final location = capture['requires_location'] == true
          ? await _locate()
          : null;
      await _repository.claim(capture['id'] as String, location);
      working = false;
      _notify();
      await refresh();
      return SyncWriteOutcome.synced;
    } on LocationRequirementException catch (failure) {
      locationRequirement = failure.requirement;
      error = failure.message;
      return SyncWriteOutcome.failed;
    } on LocalDataException catch (failure) {
      error = failure.message;
      return SyncWriteOutcome.failed;
    } catch (failure) {
      final store = offlineStore;
      if (_isTransientError(failure) && store != null) {
        final now = DateTime.now().toUtc();
        await store.enqueue(
          OutboxItem(
            id: const Uuid().v4(),
            userId: _repository.userId,
            kind: OutboxKind.claimCapture,
            dedupKey: capture['id'] as String,
            payload: {
              'captureId': capture['id'],
              'pointName': capture['point_name'] ?? 'Tacho UNP',
            },
            status: OutboxStatus.pending,
            createdAt: now,
            updatedAt: now,
          ),
        );
        outbox = await store.listOutbox(_repository.userId);
        return SyncWriteOutcome.queued;
      }
      error = accountError(failure);
      return SyncWriteOutcome.failed;
    } finally {
      working = false;
      _notify();
    }
  }

  Future<bool> note(
    String recordId,
    String note, {
    bool offline = false,
  }) async {
    final outcome = await noteOrQueue(recordId, note, offline: offline);
    return outcome != SyncWriteOutcome.failed;
  }

  Future<SyncWriteOutcome> noteOrQueue(
    String recordId,
    String note, {
    bool offline = false,
  }) async {
    if (working || loading || _disposed) return SyncWriteOutcome.failed;
    working = true;
    error = null;
    _notify();
    try {
      if (offline) {
        await _queueNote(recordId, note);
        return SyncWriteOutcome.queued;
      }
      await _repository.updateNote(recordId, note);
      working = false;
      _notify();
      await refresh();
      return SyncWriteOutcome.synced;
    } catch (failure) {
      if (_isTransientError(failure) && offlineStore != null) {
        await _queueNote(recordId, note);
        return SyncWriteOutcome.queued;
      }
      error = accountError(failure);
      return SyncWriteOutcome.failed;
    } finally {
      working = false;
      _notify();
    }
  }

  Future<void> _queueNote(String recordId, String note) async {
    final store = offlineStore;
    if (store == null) {
      throw const AccountFailure('Sin almacenamiento local disponible.');
    }
    final now = DateTime.now().toUtc();
    await store.enqueue(
      OutboxItem(
        id: const Uuid().v4(),
        userId: _repository.userId,
        kind: OutboxKind.updateNote,
        dedupKey: recordId,
        payload: {'activityId': recordId, 'note': note.trim()},
        status: OutboxStatus.pending,
        createdAt: now,
        updatedAt: now,
      ),
    );
    activity = activity
        .map(
          (row) => row['id'] == recordId ? {...row, 'note': note.trim()} : row,
        )
        .toList();
    _cacheSection('activity', activity);
    outbox = await store.listOutbox(_repository.userId);
  }

  Future<AccountRow?> record(String recordId, {bool offline = false}) async {
    if (offline) {
      return activity.where((row) => row['id'] == recordId).firstOrNull;
    }
    try {
      return await _repository.recyclingRecord(recordId);
    } catch (failure) {
      if (_isTransientError(failure)) {
        return activity.where((row) => row['id'] == recordId).firstOrNull;
      }
      rethrow;
    }
  }

  Future<AccountRow?> redeem(String rewardId) async {
    if (syncingReward) return null;
    AccountRow? result;
    final saved = await _run(() async {
      final pending = await _repository.prepareReward(rewardId);
      try {
        result = await _repository.redeem(pending);
      } finally {
        pendingReward = await _repository.loadPending();
      }
    });
    if (saved) await refresh();
    return result;
  }

  /// Reintenta automáticamente un canje pendiente al recuperar conexión usando
  /// el mismo `operationId` idempotente, con backoff corto ante DNS/TLS recién
  /// reconectados (OBS-21 / I3-19).
  Future<AccountRow?> syncPendingReward({
    bool withReconnectRetry = false,
    bool refreshAfter = true,
  }) async {
    if (syncingReward || working || _disposed) return null;
    try {
      pendingReward ??= await _repository.loadPending();
    } catch (_) {
      return null;
    }
    final pending = pendingReward;
    if (pending == null || _disposed) return null;

    syncingReward = true;
    error = null;
    _notify();
    AccountRow? confirmed;
    try {
      final delays = withReconnectRetry
          ? reconnectRetryDelays
          : const <Duration>[];
      for (var attempt = 0; attempt <= delays.length; attempt++) {
        if (_disposed) return null;
        try {
          confirmed = await _repository.redeem(pending);
          break;
        } catch (failure) {
          final isLast = attempt >= delays.length;
          if (!_isTransientError(failure) || isLast) {
            if (!withReconnectRetry || !_isTransientError(failure)) {
              error = accountError(failure);
            }
            break;
          }
          await Future<void>.delayed(delays[attempt]);
        }
      }
      pendingReward = await _repository.loadPending();
    } finally {
      syncingReward = false;
      _notify();
    }
    if (confirmed != null && refreshAfter && !_disposed) {
      await refresh();
    }
    return confirmed;
  }

  Future<bool> cancel(String redemptionId) async {
    final canceled = await _run(() => _repository.cancel(redemptionId));
    if (canceled) await refresh();
    return canceled;
  }

  /// Envía en orden FIFO las operaciones guardadas en SQLite `sync_outbox`.
  Future<SyncReport> syncPending({bool refreshAfter = true}) async {
    final store = offlineStore;
    if (store == null || syncing || _disposed) return const SyncReport();
    syncing = true;
    _notify();
    var synced = 0;
    var failed = 0;
    try {
      outbox = await store.listOutbox(_repository.userId);
      final pending = outbox
          .where((item) => item.status == OutboxStatus.pending)
          .toList();
      for (final item in pending) {
        if (_disposed) break;
        try {
          switch (item.kind) {
            case OutboxKind.claimCapture:
              final captureId = item.payload['captureId'] as String;
              final lat = (item.payload['lat'] as num?)?.toDouble();
              final lng = (item.payload['lng'] as num?)?.toDouble();
              final pos = lat != null && lng != null
                  ? GeoPosition(lat, lng)
                  : null;
              await _repository.claim(captureId, pos);
            case OutboxKind.updateNote:
              await _repository.updateNote(
                item.payload['activityId'] as String,
                item.payload['note'] as String? ?? '',
              );
            case OutboxKind.redeemReward:
              await _repository.redeem(
                PendingReward(
                  item.payload['rewardId'] as String,
                  item.payload['operationId'] as String,
                ),
              );
            case OutboxKind.cancelRedemption:
              await _repository.cancel(item.payload['redemptionId'] as String);
          }
          await store.remove(item.id);
          synced++;
        } catch (failure) {
          if (_isTransientError(failure)) {
            // Sigue sin red estable: conservar pendientes para el próximo intento.
            break;
          }
          await store.markFailed(item.id, accountError(failure));
          failed++;
        }
      }
      outbox = await store.listOutbox(_repository.userId);
    } finally {
      syncing = false;
      _notify();
    }
    if (synced > 0 && refreshAfter && !_disposed) {
      await refresh();
    }
    return SyncReport(
      synced: synced,
      failed: failed,
      remaining: pendingSyncCount,
    );
  }

  Future<void> retryOutboxItem(String id) async {
    final store = offlineStore;
    if (store == null || _disposed) return;
    await store.markPending(id);
    outbox = await store.listOutbox(_repository.userId);
    _notify();
    await syncPending();
  }

  Future<void> dismissOutboxItem(String id) async {
    final store = offlineStore;
    if (store == null || _disposed) return;
    await store.remove(id);
    outbox = await store.listOutbox(_repository.userId);
    _notify();
  }

  static bool _isTransientError(Object error) =>
      error is TimeoutException ||
      error is SocketException ||
      error is http.ClientException;

  Future<bool> _run(Future<void> Function() operation) async {
    if (working || loading || _disposed) return false;
    working = true;
    error = null;
    _notify();
    try {
      await operation();
      return true;
    } on LocationRequirementException catch (failure) {
      locationRequirement = failure.requirement;
      error = failure.message;
      return false;
    } on LocalDataException catch (failure) {
      error = failure.message;
      return false;
    } catch (failure) {
      error = accountError(failure);
      return false;
    } finally {
      working = false;
      _notify();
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
