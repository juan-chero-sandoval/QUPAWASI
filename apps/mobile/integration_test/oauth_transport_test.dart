import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:qupa_wasi/presentation/account/google_account_auth.dart';

/// No account is signed in: this tests only the real public authorize/PKCE
/// transport, without opening a provider dialog or reading persisted sessions.
class _MemoryPkce extends GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    values.remove(key);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Android recibe el destino Google con PKCE sin abrir credenciales',
    (tester) async {
      const url = String.fromEnvironment('SUPABASE_URL');
      const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
      expect(url.startsWith('https://'), isTrue);
      expect(key.startsWith('sb_publishable_'), isTrue);
      final pkce = _MemoryPkce();
      final client = SupabaseClient(
        url,
        key,
        authOptions: AuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          pkceAsyncStorage: pkce,
          autoRefreshToken: false,
        ),
      );
      addTearDown(client.dispose);
      var launched = false;
      final opened = await GoogleAccountAuth.signIn(
        client.auth,
        launch: (uri) async {
          expect(uri.host, 'accounts.google.com');
          expect(uri.queryParameters['redirect_uri'], '$url/auth/v1/callback');
          expect(uri.queryParameters['response_type'], 'code');
          launched = true;
          return true;
        },
      );
      expect(opened, isTrue);
      expect(launched, isTrue);
      expect(pkce.values.isNotEmpty, isTrue);
      expect(client.auth.currentSession, isNull);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Text('Transporte Google verificado')),
        ),
      );
      await tester.pumpAndSettle();
    },
  );
}
