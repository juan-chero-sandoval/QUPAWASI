import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:qupa_wasi/core/theme/app_palette.dart';
import 'package:qupa_wasi/core/theme/app_theme.dart';
import 'package:qupa_wasi/core/widgets/category_filter_bar.dart';
import 'package:qupa_wasi/data/preferences/shared_preferences_repository.dart';
import 'package:qupa_wasi/data/remote/supabase_account_repository.dart';
import 'package:qupa_wasi/presentation/account/connected_account_view_model.dart';
import 'package:qupa_wasi/presentation/account/connected_pages.dart';
import 'package:qupa_wasi/presentation/account/widgets/redemption_code_sheet.dart';
import 'package:qupa_wasi/presentation/account/widgets/redemption_confirm_sheet.dart';
import 'package:qupa_wasi/presentation/account/widgets/redemption_history_card.dart';
import 'package:qupa_wasi/presentation/account/widgets/reward_card.dart';
import 'package:qupa_wasi/presentation/account/widgets/reward_category_icon.dart';
import 'package:qupa_wasi/presentation/common/connection_view_model.dart';
import 'package:qupa_wasi/presentation/settings/app_settings_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/test_app.dart';

double _contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final light = math.max(l1, l2);
  final dark = math.min(l1, l2);
  return (light + 0.05) / (dark + 0.05);
}

class _Obs2FakeRepo extends SupabaseAccountRepository {
  _Obs2FakeRepo(SupabaseClient client) : super(client, 'user-obs2');

  int pointsBalance = 165;
  PendingReward? savedPending;
  int transientRedeemFailuresRemaining = 0;
  PostgrestException? businessRedeemError;
  Completer<AccountRow>? slowRedeem;
  final List<PendingReward> redeemAttempts = [];
  final List<String> canceledIds = [];

  List<AccountRow> rewardRows = [
    {
      'id': 'rew-yape-5',
      'title': 'Yapeo de S/ 5.00',
      'detail': 'Se envía a tu número Yape registrado.',
      'partner': 'Módulo Q’UPA WASI',
      'cost': 450,
      'stock': 10,
      'category_id': 'cat-yape',
      'categories': {'name': 'Yape'},
    },
    {
      'id': 'rew-recarga-1',
      'title': 'Recarga S/ 1.00',
      'detail': 'Saldo para cualquier operador.',
      'partner': 'Módulo Q’UPA WASI',
      'cost': 100,
      'stock': 10,
      'category_id': 'cat-mobile',
      'categories': {'name': 'Saldo móvil'},
    },
    {
      'id': 'rew-foto',
      'title': '50% en fotocopias',
      'detail': 'Hasta 20 páginas en el módulo de la biblioteca.',
      'partner': 'Biblioteca UNP',
      'cost': 80,
      'stock': 5,
      'category_id': 'cat-photo',
      'categories': {'name': 'Fotocopias'},
    },
    {
      'id': 'rew-cafe',
      'title': 'Café americano gratis',
      'detail': 'Un café de 8 oz en la cafetería de Ingeniería.',
      'partner': 'Cafetería Ingeniería',
      'cost': 220,
      'stock': 3,
      'category_id': 'cat-cafe',
      'categories': {'name': 'Cafetería'},
    },
  ];

  List<AccountRow> redemptionRows = [
    {
      'id': 'red-1',
      'reward_title': '50% en fotocopias',
      'cost': 80,
      'code': 'ECO-ABCDEF1234567890ABCDEF1234567890',
      'created_at': '2026-12-09T16:40:00Z',
      'fulfilled': false,
      'canceled_at': null,
      'stock_reserved': true,
    },
  ];

  @override
  Future<AccountRow> profile() async => {
    'id': 'user-obs2',
    'full_name': 'Estudiante Premios',
    'points': pointsBalance,
    'lifetime_points': 245,
    'streak_days': 2,
    'role': 'student',
  };

  @override
  Future<List<AccountRow>> activityPage(int offset) async => [];

  @override
  Future<List<AccountRow>> rewards() async => rewardRows;

