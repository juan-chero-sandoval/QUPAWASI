import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:qupa_wasi/data/remote/supabase_account_repository.dart';
import 'package:qupa_wasi/domain/policies/institutional_account_policy.dart';
import 'package:qupa_wasi/presentation/account/google_account_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final source = Uri.parse('https://project.supabase.co/auth/v1/authorize');
  test(
    'abre solo el destino Google obtenido del servidor sin seguir saltos',
    () async {
      Uri? opened;
      final client = MockClient((request) async {
        expect(request.followRedirects, isFalse);
        expect(request.headers['authorization'], isNull);
        return http.Response(
          '',
          302,
          headers: {
            'location':
                'https://accounts.google.com/o/oauth2/v2/auth?state=fixture',
          },
        );
      });
      addTearDown(client.close);
      expect(
        await GoogleAccountAuth.openProvider(
          source,
          client: client,
          launch: (uri) async {
            opened = uri;
            return true;
          },
        ),
        isTrue,
      );
      expect(opened?.host, 'accounts.google.com');
    },
  );

  test(
    'rechaza errores, fallback y destinos ajenos antes de abrir navegador',
    () async {
      for (final target in [
        null,
        'http://accounts.google.com/?state=x',
        'https://accounts.google.com.evil.invalid/?state=x',
        'https://accounts.google.com@evil.invalid/?state=x',
        'https://accounts.google.com:444/?state=x',
        'https://accounts.google.com/',
        'http://localhost:3000',
      ]) {
        final client = MockClient(
          (_) async => http.Response(
            '',
            target == null ? 500 : 302,
            headers: {'location': ?target},
          ),
        );
        var launched = false;
        await expectLater(
          GoogleAccountAuth.openProvider(
            source,
            client: client,
            launch: (_) async {
              launched = true;
              return true;
            },
          ),
          throwsA(isA<AccountFailure>()),
        );
        expect(launched, isFalse);
        client.close();
      }
    },
  );

  test(
    'un servidor que no responde termina sin abrir una pestaña vacía',
    () async {
      final client = MockClient((_) => Completer<http.Response>().future);
      addTearDown(client.close);
      await expectLater(
        GoogleAccountAuth.openProvider(
          source,
          client: client,
          timeout: const Duration(milliseconds: 10),
          launch: (_) async => fail('No debe abrir'),
        ),
        throwsA(isA<TimeoutException>()),
      );
    },
  );

  test('selector nativo rechaza cuentas fuera de alumnos.unp.edu.pe sin salir al navegador', () async {
    final supabase = SupabaseClient(
      'https://fixture.invalid',
      'sb_publishable_fixture',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(supabase.dispose);
    await expectLater(
      GoogleAccountAuth.signIn(
        supabase.auth,
        webClientId: 'fixture-web-client-id.apps.googleusercontent.com',
        nativePicker: (_) async => (
          email: 'personal@gmail.com',
          idToken: 'fake-id-token',
          accessToken: null,
        ),
      ),
      throwsA(
        isA<AccountFailure>().having(
          (e) => e.message,
          'message',
          InstitutionalAccountPolicy.signInError,
        ),
      ),
    );
  });
}
