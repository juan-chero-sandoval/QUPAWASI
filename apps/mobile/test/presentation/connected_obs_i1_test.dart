import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:qupa_wasi/core/theme/app_theme.dart';
import 'package:qupa_wasi/data/local/app_database.dart';
import 'package:qupa_wasi/data/local/connected_offline_store.dart';
import 'package:qupa_wasi/data/preferences/shared_preferences_repository.dart';
import 'package:qupa_wasi/data/remote/supabase_account_repository.dart';
import 'package:qupa_wasi/domain/entities/geo_position.dart';
import 'package:qupa_wasi/presentation/account/connected_account_view_model.dart';
import 'package:qupa_wasi/presentation/account/connected_pages.dart';
import 'package:qupa_wasi/presentation/account/widgets/material_format.dart';
import 'package:qupa_wasi/presentation/common/connection_view_model.dart';
import 'package:qupa_wasi/presentation/settings/app_settings_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/test_app.dart';

class _MemorySyncStore implements ConnectedSyncStore {
  final List<OutboxItem> _items = [];

  @override
  Future<CachedAccountSnapshot> loadSnapshot(String userId) async =>
      const CachedAccountSnapshot();

  @override
  Future<void> saveSection(
    String userId,
    String section,
    Object payload,
  ) async {}

  @override
  Future<List<OutboxItem>> listOutbox(String userId) async =>
      _items.where((e) => e.userId == userId).toList();

  @override
  Future<OutboxItem> enqueue(OutboxItem item) async {
    _items.removeWhere(
      (e) =>
          e.userId == item.userId &&
          e.kind == item.kind &&
          e.dedupKey == item.dedupKey,
    );
    _items.add(item);
    return item;
  }

  @override
  Future<void> markFailed(String id, String errorMessage) async {
    final index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _items[index] = _items[index].copyWith(
        status: OutboxStatus.failed,
        errorMessage: errorMessage,
      );
    }
  }

  @override
  Future<void> markPending(String id) async {
    final index = _items.indexWhere((e) => e.id == id);
    if (index != -1) {
      _items[index] = _items[index].copyWith(
        status: OutboxStatus.pending,
        clearError: true,
      );
    }
  }

  @override
  Future<void> remove(String id) async {
    _items.removeWhere((e) => e.id == id);
  }

  @override
  Future<int> purgeOtherUsersCache(String activeUserId) async => 0;

  @override
  Future<int> expireStaleOutboxCaptures(
    String userId,
    Duration maxAge, {
    DateTime? now,
  }) async => 0;

  @override
  Future<int> purgeOldFormDrafts(Duration maxAge, {DateTime? now}) async => 0;
}

class _Obs1FakeRepo extends SupabaseAccountRepository {
  _Obs1FakeRepo(SupabaseClient client) : super(client, 'user-obs1');

  List<AccountRow> activityRows = [
    {
      'id': 'act-1',
      'type': 'recycle',
      'capture_id': '11111111-1111-4111-8111-111111111111',
      'point_name': 'Arquitectura',
      'items': [
        {'qty': 3, 'material': 'can'},
        {'qty': 1, 'material': 'pet'},
      ],
      'points': 55,
      'note': '',
      'created_at': '2026-12-10T12:00:00Z',
    },
  ];

  AccountRow? nextPreview;
  Object? previewError;
  Object? claimError;
  final List<String> claimed = [];

  @override
  Future<AccountRow> profile() async => {
    'id': 'user-obs1',
    'full_name': 'Estudiante QA',
    'points': 55,
    'lifetime_points': 55,
    'streak_days': 1,
    'role': 'student',
  };

  @override
  Future<List<AccountRow>> activityPage(int offset) async =>
      offset == 0 ? activityRows : [];

  @override
  Future<List<AccountRow>> rewards() async => [];

  @override
  Future<List<AccountRow>> redemptionsPage(int offset) async => [];

