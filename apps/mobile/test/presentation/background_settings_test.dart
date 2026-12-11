import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:qupa_wasi/core/theme/app_theme.dart';
import 'package:qupa_wasi/data/local/connected_offline_store.dart';
import 'package:qupa_wasi/data/notifications/local_notifications_service.dart';
import 'package:qupa_wasi/data/preferences/background_preferences_store.dart';
import 'package:qupa_wasi/data/preferences/shared_preferences_repository.dart';
import 'package:qupa_wasi/data/remote/supabase_account_repository.dart';
import 'package:qupa_wasi/domain/entities/background_sync_status.dart';
import 'package:qupa_wasi/domain/services/background_work_scheduler.dart';
import 'package:qupa_wasi/presentation/account/background_sync_view_model.dart';
import 'package:qupa_wasi/presentation/account/connected_account_view_model.dart';
import 'package:qupa_wasi/presentation/account/connected_pages.dart';
import 'package:qupa_wasi/presentation/account/widgets/background_settings_card.dart';
import 'package:qupa_wasi/presentation/common/connection_view_model.dart';
import 'package:qupa_wasi/presentation/settings/app_settings_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/test_app.dart';

class _SpyScheduler extends BackgroundWorkScheduler {
  int periodicCatalogCalls = 0;
  int cancelCatalogCalls = 0;
  int outboxCalls = 0;
  int streakCalls = 0;
  int cancelStreakCalls = 0;
  int maintenanceCalls = 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> scheduleOutboxSync() async => outboxCalls++;

  @override
  Future<void> scheduleExpeditedSync() async {}

  @override
  Future<void> schedulePeriodicCatalogRefresh({
    Duration frequency = const Duration(hours: 12),
  }) async => periodicCatalogCalls++;

  @override
  Future<void> cancelPeriodicCatalogRefresh() async => cancelCatalogCalls++;

  @override
  Future<void> scheduleDailyStreakReminder() async => streakCalls++;

  @override
  Future<void> cancelStreakReminder() async => cancelStreakCalls++;

  @override
  Future<void> scheduleWeeklyMaintenance() async => maintenanceCalls++;

  @override
  Future<void> cancelAll() async {}
}

class _StubNotificationSink extends LocalNotificationSink {
  bool grantPermission = true;
  int permissionRequests = 0;

  @override
  Future<void> initialize({void Function(int targetTab)? onSelectTab}) async {}

  @override
  Future<int?> initialTargetTab() async => null;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return grantPermission;
  }

  @override
  Future<void> showSyncSuccess({
    required int syncedCount,
    String? confirmedRewardTitle,
  }) async {}

  @override
  Future<void> showSyncReviewNeeded({required int failedCount}) async {}

  @override
  Future<void> showStreakReminder({
    required String title,
    required String body,
  }) async {}

  @override
  Future<void> cancelAll() async {}
}

class _MemoryStore implements ConnectedSyncStore {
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
  Future<List<OutboxItem>> listOutbox(String userId) async => const [];

  @override
  Future<OutboxItem> enqueue(OutboxItem item) async => item;

  @override
  Future<void> markFailed(String id, String errorMessage) async {}

  @override
  Future<void> markPending(String id) async {}

  @override
  Future<void> remove(String id) async {}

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

class _MinimalRepo extends SupabaseAccountRepository {
  _MinimalRepo(SupabaseClient client) : super(client, 'user-ui');

  @override
  Future<AccountRow> profile() async => {
    'id': 'user-ui',
    'full_name': 'Estudiante UNP',
    'points': 100,
    'lifetime_points': 150,
    'streak_days': 2,
  };

  @override
  Future<List<AccountRow>> activityPage(int offset) async => const [];

  @override
  Future<List<AccountRow>> rewards() async => const [];

  @override
  Future<List<AccountRow>> redemptionsPage(int offset) async => const [];

  @override
  Future<List<AccountRow>> points() async => const [];

