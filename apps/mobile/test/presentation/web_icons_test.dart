import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:qupa_wasi/core/widgets/web_icon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'todos los SVG usados por controles y la marca se pueden compilar',
    () async {
      for (final name in WebIcon.assets.values.toSet()) {
        final bytes = await SvgAssetLoader('assets/icons/web/$name.svg')
            .loadBytes(null);
        expect(bytes.lengthInBytes, greaterThan(0), reason: name);
      }
      final brand = await const SvgAssetLoader('assets/branding/web-icon.svg')
          .loadBytes(null);
      expect(brand.lengthInBytes, greaterThan(0));
    },
  );
  testWidgets('iconos web heredan tamaño y contraste del control', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: IconTheme(
          data: IconThemeData(color: Colors.green, size: 32),
          child: WebIcon(Icons.home_outlined),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(svg.width, 32);
    expect(svg.height, 32);
    expect(
      svg.colorFilter,
      const ColorFilter.mode(Colors.green, BlendMode.srcIn),
    );
    expect(tester.takeException(), isNull);
  });
}
