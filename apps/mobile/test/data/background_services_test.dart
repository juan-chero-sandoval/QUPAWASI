import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qupa_wasi/data/background/background_runners.dart';
import 'package:qupa_wasi/data/local/app_database.dart';
import 'package:qupa_wasi/data/local/connected_offline_store.dart';
import 'package:qupa_wasi/data/notifications/local_notifications_service.dart';
import 'package:qupa_wasi/data/preferences/background_preferences_store.dart';
import 'package:qupa_wasi/data/remote/supabase_account_repository.dart';
import 'package:qupa_wasi/domain/entities/background_sync_status.dart';
import 'package:qupa_wasi/domain/entities/geo_position.dart';
import 'package:qupa_wasi/domain/services/background_work_scheduler.dart';
import 'package:qupa_wasi/domain/services/streak_reminder_evaluator.dart';
import 'package:qupa_wasi/presentation/account/connected_account_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/test_app.dart';

class _RecordingNotificationSink extends LocalNotificationSink {
  bool throwOnShow = false;
  final List<(int, String?)> syncSuccesses = [];
  final List<int> reviewNeeded = [];
  final List<(String, String)> streakReminders = [];
  int cancelAllCalls = 0;

  @override
  Future<void> initialize({void Function(int targetTab)? onSelectTab}) async {}

  @override
  Future<int?> initialTargetTab() async => null;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> showSyncSuccess({
    required int syncedCount,
    String? confirmedRewardTitle,
  }) async {
    if (throwOnShow) throw StateError('Notification plugin failed');
    syncSuccesses.add((syncedCount, confirmedRewardTitle));
  }

  @override
  Future<void> showSyncReviewNeeded({required int failedCount}) async {
    if (throwOnShow) throw StateError('Notification plugin failed');
    reviewNeeded.add(failedCount);
  }

  @override
  Future<void> showStreakReminder({
    required String title,
    required String body,
  }) async {
    if (throwOnShow) throw StateError('Notification plugin failed');
    streakReminders.add((title, body));
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }
}

class _RecordingScheduler extends BackgroundWorkScheduler {
  int outboxCalls = 0;
  int expeditedCalls = 0;
  int catalogCalls = 0;
  int cancelCatalogCalls = 0;
  int streakCalls = 0;
  int cancelStreakCalls = 0;
  int maintenanceCalls = 0;
  int cancelAllCalls = 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> scheduleOutboxSync() async {
    outboxCalls++;
  }

  @override
  Future<void> scheduleExpeditedSync() async {
    expeditedCalls++;
  }

  @override
  Future<void> schedulePeriodicCatalogRefresh({
    Duration frequency = const Duration(hours: 12),
  }) async {
    catalogCalls++;
  }

  @override
  Future<void> cancelPeriodicCatalogRefresh() async {
    cancelCatalogCalls++;
  }

  @override
  Future<void> scheduleDailyStreakReminder() async {
    streakCalls++;
  }

  @override
  Future<void> cancelStreakReminder() async {
    cancelStreakCalls++;
  }

  @override
  Future<void> scheduleWeeklyMaintenance() async {
    maintenanceCalls++;
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }
}

class _FakeBgAccountRepository extends SupabaseAccountRepository {
  _FakeBgAccountRepository(SupabaseClient client, {String userId = 'user-bg'})
    : super(client, userId);

  final List<String> events = [];
  final Map<String, Object> claimErrorsByCapture = {};
  Object? defaultError;
  PendingReward? pendingReward;
  Object? redeemError;
  AccountRow redeemResult = {
    'id': 'red-1',
    'reward_id': 'rew-1',
    'reward_title': 'Vale Fotocopias',
    'cost': 50,
    'code': 'CODE-001',
    'created_at': '2026-12-10T15:00:00Z',
  };

  @override
  Future<AccountRow> profile() async {
    if (defaultError != null) throw defaultError!;
    return {
      'id': userId,
      'full_name': 'Estudiante UNP',
      'points': 120,
      'lifetime_points': 220,
      'streak_days': 4,
    };
  }

