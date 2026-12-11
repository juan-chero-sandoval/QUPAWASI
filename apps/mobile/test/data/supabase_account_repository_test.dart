import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qupa_wasi/data/remote/supabase_account_repository.dart';
import 'package:qupa_wasi/data/remote/supabase_catalog_repository.dart';
import 'package:qupa_wasi/domain/entities/remote_catalog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/test_app.dart';

const _account = '10000000-0000-4000-8000-000000000001';
const _otherAccount = '10000000-0000-4000-8000-000000000002';

String _segment(Object json) =>
    base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

Future<void> _signIn(
  SupabaseClient client,
  String account, {
  String? email = 'qa@alumnos.unp.edu.pe',
}) async {
  final expires =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  final token =
      '${_segment({'alg': 'HS256'})}.${_segment({'sub': account, 'exp': expires})}.fixture';
  await client.auth.recoverSession(
    jsonEncode({
      'access_token': token,
      'token_type': 'bearer',
      'user': {
        'id': account,
        'email': email,
        'app_metadata': {},
        'user_metadata': {},
        'created_at': '2026-01-01T00:00:00Z',
      },
    }),
  );
}

SupabaseClient _client(MockClientHandler handler) => SupabaseClient(
  'https://supabase.example.invalid',
  'sb_publishable_fixture',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
  httpClient: MockClient(handler),
);

http.Response _jsonResponse(
  http.Request request,
  int status,
  Map<String, Object?> body,
) => http.Response(
  jsonEncode(body),
  status,
  request: request,
  headers: {'content-type': 'application/json'},
);

void main() {
  setUp(resetPreferencesStore);

  test('catálogo de estudiante y admin recuperan el icono guardado', () async {
    var reads = 0;
    final client = _client((request) async {
      if (request.url.path.endsWith('/profiles')) {
        return _jsonResponse(request, 200, {'id': _account, 'role': 'admin'});
      }
      expect(
        request.url.queryParameters['select']!.split(','),
        contains('icon'),
      );
      reads++;
      return http.Response(
        jsonEncode([
          {
            'id': 'reward',
            'title': 'Premio',
            'icon': 'leaf',
            'mobile_revision': 1,
          },
        ]),
        200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.dispose);
    await _signIn(client, _account);
    expect(
      (await SupabaseAccountRepository(
        client,
        _account,
      ).rewards()).single['icon'],
      'leaf',
    );
    expect(
      (await SupabaseCatalogRepository(
        client,
        _account,
      ).list(RemoteCatalogKind.rewards)).single.values['icon'],
      'leaf',
    );
    expect(reads, 2);
  });

  test(
    'estudiante no puede escribir catálogo aunque invoque el repositorio',
    () async {
      var writes = 0;
      final client = _client((request) async {
        if (request.url.path.endsWith('/profiles')) {
          return _jsonResponse(request, 200, {
            'id': _account,
            'role': 'student',
          });
        }
        writes++;
        return _jsonResponse(request, 200, {});
      });
      addTearDown(client.dispose);
      await _signIn(client, _account);
      final repository = SupabaseCatalogRepository(client, _account);
      await expectLater(
        repository.save(
          'new',
          null,
          RemoteCatalogInput(RemoteCatalogKind.points, {
            'name': 'Tacho',
            'enabled': true,
          }),
        ),
        throwsA(isA<AccountFailure>()),
      );
      expect(writes, 0);
    },
  );

  test('administración revalida cuenta tras consultar el rol', () async {
    var writes = 0;
    late SupabaseClient client;
    client = _client((request) async {
      if (request.url.path.endsWith('/profiles')) {
        await _signIn(client, _otherAccount);
        return _jsonResponse(request, 200, {'id': _account, 'role': 'admin'});
      }
      writes++;
      return _jsonResponse(request, 200, {});
    });
    addTearDown(client.dispose);
    await _signIn(client, _account);
    await expectLater(
      SupabaseCatalogRepository(
        client,
        _account,
      ).delete(RemoteCatalogKind.points, 'existing', 1),
      throwsA(isA<AccountFailure>()),
    );
    expect(writes, 0);
  });

  test(
    'cuenta no institucional se rechaza antes de solicitar datos remotos',
    () async {
      var requests = 0;
      final client = _client((_) async {
        requests++;
        throw StateError('No debe llegar a la API');
      });
      addTearDown(client.dispose);
      for (final email in <String?>['qa@example.com', null]) {
        await _signIn(client, _account, email: email);
        final repository = SupabaseAccountRepository(client, _account);
        await expectLater(repository.profile(), throwsA(isA<AccountFailure>()));
        await expectLater(
          repository.prepareReward('premio'),
          throwsA(isA<AccountFailure>()),
        );
      }
      expect(requests, 0);
    },
  );

  test('un fallo de contrato muestra reintento sin detalles técnicos', () {
    for (final code in ['42703', 'PGRST204', 'PGRST202']) {
      expect(
        accountError(
          PostgrestException(
            message: 'column activity.capture_id does not exist',
            code: code,
          ),
        ),
        'No se pudo cargar la información. Intenta nuevamente.',
      );
    }
  });

  test('un canje cuya respuesta se pierde conserva su ID al reabrir', () async {
    final operations = <String>[];
    final client = _client((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/rest/v1/rpc/redeem_reward');
      expect(request.headers['accept'], 'application/vnd.pgrst.object+json');
      final data = jsonDecode(request.body) as Map<String, dynamic>;
      expect(data['p_reward_id'], 'premio');
      operations.add(data['p_operation_id'] as String);
      return operations.length == 1
          ? _jsonResponse(request, 502, {
              'code': '08006',
              'message': 'Fixture: respuesta no disponible',
            })
          : _jsonResponse(request, 200, {
              'id': 'fixture-redemption',
              'code': 'ECO-FIXTURE',
            });
    });
    addTearDown(client.dispose);
    await _signIn(client, _account);

    final before = SupabaseAccountRepository(client, _account);
    final pending = await before.prepareReward('premio');
    await expectLater(
      before.redeem(pending),
      throwsA(isA<PostgrestException>()),
    );

    final after = SupabaseAccountRepository(client, _account);
    final retry = await after.prepareReward('premio');
    expect(retry.operationId, pending.operationId);
    final result = await after.redeem(retry);
    expect(result['code'], 'ECO-FIXTURE');
    expect(operations, [pending.operationId, pending.operationId]);
    expect(await after.loadPending(), isNull);
  });

  test('rechazo confirmado permite iniciar otro canje', () async {
    final client = _client(
      (request) async => _jsonResponse(request, 400, {
        'code': 'P0001',
        'message': 'Saldo insuficiente.',
      }),
    );
    addTearDown(client.dispose);
    await _signIn(client, _account);
    final repository = SupabaseAccountRepository(client, _account);

    final pending = await repository.prepareReward('premio');
    await expectLater(
      repository.redeem(pending),
      throwsA(isA<PostgrestException>()),
    );
    expect(await repository.loadPending(), isNull);
  });

  test(
    'el canje pendiente y el acceso se mantienen aislados por cuenta',
    () async {
      final client = _client(
        (_) async => throw StateError('Solicitud inesperada'),
      );
      addTearDown(client.dispose);
      await _signIn(client, _account);
      final repository = SupabaseAccountRepository(client, _account);
      final pending = await repository.prepareReward('premio');

      await _signIn(client, _otherAccount);
      final otherRepository = SupabaseAccountRepository(client, _otherAccount);
      await expectLater(
        repository.redeem(pending),
        throwsA(isA<AccountFailure>()),
      );
      expect(await otherRepository.loadPending(), isNull);
    },
  );
}
