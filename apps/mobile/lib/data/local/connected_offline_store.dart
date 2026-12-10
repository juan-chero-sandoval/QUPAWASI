import 'dart:convert';

import 'package:drift/drift.dart';

import 'app_database.dart';

enum OutboxKind {
  claimCapture('claim_capture'),
  updateNote('update_note'),
  redeemReward('redeem_reward'),
  cancelRedemption('cancel_redemption');

  const OutboxKind(this.dbValue);
  final String dbValue;

  static OutboxKind parse(String value) => OutboxKind.values.firstWhere(
    (k) => k.dbValue == value,
    orElse: () => OutboxKind.claimCapture,
  );
}

enum OutboxStatus {
  pending('pending'),
  failed('failed');

  const OutboxStatus(this.dbValue);
  final String dbValue;

  static OutboxStatus parse(String value) =>
      value == 'failed' ? OutboxStatus.failed : OutboxStatus.pending;
}

class OutboxItem {
  const OutboxItem({
    required this.id,
    required this.userId,
    required this.kind,
    required this.dedupKey,
    required this.payload,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.errorMessage,
  });

  final String id;
  final String userId;
  final OutboxKind kind;
  final String dedupKey;
  final Map<String, dynamic> payload;
  final OutboxStatus status;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;

  OutboxItem copyWith({
    OutboxStatus? status,
    String? errorMessage,
    bool clearError = false,
    DateTime? updatedAt,
  }) => OutboxItem(
    id: id,
    userId: userId,
    kind: kind,
    dedupKey: dedupKey,
    payload: payload,
    status: status ?? this.status,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

class CachedAccountSnapshot {
  const CachedAccountSnapshot({
    this.profile,
    this.activity,
    this.rewards,
    this.redemptions,
    this.points,
  });

  final Map<String, dynamic>? profile;
  final List<Map<String, dynamic>>? activity;
  final List<Map<String, dynamic>>? rewards;
  final List<Map<String, dynamic>>? redemptions;
  final List<Map<String, dynamic>>? points;

  bool get hasAnyData =>
      profile != null ||
      activity != null ||
      rewards != null ||
      redemptions != null ||
      points != null;
}

abstract class ConnectedSyncStore {
  Future<CachedAccountSnapshot> loadSnapshot(String userId);
  Future<void> saveSection(String userId, String section, Object payload);
  Future<List<OutboxItem>> listOutbox(String userId);
  Future<OutboxItem> enqueue(OutboxItem item);
  Future<void> markFailed(String id, String errorMessage);
  Future<void> markPending(String id);
  Future<void> remove(String id);

  /// `RF-BG-12`: elimina caché de cuentas distintas al usuario activo.
  Future<int> purgeOtherUsersCache(String activeUserId) async => 0;

  /// `RF-BG-12`: marca como fallidos los recibos QR en cola que exceden [maxAge].
  Future<int> expireStaleOutboxCaptures(
    String userId,
    Duration maxAge, {
    DateTime? now,
  }) async => 0;

  /// `RF-BG-12`: depura borradores huérfanos de formularios mayores a [maxAge].
  Future<int> purgeOldFormDrafts(Duration maxAge, {DateTime? now}) async => 0;
}

/// Persiste en SQLite (`connected_cache` y `sync_outbox`) la última vista
/// conocida de la cuenta conectada y la cola offline de envíos pendientes.
class SqliteConnectedSyncStore implements ConnectedSyncStore {
  SqliteConnectedSyncStore(this._db);

  final AppDatabase _db;

  @override
  Future<CachedAccountSnapshot> loadSnapshot(String userId) async {
    final rows = await _db
        .customSelect(
          'SELECT section, payload FROM connected_cache WHERE user_id = ?',
          variables: [Variable<String>(userId)],
        )
        .get();
    Map<String, dynamic>? profile;
    List<Map<String, dynamic>>? activity;
    List<Map<String, dynamic>>? rewards;
    List<Map<String, dynamic>>? redemptions;
    List<Map<String, dynamic>>? points;

    List<Map<String, dynamic>> decodeList(String raw) {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    for (final row in rows) {
      final section = row.read<String>('section');
      final raw = row.read<String>('payload');
      try {
        switch (section) {
          case 'profile':
            final decoded = jsonDecode(raw);
            if (decoded is Map) profile = Map<String, dynamic>.from(decoded);
          case 'activity':
            activity = decodeList(raw);
          case 'rewards':
            rewards = decodeList(raw);
          case 'redemptions':
            redemptions = decodeList(raw);
          case 'points':
            points = decodeList(raw);
        }
      } on FormatException {
        // Ignorar entradas corruptas en caché; el próximo refresh las reescribe.
      }
    }
    return CachedAccountSnapshot(
      profile: profile,
      activity: activity,
      rewards: rewards,
      redemptions: redemptions,
      points: points,
    );
  }

  @override
  Future<void> saveSection(
    String userId,
    String section,
    Object payload,
  ) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.customStatement(
      'INSERT INTO connected_cache (user_id, section, payload, updated_at) '
      'VALUES (?, ?, ?, ?) '
      'ON CONFLICT(user_id, section) DO UPDATE SET '
      'payload = excluded.payload, updated_at = excluded.updated_at',
      [userId, section, jsonEncode(payload), now],
    );
  }

  @override
  Future<List<OutboxItem>> listOutbox(String userId) async {
    final rows = await _db
        .customSelect(
          'SELECT id, user_id, kind, dedup_key, payload, status, error_message, '
          'created_at, updated_at FROM sync_outbox '
          'WHERE user_id = ? ORDER BY created_at ASC, id ASC',
          variables: [Variable<String>(userId)],
        )
        .get();
    return rows.map((row) {
      final decoded = jsonDecode(row.read<String>('payload'));
      return OutboxItem(
        id: row.read<String>('id'),
        userId: row.read<String>('user_id'),
        kind: OutboxKind.parse(row.read<String>('kind')),
        dedupKey: row.read<String>('dedup_key'),
        payload: decoded is Map
            ? Map<String, dynamic>.from(decoded)
            : <String, dynamic>{},
        status: OutboxStatus.parse(row.read<String>('status')),
        errorMessage: row.readNullable<String>('error_message'),
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          row.read<int>('created_at'),
          isUtc: true,
        ),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          row.read<int>('updated_at'),
          isUtc: true,
        ),
      );
    }).toList();
  }