  @override
  Future<List<AccountRow>> points() async => [
    {
      'id': 'point-arq',
      'name': 'Arquitectura',
      'lat': -5.1782,
      'lng': -80.6556,
      'note': 'Pabellón',
      'hours': '8:00 - 18:00',
    },
  ];

  @override
  Future<PendingReward?> loadPending() async => null;

  @override
  Future<AccountRow> preview(String captureId) async {
    if (previewError != null) throw previewError!;
    return nextPreview ??
        {
          'id': captureId,
          'point_id': 'point-arq',
          'point_name': 'Arquitectura',
          'items': [
            {'qty': 2, 'material': 'aluminum'},
          ],
          'requires_location': false,
          'already_claimed': false,
        };
  }

  @override
  Future<void> claim(String captureId, GeoPosition? location) async {
    if (claimError != null) throw claimError!;
    claimed.add(captureId);
  }
}

Future<Widget> _buildConnectedHost({
  required ConnectedAccountViewModel account,
  required ConnectionViewModel connection,
  required Future<void> Function() onSignOut,
  Future<String?> Function()? scanQr,
}) async {
  resetPreferencesStore();
  final settings = AppSettingsViewModel(
    SharedPreferencesRepository(SharedPreferencesAsync()),
  );
  await settings.load();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<ConnectedAccountViewModel>.value(value: account),
      ChangeNotifierProvider<ConnectionViewModel>.value(value: connection),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: ConnectedPages(
        settings: settings,
        onSignOut: onSignOut,
        scanQr: scanQr,
      ),
    ),
  );
}