  @override
  Future<List<AccountRow>> redemptionsPage(int offset) async =>
      offset == 0 ? redemptionRows : [];

  @override
  Future<List<AccountRow>> points() async => [];

  @override
  Future<PendingReward?> loadPending() async => savedPending;

  @override
  Future<PendingReward> prepareReward(String rewardId) async {
    savedPending ??= PendingReward(
      rewardId,
      'op-fixed-${rewardId.hashCode.abs()}',
    );
    return savedPending!;
  }

  @override
  Future<AccountRow> redeem(PendingReward pending) async {
    redeemAttempts.add(pending);
    if (slowRedeem case final gate?) {
      final result = await gate.future;
      savedPending = null;
      return result;
    }
    if (transientRedeemFailuresRemaining > 0) {
      transientRedeemFailuresRemaining--;
      throw const SocketException('Network unreachable');
    }
    if (businessRedeemError != null) {
      savedPending = null;
      throw businessRedeemError!;
    }
    final reward = rewardRows.firstWhere(
      (r) => r['id'] == pending.rewardId,
      orElse: () => {'title': 'Recompensa', 'cost': 100},
    );
    final cost = reward['cost'] as int;
    pointsBalance -= cost;
    final created = <String, dynamic>{
      'id': 'red-${redeemAttempts.length + 1}',
      'reward_title': reward['title'],
      'cost': cost,
      'code': 'ECO-99887766554433221100AABBCCDDEEFF',
      'created_at': '2026-12-10T15:30:00Z',
      'fulfilled': false,
      'canceled_at': null,
      'stock_reserved': true,
    };
    redemptionRows = [created, ...redemptionRows];
    savedPending = null;
    return created;
  }

  @override
  Future<void> cancel(String redemptionId) async {
    canceledIds.add(redemptionId);
    redemptionRows = redemptionRows.map((row) {
      if (row['id'] == redemptionId) {
        pointsBalance += (row['cost'] as int? ?? 0);
        return {...row, 'canceled_at': '2026-12-10T16:00:00Z'};
      }
      return row;
    }).toList();
  }
}

