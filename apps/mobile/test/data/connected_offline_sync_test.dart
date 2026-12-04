import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qupa_wasi/data/local/app_database.dart';
import 'package:qupa_wasi/data/local/connected_offline_store.dart';
import 'package:qupa_wasi/data/location/device_location.dart';
import 'package:qupa_wasi/data/remote/supabase_account_repository.dart';
import 'package:qupa_wasi/domain/entities/geo_position.dart';
import 'package:qupa_wasi/presentation/account/connected_account_view_model.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/test_app.dart';

class _FakeRemoteAccountRepository extends SupabaseAccountRepository {
  _FakeRemoteAccountRepository(SupabaseClient client) : super(client, 'user-1');

  bool failNetwork = false;
  PostgrestException? claimError;
  final List<String> claimedCaptures = [];
  final List<(String, String)> updatedNotes = [];

  @override
  Future<AccountRow> profile() async {
    if (failNetwork) throw TimeoutException('offline');
    return {
      'id': 'user-1',
      'full_name': 'Estudiante UNP',
      'points': 50 + claimedCaptures.length * 10,
      'lifetime_points': 80 + claimedCaptures.length * 10,
      'streak_days': 2,
    };
  }

  @override
  Future<List<AccountRow>> activityPage(int offset) async {
    if (failNetwork) throw TimeoutException('offline');
    return [
      {
        'id': 'act-1',
        'type': 'recycle',
        'point_name': 'Arquitectura',
        'items': [
          {'qty': 2, 'material': 'pet'},
        ],
        'points': 20,
        'note': '',
        'created_at': '2026-12-03T12:00:00Z',
      },
    ];
  }

  @override
  Future<List<AccountRow>> rewards() async => [];

  @override
  Future<List<AccountRow>> redemptionsPage(int offset) async => [];

  @override
  Future<List<AccountRow>> points() async => [
    {'id': 'point-1', 'name': 'Arquitectura', 'lat': -5.1782, 'lng': -80.6556},
  ];

  @override
  Future<PendingReward?> loadPending() async => null;

  @override
  Future<void> claim(String captureId, GeoPosition? location) async {
    if (failNetwork) throw TimeoutException('offline');
    if (claimError != null) throw claimError!;
    claimedCaptures.add(captureId);
  }

  @override
  Future<void> updateNote(String activityId, String note) async {
    if (failNetwork) throw TimeoutException('offline');
    updatedNotes.add((activityId, note));
  }
}