void main() {
  late SupabaseClient client;

  setUp(() {
    resetPreferencesStore();
    client = SupabaseClient(
      'https://fixture.invalid',
      'sb_publishable_fixture',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });

  tearDown(() async {
    await client.dispose();
  });

  test('OBS-07: formatRecycledItems traduce codigos tecnicos a español', () {
    expect(formatRecycledMaterial('pet', quantity: 1), 'Botella PET');
    expect(formatRecycledMaterial('pet', quantity: 5), 'Botellas PET');
    expect(formatRecycledMaterial('can', quantity: 1), 'Lata de aluminio');
    expect(
      formatRecycledMaterial('aluminum', quantity: 3),
      'Latas de aluminio',
    );
    expect(
      formatRecycledItems([
        {'qty': 1, 'material': 'pet'},
        {'qty': 3, 'material': 'can'},
      ]),
      '1 × Botella PET, 3 × Latas de aluminio',
    );
  });

  testWidgets(
    'OBS-01: cerrar sesion solicita confirmacion antes de ejecutar onSignOut',
    (tester) async {
      final repo = _Obs1FakeRepo(client);
      final account = ConnectedAccountViewModel(repo);
      final connection = ConnectionViewModel(
        changes: const Stream<bool>.empty(),
        check: () async => true,
      );
      addTearDown(account.dispose);
      addTearDown(connection.dispose);
      await account.refresh();

      var signOuts = 0;
      await tester.pumpWidget(
        await _buildConnectedHost(
          account: account,
          connection: connection,
          onSignOut: () async => signOuts++,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(navTab('Perfil'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.text('¿Cerrar sesión?'), findsOneWidget);
      expect(signOuts, 0);

      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      expect(signOuts, 0);

      await tester.tap(find.byTooltip('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(signOuts, 1);
    },
  );

  testWidgets(
    'OBS-04 y OBS-06: modo offline usa lenguaje amigable sin SQLite/Supabase y muestra aviso en Mapa',
    (tester) async {
      final store = _MemorySyncStore();
      final repo = _Obs1FakeRepo(client);
      final account = ConnectedAccountViewModel(repo, offlineStore: store);
      final connection = ConnectionViewModel(
        changes: Stream<bool>.value(false),
        check: () async => false,
      );
      addTearDown(account.dispose);
      addTearDown(connection.dispose);
      await account.refresh();
      await account.queueOfflineCapture(
        '22222222-2222-4222-8222-222222222222',
        expectedPoint: 'point-arq',
      );

      await tester.pumpWidget(
        await _buildConnectedHost(
          account: account,
          connection: connection,
          onSignOut: () async {},
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Estás sin conexión'), findsOneWidget);
      expect(
        find.text(
          'Puedes seguir registrando tus reciclajes. Los datos se sincronizarán automáticamente cuando recuperes Internet.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('SQLite'), findsNothing);
      expect(find.textContaining('Modo local activo'), findsNothing);
      expect(find.textContaining('Supabase'), findsNothing);

      // Ir a Mapa y verificar aviso dentro del area del mapa.
      await tester.tap(navTab('Mapa'));
      await tester.pumpAndSettle();
      expect(
        find.text('Mapa geográfico no disponible sin conexión a Internet.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'OBS-05: mapa conectado muestra distancia en kilometros cuando >= 1000 m',
    (tester) async {
      final repo = _Obs1FakeRepo(client);
      // Posicion ~35.3 km al sur de Arquitectura (-5.1782, -80.6556).
      final account = ConnectedAccountViewModel(
        repo,
        locate: () async => const GeoPosition(-5.4952, -80.6556),
      );
      // Offline evita descargas HTTP de mosaicos OSM en prueba de widget.
      final connection = ConnectionViewModel(
        changes: Stream<bool>.value(false),
        check: () async => false,
      );
      addTearDown(account.dispose);
      addTearDown(connection.dispose);
      await account.refresh();

      await tester.pumpWidget(
        await _buildConnectedHost(
          account: account,
          connection: connection,
          onSignOut: () async {},
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(navTab('Mapa'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Buscar el tacho más cercano'));

      expect(find.textContaining('Arquitectura · 35.'), findsOneWidget);
      expect(find.textContaining(' km'), findsOneWidget);
      expect(find.textContaining('352'), findsNothing);
    },
  );

  testWidgets(
    'OBS-07 y OBS-08: Reciclar muestra materiales en español y QR repetido muestra aviso especifico sin registrar',
    (tester) async {
      final repo = _Obs1FakeRepo(client)
        ..nextPreview = {
          'id': '11111111-1111-4111-8111-111111111111',
          'point_id': 'point-arq',
          'point_name': 'Arquitectura',
          'items': [
            {'qty': 2, 'material': 'pet'},
          ],
          'requires_location': false,
          'already_claimed': true,
        };
      final account = ConnectedAccountViewModel(repo);
      final connection = ConnectionViewModel(
        changes: const Stream<bool>.empty(),
        check: () async => true,
      );
      addTearDown(account.dispose);
      addTearDown(connection.dispose);
      await account.refresh();

      await tester.pumpWidget(
        await _buildConnectedHost(
          account: account,
          connection: connection,
          onSignOut: () async {},
          scanQr: () async => '11111111-1111-4111-8111-111111111111',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(navTab('Reciclar'));
      await tester.pumpAndSettle();

      expect(
        find.text('3 × Latas de aluminio, 1 × Botella PET'),
        findsOneWidget,
      );

      await tester.tap(find.text('Escanear QR del tacho'));
      await tester.pumpAndSettle();

      expect(find.text('Confirmar depósito'), findsNothing);
      expect(find.text('Depósito registrado'), findsNothing);
      expect(
        find.text(
          'Este código QR ya fue registrado. No se agregarán EcoPuntos adicionales.',
        ),
        findsOneWidget,
      );
      expect(repo.claimed, isEmpty);
    },
  );

  testWidgets(
    'OBS-09: cooldown de deposito muestra toast y contador regresivo sin mostrar "No se pudo actualizar"',
    (tester) async {
      final repo = _Obs1FakeRepo(client)
        ..claimError = const PostgrestException(
          message: 'Espera 12 segundos antes de registrar otro reciclaje.',
          code: 'P0001',
        );
      final account = ConnectedAccountViewModel(repo);
      final connection = ConnectionViewModel(
        changes: const Stream<bool>.empty(),
        check: () async => true,
      );
      var accountDisposed = false;
      addTearDown(() {
        if (!accountDisposed) account.dispose();
      });
      addTearDown(connection.dispose);
      await account.refresh();

      await tester.pumpWidget(
        await _buildConnectedHost(
          account: account,
          connection: connection,
          onSignOut: () async {},
          scanQr: () async => '33333333-3333-4333-8333-333333333333',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(navTab('Reciclar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Escanear QR del tacho'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Confirmar depósito'), findsOneWidget);
      expect(find.text('2 × Latas de aluminio'), findsOneWidget);

      await tester.tap(find.text('Registrar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('No se pudo actualizar'), findsNothing);
      expect(
        find.textContaining('Espera 12 segundos antes de registrar'),
        findsOneWidget,
      );
      expect(find.textContaining('Disponible en '), findsOneWidget);
      expect(account.isOnCooldown, isTrue);

      // Limpiar toast y timers pendientes antes de finalizar el widget test.
      await tester.pumpWidget(const SizedBox.shrink());
      accountDisposed = true;
      account.dispose();
      await tester.pump(const Duration(seconds: 6));
    },
  );

  testWidgets(
    'OBS-10 (I2-17): QR caducado muestra error exacto y NO ofrece guardarlo en cola offline',
    (tester) async {
      final store = _MemorySyncStore();
      final repo = _Obs1FakeRepo(client)
        ..previewError = const PostgrestException(
          message: 'Este código QR ha caducado. Solicita un nuevo código en el tacho.',
          code: 'P0001',
        );
      final account = ConnectedAccountViewModel(repo, offlineStore: store);
      final connection = ConnectionViewModel(
        changes: const Stream<bool>.empty(),
        check: () async => true,
      );
      addTearDown(account.dispose);
      addTearDown(connection.dispose);
      await account.refresh();

      await tester.pumpWidget(
        await _buildConnectedHost(
          account: account,
          connection: connection,
          onSignOut: () async {},
          scanQr: () async => '20000000-0000-4000-8000-000000000017',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(navTab('Reciclar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Escanear QR del tacho'));
      await tester.pumpAndSettle();

      expect(find.text('Guardar reciclaje sin conexión'), findsNothing);
      expect(account.outbox, isEmpty);
      expect(
        find.text(
          'Este código QR ha caducado. Solicita un nuevo código en el tacho.',
        ),
        findsOneWidget,
      );
    },
  );

  test('OBS-09: cooldown en syncPending conserva item pendiente sin marcarlo fallido y 4 QR sincronizan en lote', () async {
    final tempDir = await Directory.systemTemp.createTemp('qupawasi_batch_');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    final db = AppDatabase.inFile(File(p.join(tempDir.path, 'batch.sqlite')));
    await db.ensureReady();
    addTearDown(db.close);
    final store = SqliteConnectedSyncStore(db);

    final repo = _Obs1FakeRepo(client);
    final vm = ConnectedAccountViewModel(repo, offlineStore: store);
    addTearDown(vm.dispose);

    for (final id in [
      '44444444-4444-4444-8444-444444444407',
      '44444444-4444-4444-8444-444444444408',
      '44444444-4444-4444-8444-444444444409',
      '44444444-4444-4444-8444-444444444410',
    ]) {
      await vm.queueOfflineCapture(id, expectedPoint: 'point-arq');
    }

    // Simular cooldown temporal en el primer intento.
    repo.claimError = const PostgrestException(
      message: 'Espera 10 segundos antes de registrar otro reciclaje.',
      code: 'P0001',
    );
    final paused = await vm.syncPending(refreshAfter: false);
    expect(paused.synced, 0);
    expect(paused.failed, 0);
    expect(vm.pendingSyncCount, 4);
    expect(vm.hasFailedSync, isFalse);
    expect(vm.isOnCooldown, isTrue);

    // Al pasar el cooldown, los 4 QR se sincronizan completos.
    repo.claimError = null;
    final report = await vm.syncPending(refreshAfter: false);
    expect(report.synced, 4);
    expect(report.failed, 0);
    expect(vm.outbox, isEmpty);
    expect(repo.claimed, hasLength(4));
  });
}