Widget _localizedApp({required Widget child, ThemeData? theme}) => MaterialApp(
  theme: theme ?? AppTheme.light(),
  locale: const Locale('es'),
  supportedLocales: const [Locale('es'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: child,
);

Future<Widget> _buildConnectedRewardsHost({
  required ConnectedAccountViewModel account,
  required ConnectionViewModel connection,
  ThemeData? theme,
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
    child: _localizedApp(
      theme: theme,
      child: ConnectedPages(settings: settings, onSignOut: () async {}),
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

  test('OBS-11 y OBS-15: mapeo de iconos por categoria y normalizacion de copy Yape', () {
    expect(
      rewardIconFor({
        'title': 'Yapeo de S/ 5.00',
        'categories': {'name': 'Yape'},
      }),
      Icons.account_balance_wallet_outlined,
    );
    expect(
      rewardIconFor({
        'title': 'Recarga S/ 1.00',
        'categories': {'name': 'Saldo móvil'},
      }),
      Icons.phone_android,
    );
    expect(
      rewardIconFor({
        'title': '20% en cafetería UNP',
        'categories': {'name': 'Cafetería'},
      }),
      Icons.local_cafe_outlined,
    );
    expect(
      rewardIconFor({
        'title': '50% en fotocopias',
        'categories': {'name': 'Fotocopias'},
      }),
      Icons.description_outlined,
    );
    expect(
      rewardIconFor({
        'title': 'Cuaderno ecológico',
        'categories': {'name': 'Librería y útiles'},
      }),
      Icons.menu_book,
    );
    expect(
      rewardIconFor({'title': 'Premio sorpresa'}),
      Icons.card_giftcard_outlined,
    );

    expect(
      rewardDisplayDescription({
        'title': 'Yapeo de S/ 5.00',
        'detail': 'Se envía a tu número Yape registrado.',
        'categories': {'name': 'Yape'},
      }),
      isNot(contains('registrado')),
    );
    expect(
      rewardClaimInstructions({
        'title': 'Recarga S/ 1.00',
        'categories': {'name': 'Saldo móvil'},
      }),
      contains('código de canje'),
    );
  });

  testWidgets(
    'OBS-12: RewardCard valida saldo limite (exacto y -1), agotado y layout 320 dp texto 2x',
    (tester) async {
      final reward = {
        'id': 'r1',
        'title': '50% en fotocopias',
        'detail': 'Hasta 20 páginas en biblioteca.',
        'cost': 80,
        'stock': 3,
        'categories': {'name': 'Fotocopias'},
      };

      // Saldo exacto = 80 → Disponible y habilitado.
      await tester.pumpWidget(
        _localizedApp(
          child: Scaffold(
            body: RewardCard(
              reward: reward,
              availablePoints: 80,
              canRedeem: true,
              onRedeem: () {},
            ),
          ),
        ),
      );
      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text('Quedan 3 unidades'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );

      // Un punto menos = 79 → Bloqueado y "Te falta 1 EcoPunto".
      await tester.pumpWidget(
        _localizedApp(
          child: Scaffold(
            body: RewardCard(
              reward: reward,
              availablePoints: 79,
              canRedeem: true,
              onRedeem: () {},
            ),
          ),
        ),
      );
      expect(find.text('Bloqueado'), findsOneWidget);
      expect(find.text('Te falta 1 EcoPunto'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );

      // 320 dp con texto 2x en tema oscuro sin overflow.
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        _localizedApp(
          theme: AppTheme.dark(),
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: RewardCard(
                reward: {...reward, 'stock': 0},
                availablePoints: 200,
                canRedeem: true,
                onRedeem: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Agotado'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'OBS-13 y OBS-14: CategoryFilterBar muestra indicador lateral en ancho angosto y se oculta en pantalla ancha',
    (tester) async {
      final items = const [
        CategoryFilterItem(id: null, label: 'Todas'),
        CategoryFilterItem(id: 'yape', label: 'Yape'),
        CategoryFilterItem(id: 'movil', label: 'Saldo móvil'),
        CategoryFilterItem(id: 'cafe', label: 'Cafetería'),
        CategoryFilterItem(id: 'foto', label: 'Fotocopias'),
        CategoryFilterItem(id: 'lib', label: 'Librería y útiles'),
      ];
      String? selected;

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(340, 600);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _localizedApp(
          child: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => CategoryFilterBar(
                items: items,
                selectedId: selected,
                onSelected: (id) => setState(() => selected = id),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Ver más categorías'), findsOneWidget);
      expect(find.byTooltip('Categorías anteriores'), findsNothing);

      await tester.tap(find.byTooltip('Ver más categorías'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Categorías anteriores'), findsOneWidget);

      // En ancho amplio donde caben todos los chips (incluso con fuente Ahem),
      // no deben mostrarse indicadores laterales.
      tester.view.physicalSize = const Size(1400, 600);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Ver más categorías'), findsNothing);
    },
  );

  testWidgets(
    'OBS-17: modal de confirmacion deshabilita el boton final al perder Internet y lo rehabilita al volver',
    (tester) async {
      final internet = StreamController<bool>.broadcast();
      addTearDown(internet.close);
      final connection = ConnectionViewModel(
        changes: internet.stream,
        check: () async => true,
      );
      addTearDown(connection.dispose);

      await tester.pumpWidget(
        _localizedApp(
          child: Scaffold(
            body: RedemptionConfirmSheet(
              reward: const {
                'id': 'rew-recarga-1',
                'title': 'Recarga S/ 1.00',
                'cost': 100,
                'categories': {'name': 'Saldo móvil'},
              },
              availablePoints: 165,
              connection: connection,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('¿Cómo recibir tu premio?'), findsOneWidget);
      expect(
        find.text('Te quedarán 65 EcoPuntos disponibles.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Canjear'))
            .onPressed,
        isNotNull,
      );

      // Se cae Internet mientras el modal sigue abierto.
      internet.add(false);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Sin conexión a Internet. Conéctate para confirmar este canje.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Canjear'))
            .onPressed,
        isNull,
      );

      // Regresa Internet.
      internet.add(true);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Canjear'))
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'OBS-18: Canje registrado destaca el premio, abre Ver codigo con contraste WCAG >= 4.5:1 en claro/oscuro y copia',
    (tester) async {
      // Validacion matematica WCAG AA del par usado en RedemptionCodeSheet.
      expect(
        _contrastRatio(AppPalette.light.onNotice, AppPalette.light.notice),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppPalette.dark.onNotice, AppPalette.dark.notice),
        greaterThanOrEqualTo(4.5),
      );

      String? copiedCode;
      const longCode = 'ECO-11223344556677889900AABBCCDDEEFF';
      await tester.pumpWidget(
        _localizedApp(
          theme: AppTheme.dark(),
          child: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showRedemptionSuccessSheet(
                  context: context,
                  redemption: const {
                    'reward_title': '50% en fotocopias',
                    'cost': 80,
                    'code': longCode,
                    'created_at': '2026-12-09T16:40:00Z',
                  },
                  onCopy: (value) async => copiedCode = value,
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      expect(find.text('Canje registrado'), findsOneWidget);
      expect(find.text('50% en fotocopias'), findsOneWidget);
      expect(find.text('-80 EcoPuntos'), findsOneWidget);
      // En la pantalla de exito el codigo largo queda reservado a "Ver codigo".
      expect(find.text(longCode), findsNothing);

      await tester.tap(find.text('Ver código'));
      await tester.pumpAndSettle();

      final codeWidget = tester.widget<SelectableText>(
        find.byKey(const ValueKey('redemption-code-value')),
      );
      expect(codeWidget.data, longCode);
      expect(codeWidget.style?.color, AppPalette.dark.onNotice);
      expect(codeWidget.style?.color, isNot(AppPalette.dark.brandStrong));

      await tester.tap(find.text('Copiar código'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(copiedCode, longCode);
      expect(find.text('Código copiado'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets(
    'OBS-16, OBS-19 y OBS-20: triple tap solo registra 1 canje, Mis canjes oculta codigo largo con fecha/hora y cancelar advierte',
    (tester) async {
      final repo = _Obs2FakeRepo(client);
      final account = ConnectedAccountViewModel(
        repo,
        reconnectRetryDelays: const [Duration.zero, Duration.zero],
      );
      final connection = ConnectionViewModel(
        changes: const Stream<bool>.empty(),
        check: () async => true,
      );
      addTearDown(account.dispose);
      addTearDown(connection.dispose);
      await account.refresh();

      await tester.pumpWidget(
        await _buildConnectedRewardsHost(
          account: account,
          connection: connection,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(navTab('Premios'));
      await tester.pumpAndSettle();

      // Abrir confirmacion de "50% en fotocopias" y hacer 3 taps seguidos en Canjear.
      await scrollTo(tester, find.text('50% en fotocopias'));
      final fotoCard = find.ancestor(
        of: find.text('50% en fotocopias'),
        matching: find.byType(RewardCard),
      );
      await tapVisible(
        tester,
        find.descendant(of: fotoCard, matching: find.text('Canjear')),
      );
      expect(find.text('Canjear recompensa'), findsOneWidget);

      final confirmButton = find.widgetWithText(FilledButton, 'Canjear').last;
      await tester.tap(confirmButton);
      await tester.tap(confirmButton, warnIfMissed: false);
      await tester.tap(confirmButton, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(repo.redeemAttempts, hasLength(1));
      expect(repo.pointsBalance, 85);
      expect(find.text('Canje registrado'), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();

      // Revisar "Mis canjes": sin codigo largo expuesto, con fecha/hora y Ver codigo.
      await scrollTo(tester, find.text('Mis canjes'));
      expect(
        find.textContaining('ECO-ABCDEF1234567890ABCDEF1234567890'),
        findsNothing,
      );
      expect(find.byType(RedemptionHistoryCard), findsNWidgets(2));
      expect(find.text('Ver código'), findsWidgets);

      // Cancelar canje: primero Volver (sin cambios), luego confirmar con advertencias.
      await tapVisible(tester, find.text('Cancelar canje').first);
      expect(find.text('¿Cancelar este canje?'), findsOneWidget);
      expect(
        find.textContaining('quedará anulado de forma permanente'),
        findsOneWidget,
      );
      expect(find.textContaining('Se devolverán 80 EcoPuntos'), findsOneWidget);

      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      expect(repo.canceledIds, isEmpty);

      await tapVisible(tester, find.text('Cancelar canje').first);
      await tester.tap(find.text('Sí, cancelar canje'));
      await tester.pumpAndSettle();
      expect(repo.canceledIds, hasLength(1));
      expect(repo.pointsBalance, 165);
    },
  );

  test('OBS-21 (unit): syncPendingReward reintenta automaticamente tras fallo transitorio con el mismo operationId y limpia en P0001', () async {
    final repo = _Obs2FakeRepo(client)
      ..transientRedeemFailuresRemaining =
          2; // 1er fallo en redeem, 2do en 1er intento de reconnect
    final vm = ConnectedAccountViewModel(
      repo,
      reconnectRetryDelays: const [Duration.zero, Duration.zero],
    );
    addTearDown(vm.dispose);

    // Intento inicial falla por red → guarda pendingReward sin descontar.
    final first = await vm.redeem('rew-recarga-1');
    expect(first, isNull);
    expect(vm.pendingReward, isNotNull);
    final opId = vm.pendingReward!.operationId;
    expect(repo.pointsBalance, 165);

    // Al reconectar: 1er intento transitorio falla, 2do de backoff tiene exito.
    final synced = await vm.syncPendingReward(withReconnectRetry: true);
    expect(synced, isNotNull);
    expect(vm.pendingReward, isNull);
    expect(repo.pointsBalance, 65);
    // Todos los intentos usaron exactamente el mismo operationId.
    expect(repo.redeemAttempts.every((p) => p.operationId == opId), isTrue);

    // Si un nuevo pendiente recibe error de negocio P0001, se limpia sin bucle.
    repo.savedPending = const PendingReward('rew-recarga-1', 'op-p0001');
    vm.pendingReward = repo.savedPending;
    repo.businessRedeemError = const PostgrestException(
      message: 'La recompensa está agotada.',
      code: 'P0001',
    );
    final failed = await vm.syncPendingReward(withReconnectRetry: true);
    expect(failed, isNull);
    expect(vm.pendingReward, isNull);
    expect(vm.error, 'La recompensa está agotada.');
  });

  testWidgets(
    'OBS-21 (widget): recuperar Internet confirma automaticamente un canje pendiente sin pulsar Reintentar',
    (tester) async {
      final internet = StreamController<bool>.broadcast();
      addTearDown(internet.close);
      final repo = _Obs2FakeRepo(client)
        ..savedPending = const PendingReward('rew-recarga-1', 'op-auto-1');
      final account = ConnectedAccountViewModel(
        repo,
        reconnectRetryDelays: const [Duration.zero, Duration.zero],
      );
      final connection = ConnectionViewModel(
        changes: internet.stream,
        check: () async => false,
      );
      addTearDown(account.dispose);
      addTearDown(connection.dispose);
      await account.refresh();

      await tester.pumpWidget(
        await _buildConnectedRewardsHost(
          account: account,
          connection: connection,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(navTab('Premios'));
      await tester.pumpAndSettle();
      expect(find.text('Canje pendiente: Recarga S/ 1.00'), findsOneWidget);
      expect(repo.pointsBalance, 165);

      // Al recuperar Internet, ConnectedPages confirma automaticamente el canje.
      internet.add(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(account.pendingReward, isNull);
      expect(repo.pointsBalance, 65);
      expect(repo.redeemAttempts, hasLength(1));
      expect(repo.redeemAttempts.single.operationId, 'op-auto-1');
      expect(find.text('Canje confirmado: Recarga S/ 1.00'), findsOneWidget);

      await tester.pump(const Duration(seconds: 4));
    },
  );
}