  @override
  Future<List<AccountRow>> activityPage(int offset) async {
    if (defaultError != null) throw defaultError!;
    return [
      {
        'id': 'act-1',
        'type': 'recycle',
        'point_name': 'Biblioteca',
        'items': [
          {'qty': 2, 'material': 'pet'},
        ],
        'points': 20,
        'note': '',
        'created_at': '2026-12-09T14:00:00Z',
      },
    ];
  }

  @override
  Future<List<AccountRow>> rewards() async {
    if (defaultError != null) throw defaultError!;
    return [
      {'id': 'rew-1', 'title': 'Vale Fotocopias', 'cost': 50, 'stock': 10},
    ];
  }

  @override
  Future<List<AccountRow>> redemptionsPage(int offset) async {
    if (defaultError != null) throw defaultError!;
    return [redeemResult];
  }

  @override
  Future<List<AccountRow>> points() async {
    if (defaultError != null) throw defaultError!;
    return [
      {'id': 'pt-1', 'name': 'Biblioteca', 'lat': -5.178, 'lng': -80.655},
    ];
  }

  @override
  Future<PendingReward?> loadPending() async => pendingReward;

  @override
  Future<PendingReward> prepareReward(String rewardId) async {
    pendingReward = PendingReward(rewardId, 'op-$rewardId-1');
    return pendingReward!;
  }

  @override
  Future<AccountRow> redeem(PendingReward pending) async {
    if (defaultError != null) throw defaultError!;
    if (redeemError != null) {
      if (redeemError is PostgrestException) {
        pendingReward = null;
      }
      throw redeemError!;
    }
    events.add('redeem:${pending.rewardId}:${pending.operationId}');
    pendingReward = null;
    return redeemResult;
  }

  @override
  Future<void> claim(String captureId, GeoPosition? location) async {
    if (defaultError != null) throw defaultError!;
    final specific = claimErrorsByCapture[captureId];
    if (specific != null) throw specific;
    events.add('claim:$captureId');
  }

  @override
  Future<void> updateNote(String activityId, String note) async {
    if (defaultError != null) throw defaultError!;
    events.add('note:$activityId:$note');
  }
}