  @override
  Future<PendingReward?> loadPending() async => null;
}

void main() {
  test(
    'horario persiste al reabrir y reprograma sin duplicar avisos',
    () async {
      resetPreferencesStore();
      final scheduler = _SpyScheduler();
      final vm = BackgroundSyncViewModel(
        preferencesStore: BackgroundPreferencesStore(),
        scheduler: scheduler,
        notifications: _StubNotificationSink(),
      );
      addTearDown(vm.dispose);
      await vm.load();
      await vm.setStreakReminderEnabled(true);
      final before = scheduler.streakCalls;
      await vm.setStreakWindow(9, 11);
      final reopened = await BackgroundPreferencesStore().loadPreferences();
      expect(reopened.streakStartHour, 9);
      expect(reopened.streakEndHour, 11);
      expect(scheduler.streakCalls, before + 1);
      expect(scheduler.cancelStreakCalls, greaterThan(0));
      await vm.setStreakWindow(22, 23);
      expect(vm.preferences.streakStartHour, 9);
      expect(
        (await BackgroundPreferencesStore().loadPreferences()).streakStartHour,
        9,
      );
    },
  );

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

  test('LocalNotificationSink.parseTargetTab valida payloads JSON', () {
    expect(LocalNotificationSink.parseTargetTab('{"targetTab":1}'), 1);
    expect(LocalNotificationSink.parseTargetTab('{"targetTab":3}'), 3);
    expect(LocalNotificationSink.parseTargetTab('{"targetTab":9}'), isNull);
    expect(LocalNotificationSink.parseTargetTab('{"targetTab":-1}'), isNull);
    expect(LocalNotificationSink.parseTargetTab('invalido'), isNull);
    expect(LocalNotificationSink.parseTargetTab(null), isNull);
  });

  test('BackgroundSyncViewModel reconcilia horarios y respeta denegación de permiso', () async {
    final prefs = BackgroundPreferencesStore(SharedPreferencesAsync());
    final scheduler = _SpyScheduler();
    final notifications = _StubNotificationSink();

    final vm = BackgroundSyncViewModel(
      preferencesStore: prefs,
      scheduler: scheduler,
      notifications: notifications,
    );
    addTearDown(vm.dispose);

    await vm.load();
    expect(vm.preferences.bgSyncEnabled, isTrue);
    expect(vm.preferences.syncNotificationsEnabled, isFalse);
    expect(vm.preferences.streakReminderEnabled, isFalse);
    expect(scheduler.maintenanceCalls, 1);
    expect(scheduler.periodicCatalogCalls, 1);
    expect(scheduler.cancelStreakCalls, 1);

    // Desactivar sync en segundo plano cancela refresco periódico
    await vm.setBgSyncEnabled(false);
    expect(vm.preferences.bgSyncEnabled, isFalse);
    expect(scheduler.cancelCatalogCalls, 1);

    // Activar recordatorio de racha con permiso denegado -> queda en false y avisa
    notifications.grantPermission = false;
    await vm.setStreakReminderEnabled(true);
    expect(vm.preferences.streakReminderEnabled, isFalse);
    expect(vm.notice, contains('permiso'));
    expect(scheduler.streakCalls, 0);

    // Activar con permiso concedido -> queda en true y programa tarea
    notifications.grantPermission = true;
    await vm.setStreakReminderEnabled(true);
    expect(vm.preferences.streakReminderEnabled, isTrue);
    expect(vm.notice, isNull);
    expect(scheduler.streakCalls, 1);

    // Permiso denegado en avisos de sync -> mantiene sync activa en silencio
    notifications.grantPermission = false;
    await vm.setSyncNotificationsEnabled(true);
    expect(vm.preferences.syncNotificationsEnabled, isFalse);
    expect(vm.notice, contains('silencio'));
  });

  testWidgets(
    'Perfil muestra controles de segundo plano, alerta de reauth y deep link cambia de pestaña',
    (tester) async {
      final shared = SharedPreferencesAsync();
      final bgPrefs = BackgroundPreferencesStore(shared);
      await bgPrefs.recordRun(
        runAtUtc: DateTime.utc(2026, 12, 10, 18, 30),
        outcome: BackgroundRunOutcome.reauthRequired,
        syncedCount: 0,
        needsReauth: true,
      );

      final settings = AppSettingsViewModel(
        SharedPreferencesRepository(shared),
      );
      await settings.load();

      final scheduler = _SpyScheduler();
      final notifications = _StubNotificationSink();
      final bgVm = BackgroundSyncViewModel(
        preferencesStore: bgPrefs,
        scheduler: scheduler,
        notifications: notifications,
      );
      await bgVm.load();

      final accountVm = ConnectedAccountViewModel(
        _MinimalRepo(client),
        offlineStore: _MemoryStore(),
        scheduler: scheduler,
      );
      await accountVm.refresh();

      final connectionVm = ConnectionViewModel(
        changes: const Stream<bool>.empty(),
        check: () async => true,
      );
      final tabController = StreamController<int>.broadcast();

      addTearDown(bgVm.dispose);
      addTearDown(accountVm.dispose);
      addTearDown(connectionVm.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MultiProvider(
            providers: [
              ChangeNotifierProvider<ConnectionViewModel>.value(
                value: connectionVm,
              ),
              ChangeNotifierProvider<ConnectedAccountViewModel>.value(
                value: accountVm,
              ),
              ChangeNotifierProvider<BackgroundSyncViewModel>.value(
                value: bgVm,
              ),
            ],
            child: ConnectedPages(
              settings: settings,
              onSignOut: () async {},
              initialTab: 3, // Deep link directo a Premios (`RF-BG-11`)
              tabRequests: tabController.stream,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Arranca en pestaña Premios por initialTab
      expect(find.text('Tu saldo'), findsOneWidget);

      // Deep link en vivo a Perfil (tab 4)
      tabController.add(4);
      await tester.pumpAndSettle();
      expect(find.byType(BackgroundSettingsCard), findsOneWidget);
      expect(find.text('Notificaciones y segundo plano'), findsOneWidget);
      expect(find.textContaining('Sesión por renovar'), findsOneWidget);
      expect(
        find.textContaining('Tu sesión en segundo plano venció'),
        findsOneWidget,
      );

      // Deep link en vivo a Reciclar (tab 1)
      tabController.add(1);
      await tester.pumpAndSettle();
      expect(find.text('Escanear QR del tacho'), findsAtLeastNWidgets(1));

      await tester.pumpWidget(const SizedBox.shrink());
      await tabController.close();
    },
  );
}