  @override
  Future<OutboxItem> enqueue(OutboxItem item) async {
    final createdMs = item.createdAt.toUtc().millisecondsSinceEpoch;
    final updatedMs = item.updatedAt.toUtc().millisecondsSinceEpoch;
    await _db.customStatement(
      'INSERT INTO sync_outbox '
      '(id, user_id, kind, dedup_key, payload, status, error_message, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT(user_id, kind, dedup_key) DO UPDATE SET '
      'payload = excluded.payload, status = \'pending\', '
      'error_message = NULL, updated_at = excluded.updated_at',
      [
        item.id,
        item.userId,
        item.kind.dbValue,
        item.dedupKey,
        jsonEncode(item.payload),
        item.status.dbValue,
        item.errorMessage,
        createdMs,
        updatedMs,
      ],
    );
    final rows = await listOutbox(item.userId);
    return rows.firstWhere(
      (existing) =>
          existing.kind == item.kind && existing.dedupKey == item.dedupKey,
      orElse: () => item,
    );
  }

  @override
  Future<void> markFailed(String id, String errorMessage) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.customStatement(
      'UPDATE sync_outbox SET status = \'failed\', error_message = ?, '
      'updated_at = ? WHERE id = ?',
      [errorMessage, now, id],
    );
  }

  @override
  Future<void> markPending(String id) async {
    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
    await _db.customStatement(
      'UPDATE sync_outbox SET status = \'pending\', error_message = NULL, '
      'updated_at = ? WHERE id = ?',
      [now, id],
    );
  }

  @override
  Future<void> remove(String id) async {
    await _db.customStatement('DELETE FROM sync_outbox WHERE id = ?', [id]);
  }

  @override
  Future<int> purgeOtherUsersCache(String activeUserId) async {
    return _db.customUpdate(
      'DELETE FROM connected_cache WHERE user_id <> ?',
      variables: [Variable<String>(activeUserId)],
      updates: {_db.connectedCache},
      updateKind: UpdateKind.delete,
    );
  }

  @override
  Future<int> expireStaleOutboxCaptures(
    String userId,
    Duration maxAge, {
    DateTime? now,
  }) async {
    final reference = (now ?? DateTime.now()).toUtc();
    final cutoffMs = reference.subtract(maxAge).millisecondsSinceEpoch;
    final nowMs = reference.millisecondsSinceEpoch;
    return _db.customUpdate(
      'UPDATE sync_outbox SET status = \'failed\', '
      'error_message = ?, updated_at = ? '
      'WHERE user_id = ? AND kind = ? AND status = \'pending\' '
      'AND created_at < ?',
      variables: [
        const Variable<String>(
          'Este registro superó el tiempo máximo de envío.',
        ),
        Variable<int>(nowMs),
        Variable<String>(userId),
        Variable<String>(OutboxKind.claimCapture.dbValue),
        Variable<int>(cutoffMs),
      ],
      updates: {_db.syncOutbox},
      updateKind: UpdateKind.update,
    );
  }

  @override
  Future<int> purgeOldFormDrafts(Duration maxAge, {DateTime? now}) async {
    final reference = (now ?? DateTime.now()).toUtc();
    final cutoffMs = reference.subtract(maxAge).millisecondsSinceEpoch;
    return _db.customUpdate(
      'DELETE FROM form_drafts WHERE updated_at < ?',
      variables: [Variable<int>(cutoffMs)],
      updates: {_db.formDrafts},
      updateKind: UpdateKind.delete,
    );
  }
}
