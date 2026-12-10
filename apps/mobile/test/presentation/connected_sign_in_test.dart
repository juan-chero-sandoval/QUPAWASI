import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qupa_wasi/domain/policies/institutional_account_policy.dart';
import 'package:qupa_wasi/presentation/account/connected_sign_in.dart';
import 'package:qupa_wasi/presentation/account/google_account_auth.dart';

void main() {
  test('solo admite el callback PKCE de la app y los errores OAuth', () {
    expect(
      GoogleAccountAuth.isCallback(
        Uri.parse('${GoogleAccountAuth.redirectUrl}?code=fixture'),
      ),
      isTrue,
    );
    expect(
      GoogleAccountAuth.isCallback(
        Uri.parse('${GoogleAccountAuth.redirectUrl}?error=access_denied'),
      ),
      isTrue,
    );
    for (final value in [
      'https://auth/callback?code=fixture',
      'pe.edu.unp.qupawasi://otro/callback?code=fixture',
      'pe.edu.unp.qupawasi://auth/otra?code=fixture',
      'pe.edu.unp.qupawasi://auth:123/callback?code=fixture',
      GoogleAccountAuth.redirectUrl,
      '${GoogleAccountAuth.redirectUrl}#access_token=fixture',
    ]) {
      expect(
        GoogleAccountAuth.isCallback(Uri.parse(value)),
        isFalse,
        reason: value,
      );
    }
  });

  testWidgets(
    'bienvenida verificada de la web ofrece solo Google institucional',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectedSignIn(
            googleSignIn: () async {
              attempts++;
              return true;
            },
          ),
        ),
      );
      expect(find.text('Bienvenido a Q´UPA WASI'), findsOneWidget);
      expect(find.text('Usa tu cuenta @alumnos.unp.edu.pe.'), findsOneWidget);
      expect(
        find.text(
          'Se requiere conexión a Internet para iniciar sesión. Una vez dentro, podrás registrar tus reciclajes sin conexión.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('simulad'), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Ingresar'), findsNothing);
      expect(attempts, 0);
    },
  );

  testWidgets(
    'Google evita doble envío y no afirma sesión al abrir el navegador',
    (tester) async {
      final pending = Completer<bool>();
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectedSignIn(
            googleSignIn: () {
              attempts++;
              return pending.future;
            },
          ),
        ),
      );
      await tester.ensureVisible(find.text('Continuar con Google'));
      await tester.tap(find.text('Continuar con Google'));
      await tester.pump();
      expect(attempts, 1);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(find.text('Redirigiendo…'), findsOneWidget);
      pending.complete(true);
      await tester.pumpAndSettle();
      expect(find.textContaining('Completa el acceso'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
    },
  );

  testWidgets(
    'Google fallido muestra el aviso institucional y permite reintentar',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectedSignIn(
            authError: InstitutionalAccountPolicy.signInError,
            googleSignIn: () async {
              attempts++;
              if (attempts == 1) return false;
              throw StateError('fixture interna');
            },
          ),
        ),
      );
      expect(find.text(InstitutionalAccountPolicy.signInError), findsOneWidget);
      await tester.ensureVisible(find.text('Continuar con Google'));
      await tester.tap(find.text('Continuar con Google'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo abrir Google. Reintenta.'), findsOneWidget);
      await tester.ensureVisible(find.text('Continuar con Google'));
      await tester.tap(find.text('Continuar con Google'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.textContaining('Revisa la conexión'), findsOneWidget);
      expect(find.textContaining('fixture interna'), findsNothing);
    },
  );

  testWidgets(
    'salir durante apertura de Google no actualiza una vista dispuesta',
    (tester) async {
      final pending = Completer<bool>();
      await tester.pumpWidget(
        MaterialApp(home: ConnectedSignIn(googleSignIn: () => pending.future)),
      );
      await tester.ensureVisible(find.text('Continuar con Google'));
      await tester.tap(find.text('Continuar con Google'));
      await tester.pumpWidget(const SizedBox.shrink());
      pending.complete(true);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bienvenida y acción accesibles a 320 dp con texto 2x en ambos temas',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final theme in [ThemeData.light(), ThemeData.dark()]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: ConnectedSignIn(googleSignIn: () async => true),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Continuar con Google'));
        await tester.pumpAndSettle();
        expect(find.text('Continuar con Google').hitTestable(), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
