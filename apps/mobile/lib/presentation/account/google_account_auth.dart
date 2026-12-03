import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/remote/supabase_account_repository.dart';

class GoogleAccountAuth {
  static const redirectUrl = 'pe.edu.unp.qupawasi://auth/callback';

  static Future<bool> signIn(
    GoTrueClient auth, {
    http.Client? httpClient,
    Future<bool> Function(Uri)? launch,
  }) async {
    // The SDK creates and persists the PKCE verifier. Resolve the first hop in
    // the app so network/provider failures are visible instead of a blank tab.
    final response = await auth.getOAuthSignInUrl(
      provider: OAuthProvider.google,
      redirectTo: redirectUrl,
      scopes: 'openid email profile',
      queryParams: const {
        'prompt': 'select_account',
        'hd': 'alumnos.unp.edu.pe',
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
