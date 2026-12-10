import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qupa_wasi/domain/policies/institutional_account_policy.dart';
import 'package:qupa_wasi/presentation/account/institutional_account_gate.dart';

void main() {
  test(
    'dominio institucional exacto y rechazo de correo ausente o engañoso',
    () {
      expect(
        InstitutionalAccountPolicy.allows(' qa@ALUMNOS.UNP.EDU.PE '),
        isTrue,
      );
      for (final value in <String?>[
        null,
        '',
        '@alumnos.unp.edu.pe',
        'qa@example.com',
        'qa@alumnos.unp.edu.pe.example.com',
        'qa@unp.edu.pe',
        'qa@@alumnos.unp.edu.pe',
      ]) {
        expect(
          InstitutionalAccountPolicy.allows(value),
          isFalse,
          reason: value,
        );
      }
    },
  );

  testWidgets(
    'cuenta externa no construye servicios de datos y permite cambiar cuenta',
    (tester) async {
      var loads = 0;
      var signOuts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: InstitutionalAccountGate(
            email: 'qa@example.com',
            onSignOut: () async {
              signOuts++;
            },
            builder: (_) {
              loads++;
              return const Text('Datos protegidos');
            },
          ),
        ),
      );
      expect(find.text('Cuenta no institucional'), findsOneWidget);
      expect(
        find.textContaining(
          'La cuenta qa@example.com no es institucional. Cambia a tu correo @alumnos.unp.edu.pe.',
        ),
        findsOneWidget,
      );
      expect(loads, 0);
      expect(find.text('Datos protegidos'), findsNothing);
      await tester.tap(find.text('Cerrar sesión y usar otra cuenta'));
      await tester.pumpAndSettle();
      expect(signOuts, 1);
    },
  );

  testWidgets('cuenta sin correo se bloquea antes de las lecturas', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: InstitutionalAccountGate(
          email: null,
          onSignOut: () async {},
          builder: (_) => throw StateError('No debe construir'),
        ),
      ),
    );
    expect(find.text('Cuenta no institucional'), findsOneWidget);
  });

  testWidgets('al cambiar a dominio externo se desmonta la vista protegida', (
    tester,
  ) async {
    final email = ValueNotifier<String?>('qa@alumnos.unp.edu.pe');
    addTearDown(email.dispose);
    var loads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<String?>(
          valueListenable: email,
          builder: (_, value, _) => InstitutionalAccountGate(
            email: value,
            onSignOut: () async {},
            builder: (_) {
              loads++;
              return const Text('Datos protegidos');
            },
          ),
        ),
      ),
    );
    expect(find.text('Datos protegidos'), findsOneWidget);
    email.value = 'qa@example.com';
    await tester.pumpAndSettle();
    expect(find.text('Datos protegidos'), findsNothing);
    expect(find.text('Cuenta no institucional'), findsOneWidget);
    expect(loads, 1);
  });

  testWidgets('error de cierre mantiene el bloqueo y permite reintentar', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: InstitutionalAccountGate(
          email: 'qa@example.com',
          onSignOut: () async {
            attempts++;
            if (attempts == 1) throw StateError('fixture');
          },
          builder: (_) => throw StateError('No debe construir'),
        ),
      ),
    );
    await tester.tap(find.text('Cerrar sesión y usar otra cuenta'));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo cerrar la sesión. Reintenta.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cerrar sesión y usar otra cuenta'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
  });
}
