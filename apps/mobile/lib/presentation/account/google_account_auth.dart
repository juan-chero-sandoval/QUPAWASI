import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/remote/supabase_account_repository.dart';
import '../../domain/policies/institutional_account_policy.dart';

typedef NativeGoogleAccountPicker =
    Future<({String email, String idToken, String? accessToken})?> Function(
      String serverClientId,
    );

class GoogleAccountAuth {
  static const redirectUrl = 'pe.edu.unp.qupawasi://auth/callback';

  /// OAuth 2.0 Web Client ID de Google Cloud (el mismo configurado en Supabase
  /// → Authentication → Providers → Google). Cuando se provee al compilar con
  /// `--dart-define=GOOGLE_WEB_CLIENT_ID=...`, Android muestra el selector
  /// modal nativo con las cuentas Google del teléfono sin salir al navegador.
  static const configuredWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );

  static const _scopes = <String>['openid', 'email', 'profile'];
  static bool _nativeInitialized = false;
  static String? _initializedServerClientId;

  static Future<void> _ensureNativeInitialized(String serverClientId) async {
    if (_nativeInitialized && _initializedServerClientId == serverClientId) {
      return;
    }
    await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
    _nativeInitialized = true;
    _initializedServerClientId = serverClientId;
  }

  static Future<({String email, String idToken, String? accessToken})?>
  _pickNativeAccount(String serverClientId) async {
    await _ensureNativeInitialized(serverClientId);
    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      return null;
    }
    try {
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: _scopes,
      );
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AccountFailure(
          'Google no devolvió el token de identidad. Revisa la configuración de GOOGLE_WEB_CLIENT_ID.',
        );
      }
      final authz = await account.authorizationClient.authorizationForScopes(
        _scopes,
      );
      return (
        email: account.email,
        idToken: idToken,
        accessToken: authz?.accessToken,
      );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        throw const AccountFailure('Inicio de sesión cancelado.');
      }
      throw const AccountFailure(
        'No se pudo abrir el selector de cuentas Google. Revisa tu conexión e intenta de nuevo.',
      );
    }
  }

  /// Inicia sesión con Google.
  ///
  /// 1. Si existe `GOOGLE_WEB_CLIENT_ID` (o un [nativePicker] inyectado) y no se
  ///    forzó transporte navegador con [launch], abre el **modal nativo del
  ///    teléfono** con las cuentas Google disponibles e inicia sesión directo
  ///    en Supabase mediante `signInWithIdToken`, sin salir al navegador.
  /// 2. Como respaldo (o cuando falta `GOOGLE_WEB_CLIENT_ID`), usa el flujo
  ///    OAuth PKCE de Supabase.
  static Future<bool> signIn(
    GoTrueClient auth, {
    String? webClientId,
    NativeGoogleAccountPicker? nativePicker,
    http.Client? httpClient,
    Future<bool> Function(Uri)? launch,
  }) async {
    final resolvedWebClientId = (webClientId ?? configuredWebClientId).trim();
    if (launch == null &&
        (nativePicker != null || resolvedWebClientId.isNotEmpty)) {
      final picked = await (nativePicker ?? _pickNativeAccount)(
        resolvedWebClientId,
      );
      if (picked != null) {
        if (!InstitutionalAccountPolicy.allows(picked.email)) {
          await signOutNative();
          throw const AccountFailure(InstitutionalAccountPolicy.signInError);
        }
        await auth.signInWithIdToken(
          provider: OAuthProvider.google,
          idToken: picked.idToken,
          accessToken: picked.accessToken,
        );
        return true;
      }
    }

    // Respaldo OAuth PKCE: útil si no se configuró GOOGLE_WEB_CLIENT_ID o la
    // plataforma no soporta el selector nativo.
    final response = await auth.getOAuthSignInUrl(
      provider: OAuthProvider.google,
      redirectTo: redirectUrl,
      scopes: 'openid email profile',
      queryParams: const {
        'prompt': 'select_account',
        'hd': InstitutionalAccountPolicy.domain,
      },
    );
    final client = httpClient ?? http.Client();
    try {
      return await openProvider(
        Uri.parse(response.url),
        client: client,
        launch:
            launch ??
            (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
      );
    } finally {
      if (httpClient == null) client.close();
    }
  }

  static Future<void> signOutNative() async {
    if (!_nativeInitialized) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // No bloquear el cierre de sesión local si Play Services no responde.
    }
  }

  static Future<bool> openProvider(
    Uri authorize, {
    required http.Client client,
    required Future<bool> Function(Uri) launch,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final request = http.Request('GET', authorize)..followRedirects = false;
    final response = await client.send(request).timeout(timeout);
    await response.stream.drain<void>().timeout(timeout);
    final target = Uri.tryParse(response.headers['location'] ?? '');
    if (response.statusCode != 302 ||
        target == null ||
        target.scheme != 'https' ||
        target.host != 'accounts.google.com' ||
        target.userInfo.isNotEmpty ||
        target.port != 443 ||
        target.queryParameters['state']?.isNotEmpty != true) {
      throw const AccountFailure(
        'Google no está disponible. Revisa la configuración de acceso e intenta de nuevo.',
      );
    }
    // Do not log this URL: its state belongs to this one login attempt.
    return launch(target);
  }

  static bool isCallback(Uri uri) =>
      uri.scheme == 'pe.edu.unp.qupawasi' &&
      uri.host == 'auth' &&
      uri.path == '/callback' &&
      uri.userInfo.isEmpty &&
      !uri.hasPort &&
      (uri.queryParameters.containsKey('code') ||
          uri.queryParameters.containsKey('error') ||
          uri.queryParameters.containsKey('error_description'));
}
