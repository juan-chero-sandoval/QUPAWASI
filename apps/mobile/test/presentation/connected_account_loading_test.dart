import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:qupa_wasi/data/remote/supabase_account_repository.dart';
import 'package:qupa_wasi/presentation/account/connected_account_view_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/test_app.dart';

class _Repository extends SupabaseAccountRepository {
  _Repository(SupabaseClient client) : super(client, 'fixture');
  bool failHistory = true;
  Completer<List<AccountRow>>? slowHistory;
  @override
  Future<AccountRow> profile() async => {
    'id': 'fixture',
    'points': 50,
    'lifetime_points': 80,
  };
  @override
  Future<List<AccountRow>> activityPage(int offset) async {
    if (slowHistory case final pending?) return pending.future;
    if (failHistory) {
      throw const PostgrestException(
        message: 'private SQL detail',
        code: '42703',
      );
    }
    return [
      {'id': 'receipt'},
    ];
  }

  @override
  Future<List<AccountRow>> rewards() async => [
    {'id': 'reward'},
  ];
  @override
  Future<List<AccountRow>> redemptionsPage(int offset) async => [];
  @override
  Future<List<AccountRow>> points() async => [
    {'id': 'point'},
  ];
  @override
  Future<PendingReward?> loadPending() async => null;
}

void main() {
  setUp(resetPreferencesStore);
  late SupabaseClient client;
  setUp(
    () => client = SupabaseClient(
      'https://fixture.invalid',
      'sb_publishable_fixture',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    ),
  );
  tearDown(() => client.dispose());
  test(
    'fallar historial conserva saldo, mapa y catálogo y permite reintentar',
    () async {
      final repo = _Repository(client);
      final vm = ConnectedAccountViewModel(repo);
      addTearDown(vm.dispose);
      await vm.refresh();
      expect(vm.profile?['points'], 50);
      expect(vm.points.single['id'], 'point');
      expect(vm.rewards.single['id'], 'reward');
      expect(vm.errorForTab(0), contains('Intenta nuevamente'));
      expect(vm.errorForTab(2), isNull);
      expect(vm.errorForTab(3), isNull);
      expect(vm.errorForTab(4), isNull);
      expect(vm.loading, isFalse);
      repo.failHistory = false;
      await vm.refresh();
      expect(vm.sectionErrors, isEmpty);
      expect(vm.activity.single['id'], 'receipt');
    },
  );
  test('publica el saldo sin esperar al historial lento', () async {
    final repo = _Repository(client)
      ..slowHistory = Completer<List<AccountRow>>();
    final vm = ConnectedAccountViewModel(repo);
    addTearDown(vm.dispose);
    final loading = vm.refresh();
    await Future<void>.delayed(Duration.zero);
    expect(vm.profile?['points'], 50);
    expect(vm.loading, isTrue);
    repo.slowHistory!.complete([]);
    await loading;
    expect(vm.loading, isFalse);
  });
  test('una respuesta tardía no actualiza una cuenta ya dispuesta', () async {
    final repo = _Repository(client)
      ..slowHistory = Completer<List<AccountRow>>();
    final vm = ConnectedAccountViewModel(repo);
    final loading = vm.refresh();
    await Future<void>.delayed(Duration.zero);
    vm.dispose();
    repo.slowHistory!.complete([
      {'id': 'late'},
    ]);
    await loading;
    expect(vm.activity, isEmpty);
  });
}
