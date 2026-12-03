import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qupa_wasi/app/app_startup.dart';

void main() {
  testWidgets(
    'fallo de apertura muestra reintento y recupera sin borrar datos',
    (tester) async {
      var attempts = 0;
      final retry = Completer<Widget>();
      await tester.pumpWidget(
        AppStartup(
          load: () async {
            attempts++;
            if (attempts == 1) {
              throw StateError('fixture: no se pudo abrir SQLite');
            }
            return retry.future;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Tus datos no se han borrado'),
        findsOneWidget,
      );
      expect(find.textContaining('fixture:'), findsNothing);
      await tester.tap(find.text('Reintentar'));
      await tester.pump();
      expect(find.text('Reintentar'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      retry.complete(
        const MaterialApp(home: Scaffold(body: Text('Historial conservado'))),
      );
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('Historial conservado'), findsOneWidget);
    },
  );

  testWidgets('mientras abre no repite la inicialización al redibujar', (
    tester,
  ) async {
    var attempts = 0;
    final ready = Completer<Widget>();
    Future<Widget> load() {
      attempts++;
      return ready.future;
    }

    await tester.pumpWidget(AppStartup(load: load));
    await tester.pumpWidget(AppStartup(load: load));
    expect(attempts, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    ready.complete(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