void main() {
  setUp(resetPreferencesStore);

  late Directory tempDir;
  late SupabaseClient client;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('qupawasi_bg_services_');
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

  group('StreakReminderEvaluator (dominio puro)', () {
    const evaluator = StreakReminderEvaluator();

    test('respeta franja 18:00-20:59, racha activa y 1 aviso por día', () {
      // Fuera de franja (17:59 y 21:00)
      expect(
        evaluator
            .evaluate(
              enabled: true,
              nowLocal: DateTime(2026, 12, 10, 17, 59),
              streakDays: 3,
            )
            .shouldNotify,
        isFalse,
      );
      expect(
        evaluator
            .evaluate(
              enabled: true,
              nowLocal: DateTime(2026, 12, 10, 21, 0),
              streakDays: 3,
            )
            .shouldNotify,
        isFalse,
      );

      // Sin racha activa
      expect(
        evaluator
            .evaluate(
              enabled: true,
              nowLocal: DateTime(2026, 12, 10, 19, 0),
              streakDays: 0,
            )
            .shouldNotify,
        isFalse,
      );

      // Ya notificado hoy
      expect(
        evaluator
            .evaluate(
              enabled: true,
              nowLocal: DateTime(2026, 12, 10, 19, 30),
              streakDays: 3,
              lastReminderDate: '2026-12-10',
            )
            .shouldNotify,
        isFalse,
      );

      // Ya recicló hoy en caché online
      expect(
        evaluator
            .evaluate(
              enabled: true,
              nowLocal: DateTime(2026, 12, 10, 19, 30),
              streakDays: 3,
              recycleTimestampsLocal: [DateTime(2026, 12, 10, 11, 0)],
            )
            .shouldNotify,
        isFalse,
      );

      // Ya tiene captura QR en cola offline hoy
      expect(
        evaluator
            .evaluate(
              enabled: true,
              nowLocal: DateTime(2026, 12, 10, 19, 30),
              streakDays: 3,
              pendingCaptureTimestampsLocal: [DateTime(2026, 12, 10, 15, 0)],
            )
            .shouldNotify,
        isFalse,
      );

      // Elegible: notifica con singular y plural correctos
      final singleDay = evaluator.evaluate(
        enabled: true,
        nowLocal: DateTime(2026, 12, 10, 18, 0),
        streakDays: 1,
        recycleTimestampsLocal: [DateTime(2026, 12, 9, 16, 0)],
      );
      expect(singleDay.shouldNotify, isTrue);
      expect(singleDay.title, contains('1 día'));
      expect(singleDay.todayKey, '2026-12-10');

      final multiDay = evaluator.evaluate(
        enabled: true,
        nowLocal: DateTime(2026, 12, 10, 20, 59),
        streakDays: 5,
      );
      expect(multiDay.shouldNotify, isTrue);
      expect(multiDay.title, contains('5 días'));
    });
  });

  group('OutboxSyncRunner (SSB-01)', () {
    test(
      'sincroniza cola FIFO, confirma pendingReward, refresca caché y notifica',
      () async {
        final db = AppDatabase.inFile(File(p.join(tempDir.path, 's1.sqlite')));
        await db.ensureReady();
        addTearDown(db.close);
        final store = SqliteConnectedSyncStore(db);
        final repo = _FakeBgAccountRepository(client);
        repo.pendingReward = const PendingReward('rew-1', 'op-stable-123');
        final prefsStore = BackgroundPreferencesStore(SharedPreferencesAsync());
        await prefsStore.savePreferences(
          const BackgroundPreferences(syncNotificationsEnabled: true),
        );
        final notifications = _RecordingNotificationSink();

        final t0 = DateTime.utc(2026, 12, 10, 15, 0);
        await store.enqueue(
          OutboxItem(
            id: 'out-1',
            userId: repo.userId,
            kind: OutboxKind.claimCapture,
            dedupKey: 'cap-1',
            payload: {'captureId': 'cap-1'},
            status: OutboxStatus.pending,
            createdAt: t0,
            updatedAt: t0,
          ),
        );
        await store.enqueue(
          OutboxItem(
            id: 'out-2',
            userId: repo.userId,
            kind: OutboxKind.claimCapture,
            dedupKey: 'cap-2',
            payload: {'captureId': 'cap-2'},
            status: OutboxStatus.pending,
            createdAt: t0.add(const Duration(seconds: 1)),
            updatedAt: t0.add(const Duration(seconds: 1)),
          ),
        );
        await store.enqueue(
          OutboxItem(
            id: 'out-3',
            userId: repo.userId,
            kind: OutboxKind.updateNote,
            dedupKey: 'act-1',
            payload: {'activityId': 'act-1', 'note': 'Botellas limpias'},
            status: OutboxStatus.pending,
            createdAt: t0.add(const Duration(seconds: 2)),
            updatedAt: t0.add(const Duration(seconds: 2)),
          ),
        );

        final runner = OutboxSyncRunner(
          repository: repo,
          store: store,
          preferencesStore: prefsStore,
          notifications: notifications,
          accountEmail: 'estudiante@alumnos.unp.edu.pe',
          clock: () => DateTime.utc(2026, 12, 10, 15, 5),
        );

        final summary = await runner.run();
        expect(summary.synced, 3);
        expect(summary.failed, 0);
        expect(summary.remaining, 0);
        expect(summary.confirmedRewardTitle, 'Vale Fotocopias');
        expect(summary.shouldRetry, isFalse);
        expect(summary.reauthRequired, isFalse);
        expect(summary.outcome, BackgroundRunOutcome.ok);
        expect(repo.events, [
          'claim:cap-1',
          'claim:cap-2',
          'note:act-1:Botellas limpias',
          'redeem:rew-1:op-stable-123',
        ]);
        expect(await store.listOutbox(repo.userId), isEmpty);

        // Verifica caché refrescada y metadatos de última ejecución
        final snap = await store.loadSnapshot(repo.userId);
        expect(snap.profile?['points'], 120);
        expect(snap.redemptions, hasLength(1));

        final status = await prefsStore.loadStatus();
        expect(status.lastOutcome, BackgroundRunOutcome.ok);
        expect(status.lastSyncedCount, 4);
        expect(status.needsReauth, isFalse);

        // Verifica notificación emitida
        expect(notifications.syncSuccesses, [(3, 'Vale Fotocopias')]);
      },
    );

    test(
      'ante error transitorio o cooldown solicita reintento y conserva pending',
      () async {
        final db = AppDatabase.inFile(File(p.join(tempDir.path, 's2.sqlite')));
        await db.ensureReady();
        addTearDown(db.close);
        final store = SqliteConnectedSyncStore(db);
        final repo = _FakeBgAccountRepository(client);
        final prefsStore = BackgroundPreferencesStore(SharedPreferencesAsync());

        final t0 = DateTime.utc(2026, 12, 10, 15, 0);
        await store.enqueue(
          OutboxItem(
            id: 'out-1',
            userId: repo.userId,
            kind: OutboxKind.claimCapture,
            dedupKey: 'cap-net',
            payload: {'captureId': 'cap-net'},
            status: OutboxStatus.pending,
            createdAt: t0,
            updatedAt: t0,
          ),
        );

        repo.claimErrorsByCapture['cap-net'] = const SocketException('offline');
        final netSummary = await OutboxSyncRunner(
          repository: repo,
          store: store,
          preferencesStore: prefsStore,
          accountEmail: 'estudiante@alumnos.unp.edu.pe',
        ).run();
        expect(netSummary.shouldRetry, isTrue);
        expect(netSummary.failed, 0);
        expect(
          (await store.listOutbox(repo.userId)).single.status,
          OutboxStatus.pending,
        );

        // Ahora error de cooldown: tampoco debe marcarse failed
        repo.claimErrorsByCapture['cap-net'] = const PostgrestException(
          message: 'Espera unos segundos antes de registrar otro reciclaje.',
          code: 'P0001',
        );
        final cooldownSummary = await OutboxSyncRunner(
          repository: repo,
          store: store,
          preferencesStore: prefsStore,
          accountEmail: 'estudiante@alumnos.unp.edu.pe',
        ).run();
        expect(cooldownSummary.shouldRetry, isTrue);
        expect(cooldownSummary.failed, 0);
        expect(
          (await store.listOutbox(repo.userId)).single.status,
          OutboxStatus.pending,
        );
      },
    );

    test('error de negocio marca failed y continúa; fallo en notificaciones no rompe el worker', () async {
      final db = AppDatabase.inFile(File(p.join(tempDir.path, 's3.sqlite')));
      await db.ensureReady();
      addTearDown(db.close);
      final store = SqliteConnectedSyncStore(db);
      final repo = _FakeBgAccountRepository(client);
      final prefsStore = BackgroundPreferencesStore(SharedPreferencesAsync());
      await prefsStore.savePreferences(
        const BackgroundPreferences(syncNotificationsEnabled: true),
      );
      final notifications = _RecordingNotificationSink()..throwOnShow = true;

      final t0 = DateTime.utc(2026, 12, 10, 15, 0);
      await store.enqueue(
        OutboxItem(
          id: 'out-expired',
          userId: repo.userId,
          kind: OutboxKind.claimCapture,
          dedupKey: 'cap-expired',
          payload: {'captureId': 'cap-expired'},
          status: OutboxStatus.pending,
          createdAt: t0,
          updatedAt: t0,
        ),
      );
      await store.enqueue(
        OutboxItem(
          id: 'out-ok',
          userId: repo.userId,
          kind: OutboxKind.claimCapture,
          dedupKey: 'cap-ok',
          payload: {'captureId': 'cap-ok'},
          status: OutboxStatus.pending,
          createdAt: t0.add(const Duration(seconds: 1)),
          updatedAt: t0.add(const Duration(seconds: 1)),
        ),
      );

      repo.claimErrorsByCapture['cap-expired'] = const PostgrestException(
        message: 'El código QR caducó.',
        code: 'P0001',
      );

      final summary = await OutboxSyncRunner(
        repository: repo,
        store: store,
        preferencesStore: prefsStore,
        notifications: notifications,
        accountEmail: 'estudiante@alumnos.unp.edu.pe',
      ).run();

      expect(summary.synced, 1);
      expect(summary.failed, 1);
      expect(summary.shouldRetry, isFalse);
      final items = await store.listOutbox(repo.userId);
      expect(items, hasLength(1));
      expect(items.single.id, 'out-expired');
      expect(items.single.status, OutboxStatus.failed);
      expect(repo.events, ['claim:cap-ok']);
    });

    test('sesión inválida o cuenta no institucional exige reauth sin borrar outbox ni reintentar', () async {
      final db = AppDatabase.inFile(File(p.join(tempDir.path, 's4.sqlite')));
      await db.ensureReady();
      addTearDown(db.close);
      final store = SqliteConnectedSyncStore(db);
      final repo = _FakeBgAccountRepository(client);
      final prefsStore = BackgroundPreferencesStore(SharedPreferencesAsync());

      final t0 = DateTime.utc(2026, 12, 10, 15, 0);
      await store.enqueue(
        OutboxItem(
          id: 'out-1',
          userId: repo.userId,
          kind: OutboxKind.claimCapture,
          dedupKey: 'cap-1',
          payload: {'captureId': 'cap-1'},
          status: OutboxStatus.pending,
          createdAt: t0,
          updatedAt: t0,
        ),
      );

      // 1. Correo no institucional
      final badDomain = await OutboxSyncRunner(
        repository: repo,
        store: store,
        preferencesStore: prefsStore,
        accountEmail: 'alguien@gmail.com',
      ).run();
      expect(badDomain.reauthRequired, isTrue);
      expect(badDomain.shouldRetry, isFalse);
      expect((await store.listOutbox(repo.userId)), hasLength(1));

      // 2. AuthException en Supabase
      repo.defaultError = const AuthException('JWT expired');
      final expired = await OutboxSyncRunner(
        repository: repo,
        store: store,
        preferencesStore: prefsStore,
        accountEmail: 'estudiante@alumnos.unp.edu.pe',
      ).run();
      expect(expired.reauthRequired, isTrue);
      expect(expired.shouldRetry, isFalse);
      expect((await store.listOutbox(repo.userId)), hasLength(1));
      final status = await prefsStore.loadStatus();
      expect(status.needsReauth, isTrue);
      expect(status.lastOutcome, BackgroundRunOutcome.reauthRequired);
    });
  });

  group('CatalogRefreshRunner (SSB-02) y StreakReminderRunner (SSB-03)', () {
    test('CatalogRefreshRunner vacía cola pendiente y actualiza las 5 secciones de caché', () async {
      final db = AppDatabase.inFile(File(p.join(tempDir.path, 's5.sqlite')));
      await db.ensureReady();
      addTearDown(db.close);
      final store = SqliteConnectedSyncStore(db);
      final repo = _FakeBgAccountRepository(client);
      final prefsStore = BackgroundPreferencesStore(SharedPreferencesAsync());

      final t0 = DateTime.utc(2026, 12, 10, 10, 0);
      await store.enqueue(
        OutboxItem(
          id: 'out-cat',
          userId: repo.userId,
          kind: OutboxKind.updateNote,
          dedupKey: 'act-1',
          payload: {'activityId': 'act-1', 'note': 'Desde refresh'},
          status: OutboxStatus.pending,
          createdAt: t0,
          updatedAt: t0,
        ),
      );

      final summary = await CatalogRefreshRunner(
        repository: repo,
        store: store,
        preferencesStore: prefsStore,
        accountEmail: 'estudiante@alumnos.unp.edu.pe',
      ).run();

      expect(summary.synced, 1);
      expect(summary.failed, 0);
      expect(summary.shouldRetry, isFalse);
      final snap = await store.loadSnapshot(repo.userId);
      expect(snap.profile?['full_name'], 'Estudiante UNP');
      expect(snap.points, hasLength(1));
      expect(snap.rewards, hasLength(1));
      expect(snap.activity, hasLength(1));
      expect(snap.redemptions, hasLength(1));
    });

    test('StreakReminderRunner notifica una sola vez por día usando solo caché local', () async {
      final db = AppDatabase.inFile(File(p.join(tempDir.path, 's6.sqlite')));
      await db.ensureReady();
      addTearDown(db.close);
      final store = SqliteConnectedSyncStore(db);
      final prefsStore = BackgroundPreferencesStore(SharedPreferencesAsync());
      await prefsStore.savePreferences(
        const BackgroundPreferences(streakReminderEnabled: true),
      );
      final notifications = _RecordingNotificationSink();

      await store.saveSection('user-bg', 'profile', {'streak_days': 3});
      await store.saveSection('user-bg', 'activity', [
        {
          'id': 'act-prev',
          'type': 'recycle',
          'created_at': '2026-12-09T14:00:00Z',
        },
      ]);

      final runner = StreakReminderRunner(
        userId: 'user-bg',
        store: store,
        preferencesStore: prefsStore,
        notifications: notifications,
        clock: () => DateTime(2026, 12, 10, 19, 15),
      );

      expect(await runner.run(), isTrue);
      expect(notifications.streakReminders, hasLength(1));
      expect(notifications.streakReminders.single.$1, contains('3 días'));

      // Segunda ejecución el mismo día: no vuelve a notificar.
      expect(await runner.run(), isFalse);
      expect(notifications.streakReminders, hasLength(1));
    });
  });

  group('SQLite WAL y LocalMaintenanceRunner (SSB-04 / RNF-BG-06)', () {
    test('activa journal_mode=WAL y limpia caché ajena, QR > 24 h y borradores > 30 d sin tocar datos activos', () async {
      final dbFile = File(p.join(tempDir.path, 'maint.sqlite'));
      final db = AppDatabase.inFile(dbFile);
      await db.ensureReady();
      addTearDown(db.close);

      final modeRow = await db.customSelect('PRAGMA journal_mode').getSingle();
      expect(modeRow.data.values.first.toString().toLowerCase(), 'wal');

      final store = SqliteConnectedSyncStore(db);
      final now = DateTime.utc(2026, 12, 10, 20, 0);

      // Caché de usuario activo y de otro usuario previo
      await store.saveSection('user-active', 'profile', {'points': 50});
      await store.saveSection('user-old', 'profile', {'points': 999});

      // Captura QR expirada (> 24 h) y captura reciente (< 24 h)
      await store.enqueue(
        OutboxItem(
          id: 'old-cap',
          userId: 'user-active',
          kind: OutboxKind.claimCapture,
          dedupKey: 'cap-old',
          payload: {'captureId': 'cap-old'},
          status: OutboxStatus.pending,
          createdAt: now.subtract(const Duration(hours: 30)),
          updatedAt: now.subtract(const Duration(hours: 30)),
        ),
      );
      await store.enqueue(
        OutboxItem(
          id: 'fresh-cap',
          userId: 'user-active',
          kind: OutboxKind.claimCapture,
          dedupKey: 'cap-fresh',
          payload: {'captureId': 'cap-fresh'},
          status: OutboxStatus.pending,
          createdAt: now.subtract(const Duration(hours: 2)),
          updatedAt: now.subtract(const Duration(hours: 2)),
        ),
      );

      // Borradores en form_drafts: uno > 30 d y otro reciente
      await db.customStatement(
        'INSERT INTO form_drafts ("key", payload, updated_at) VALUES (?, ?, ?)',
        [
          'draft-old',
          '{"name":"viejo"}',
          now.subtract(const Duration(days: 40)).millisecondsSinceEpoch,
        ],
      );
      await db.customStatement(
        'INSERT INTO form_drafts ("key", payload, updated_at) VALUES (?, ?, ?)',
        [
          'draft-fresh',
          '{"name":"reciente"}',
          now.subtract(const Duration(days: 2)).millisecondsSinceEpoch,
        ],
      );

      final report = await LocalMaintenanceRunner(
        store: store,
        activeUserId: 'user-active',
        clock: () => now,
      ).run();

      expect(report.purgedCacheRows, 1);
      expect(report.expiredOutboxItems, 1);
      expect(report.purgedDrafts, 1);

      // Caché activa intacta, ajena purgada
      expect((await store.loadSnapshot('user-active')).profile?['points'], 50);
      expect((await store.loadSnapshot('user-old')).hasAnyData, isFalse);

      // Captura vieja marcada como failed; fresca permanece pending
      final outbox = await store.listOutbox('user-active');
      final oldItem = outbox.firstWhere((e) => e.id == 'old-cap');
      final freshItem = outbox.firstWhere((e) => e.id == 'fresh-cap');
      expect(oldItem.status, OutboxStatus.failed);
      expect(oldItem.errorMessage, contains('tiempo máximo'));
      expect(freshItem.status, OutboxStatus.pending);

      // Solo sobrevive el borrador reciente
      final drafts = await db
          .customSelect('SELECT "key" FROM form_drafts')
          .get();
      expect(drafts.map((r) => r.read<String>('key')).toList(), [
        'draft-fresh',
      ]);
    });
  });

  group('Disparadores en ConnectedAccountViewModel (SSB-01 y SSB-05)', () {
    test('encolar captura, nota o canje pendiente dispara scheduleOutboxSync y pausa dispara expedited', () async {
      final db = AppDatabase.inFile(File(p.join(tempDir.path, 'vm.sqlite')));
      await db.ensureReady();
      addTearDown(db.close);
      final store = SqliteConnectedSyncStore(db);
      final repo = _FakeBgAccountRepository(client);
      final scheduler = _RecordingScheduler();

      final vm = ConnectedAccountViewModel(
        repo,
        offlineStore: store,
        scheduler: scheduler,
      );
      addTearDown(vm.dispose);

      // Sin pendientes, pausar no programa tarea expedited
      await vm.scheduleBackgroundFlushOnPause();
      expect(scheduler.expeditedCalls, 0);

      // Encolar captura offline -> programa outboxSync
      const uuid = '11111111-1111-4111-8111-111111111111';
      expect(await vm.queueOfflineCapture(uuid), isTrue);
      expect(scheduler.outboxCalls, 1);

      // Encolar nota offline -> programa outboxSync
      expect(
        await vm.noteOrQueue('act-1', 'Nota sin red', offline: true),
        SyncWriteOutcome.queued,
      );
      expect(scheduler.outboxCalls, 2);

      // Al pausar con pendientes -> programa expeditedSync (SSB-05)
      await vm.scheduleBackgroundFlushOnPause();
      expect(scheduler.expeditedCalls, 1);

      // Canje con error transitorio -> guarda pendingReward y programa outboxSync
      repo.redeemError = const SocketException('lost connection');
      expect(await vm.redeem('rew-1'), isNull);
      expect(vm.pendingReward, isNotNull);
      expect(scheduler.outboxCalls, 3);
    });
  });
}