void main() {
  setUp(resetPreferencesStore);

  late Directory tempDir;
  late SupabaseClient client;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('qupawasi_offline_sync_');
    client = SupabaseClient(
      'https://fixture.invalid',
      'sb_publishable_fixture',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });

  tearDown(() async {
    await client.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('SQLite guarda caché y cola offline al escanear sin red y sincroniza al reconectar', () async {
    final dbFile = File(p.join(tempDir.path, 'sync.sqlite'));
    final db = AppDatabase.inFile(dbFile);
    await db.ensureReady();
    final store = SqliteConnectedSyncStore(db);
    final repo = _FakeRemoteAccountRepository(client);

    final vm = ConnectedAccountViewModel(repo, offlineStore: store);
    addTearDown(vm.dispose);

    // 1. Primera carga online guarda caché en SQLite.
    await vm.refresh();
    expect(vm.profile?['points'], 50);
    expect(vm.points, hasLength(1));

    // 2. Sin conexión: una nueva instancia hidrata desde SQLite y permite
    // encolar un QR (sin duplicar si se escanea dos veces) y editar nota.
    repo.failNetwork = true;
    final vmOffline = ConnectedAccountViewModel(repo, offlineStore: store);
    addTearDown(vmOffline.dispose);
    await vmOffline.refresh(offline: true);
    expect(vmOffline.profile?['points'], 50);
    expect(vmOffline.points, hasLength(1));

    const captureUuid = '11111111-1111-4111-8111-111111111111';
    expect(
      await vmOffline.queueOfflineCapture(
        captureUuid,
        expectedPoint: 'point-1',
      ),
      isTrue,
    );
    expect(
      await vmOffline.queueOfflineCapture(
        captureUuid,
        expectedPoint: 'point-1',
      ),
      isTrue,
    );
    expect(
      await vmOffline.noteOrQueue('act-1', 'Nota offline', offline: true),
      SyncWriteOutcome.queued,
    );
    expect(vmOffline.pendingSyncCount, 2);
    expect(vmOffline.activity.first['note'], 'Nota offline');

    // 3. Reabrir SQLite conserva la cola pendiente.
    await db.close();
    final reopened = AppDatabase.inFile(dbFile);
    await reopened.ensureReady();
    addTearDown(reopened.close);
    final reopenedStore = SqliteConnectedSyncStore(reopened);

    // 4. Al volver internet, syncPending envía ambos en orden y actualiza saldo.
    repo.failNetwork = false;
    final vmOnline = ConnectedAccountViewModel(
      repo,
      offlineStore: reopenedStore,
    );
    addTearDown(vmOnline.dispose);
    final report = await vmOnline.syncPending();
    expect(report.synced, 2);
    expect(report.failed, 0);
    expect(vmOnline.outbox, isEmpty);
    expect(repo.claimedCaptures, [captureUuid]);
    expect(repo.updatedNotes, [('act-1', 'Nota offline')]);
    expect(vmOnline.profile?['points'], 60);
  });

  test(
    'rechazo de negocio en servidor marca item fallido sin bucle infinito',
    () async {
      final db = AppDatabase.inFile(File(p.join(tempDir.path, 'err.sqlite')));
      await db.ensureReady();
      addTearDown(db.close);
      final store = SqliteConnectedSyncStore(db);
      final repo = _FakeRemoteAccountRepository(client);
      final vm = ConnectedAccountViewModel(repo, offlineStore: store);
      addTearDown(vm.dispose);

      const captureUuid = '22222222-2222-4222-8222-222222222222';
      await vm.queueOfflineCapture(captureUuid);
      repo.claimError = const PostgrestException(
        message: 'La captura expiró o ya no está disponible.',
        code: 'P0001',
      );

      final report = await vm.syncPending(refreshAfter: false);
      expect(report.synced, 0);
      expect(report.failed, 1);
      expect(vm.hasFailedSync, isTrue);
      expect(vm.outbox.single.status, OutboxStatus.failed);
      expect(vm.outbox.single.errorMessage, contains('expiró'));

      await vm.dismissOutboxItem(vm.outbox.single.id);
      expect(vm.outbox, isEmpty);
    },
  );

  test(
    'findNearest expone LocationRequirement cuando falta activar GPS',
    () async {
      final repo = _FakeRemoteAccountRepository(client);
      final vm = ConnectedAccountViewModel(
        repo,
        locate: () async => throw const LocationRequirementException(
          LocationRequirement.serviceDisabled,
          'Activa la ubicación del dispositivo y vuelve a la app.',
        ),
      );
      addTearDown(vm.dispose);
      await vm.refresh();
      await vm.findNearest();
      expect(vm.locationRequirement, LocationRequirement.serviceDisabled);
      expect(vm.error, contains('ubicación'));
    },
  );

  test(
    'migración v3 a v4 crea connected_cache y sync_outbox sin perder datos',
    () async {
      final dbFile = File(p.join(tempDir.path, 'legacy_v3.sqlite'));
      final legacy = sqlite.sqlite3.open(dbFile.path);
      legacy.execute('''
      CREATE TABLE recycling_points (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        description TEXT NOT NULL,
        occupancy INTEGER NOT NULL,
        latitude REAL,
        longitude REAL,
        is_demo INTEGER NOT NULL DEFAULT 1,
        is_active INTEGER NOT NULL DEFAULT 1
      );
      CREATE TABLE app_flags ("key" TEXT NOT NULL PRIMARY KEY);
      INSERT INTO app_flags ("key") VALUES ('seeded');
      INSERT INTO recycling_points (id, name, description, occupancy, is_demo, is_active)
      VALUES ('p-v3', 'Tacho v3', 'Previo', 10, 0, 1);
      PRAGMA user_version = 3;
    ''');
      legacy.close();

      final upgraded = AppDatabase.inFile(dbFile);
      await upgraded.ensureReady();
      addTearDown(upgraded.close);

      final version =
          (await upgraded.customSelect('PRAGMA user_version').getSingle())
              .read<int>('user_version');
      expect(version, 4);
      final rows = await upgraded
          .customSelect("SELECT name FROM recycling_points WHERE id = 'p-v3'")
          .get();
      expect(rows.single.read<String>('name'), 'Tacho v3');

      final store = SqliteConnectedSyncStore(upgraded);
      await store.saveSection('u1', 'profile', {'points': 99});
      final snap = await store.loadSnapshot('u1');
      expect(snap.profile?['points'], 99);
    },
  );
}
