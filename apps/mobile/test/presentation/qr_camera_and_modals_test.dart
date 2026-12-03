import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qupa_wasi/core/theme/app_theme.dart';
import 'package:qupa_wasi/core/widgets/app_modal_sheet.dart';
import 'package:qupa_wasi/presentation/recycling/qr_camera_view.dart';

void main() {
  testWidgets(
    'QrCameraView estilo Yape renderiza visor, linterna y devuelve el QR',
    (tester) async {
      String? scanned;
      Rect? capturedWindow;
      void Function(String)? emitCode;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    scanned = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder: (_) => QrCameraView(
                          simulated: false,
                          scannerBuilder: (context, scanWindow, onDetected) {
                            capturedWindow = scanWindow;
                            emitCode = onDetected;
                            return const ColoredBox(color: Colors.black);
                          },
                        ),
                      ),
                    );
                  },
                  child: const Text('Abrir escáner'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir escáner'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Escanear QR'), findsOneWidget);
      expect(find.text('Centra el QR del tacho'), findsOneWidget);
      expect(find.text('Linterna'), findsOneWidget);
      expect(find.text('Reintentar cámara'), findsOneWidget);
      expect(capturedWindow, isNotNull);
      expect(capturedWindow!.width, greaterThanOrEqualTo(180));

      await tester.tap(find.text('Linterna'));
      await tester.pump();
      expect(find.text('Linterna activa'), findsOneWidget);

      emitCode!('{"depositId":"demo-yape-style"}');
      await tester.pumpAndSettle();
      expect(scanned, '{"depositId":"demo-yape-style"}');
    },
  );

  testWidgets(
    'QrCameraView respeta movimiento reducido y 320 dp con texto 2x sin overflow',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: QrCameraView(
            simulated: false,
            scannerBuilder: (context, scanWindow, onDetected) =>
                const ColoredBox(color: Colors.black),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Escanear QR'), findsOneWidget);
      expect(find.byTooltip('Volver'), findsOneWidget);
    },
  );

  testWidgets('AppModalSheet muestra título, contenido, cierre y pie fijo', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showAppModalSheet<String>(
                    context: context,
                    builder: (sheetContext) => AppModalSheet(
                      title: 'Formulario modal',
                      subtitle: 'Completa los datos',
                      icon: Icons.edit_outlined,
                      footer: FilledButton(
                        onPressed: () => Navigator.pop(sheetContext, 'ok'),
                        child: const Text('Confirmar'),
                      ),
                      child: const TextField(
                        decoration: InputDecoration(labelText: 'Campo'),
                      ),
                    ),
                  );
                },
                child: const Text('Abrir modal'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Abrir modal'));
    await tester.pumpAndSettle();
    expect(find.text('Formulario modal'), findsOneWidget);
    expect(find.text('Completa los datos'), findsOneWidget);
    expect(find.byTooltip('Cerrar'), findsOneWidget);

    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(result, 'ok');
  });
}
