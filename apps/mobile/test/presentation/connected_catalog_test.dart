import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qupa_wasi/domain/entities/remote_catalog.dart';
import 'package:qupa_wasi/presentation/account/connected_catalog_view.dart';
import 'package:qupa_wasi/presentation/account/connected_catalog_view_model.dart';

class _Catalog implements RemoteCatalogRepository {
  final rows = <String, RemoteCatalogItem>{};
  final savedIds = <String>[];
  bool failWrite = false;
  bool used = false;
  @override
  Future<Map<String, String>> categories() async => {'category': 'Categoría'};
  @override
  Future<RemoteCatalogItem?> get(RemoteCatalogKind kind, String id) async =>
      rows[id];
  @override
  Future<List<RemoteCatalogItem>> list(RemoteCatalogKind kind) async =>
      rows.values.toList();
  @override
  Future<void> save(String id, int? revision, RemoteCatalogInput input) async {
    savedIds.add(id);
    if (failWrite) throw TimeoutException('fixture');
    rows[id] = RemoteCatalogItem(id, (revision ?? 0) + 1, input.values);
  }

  @override
  Future<bool> delete(RemoteCatalogKind kind, String id, int revision) async {
    if (used) {
      rows[id] = RemoteCatalogItem(id, revision + 1, {
        ...rows[id]!.values,
        'enabled': false,
      });
    } else {
      rows.remove(id);
    }
    return used;
  }
}

RemoteCatalogInput _point({String name = 'Tacho'}) =>
    RemoteCatalogInput(RemoteCatalogKind.points, {
      'name': name,
      'enabled': true,
      'lat': null,
      'lng': null,
      'note': '',
      'hours': '',
    });

void main() {
  testWidgets('editar icono guarda la elección y conserva los demás datos', (
    tester,
  ) async {
    final repo = _Catalog();
    repo.rows['icon-reward'] = const RemoteCatalogItem('icon-reward', 2, {
      'title': 'Premio',
      'enabled': true,
      'cost': 25,
      'stock': 3,
      'icon': 'leaf',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectedCatalogForm(
          repository: repo,
          kind: RemoteCatalogKind.rewards,
          id: 'icon-reward',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ecología'));
    await tester.tap(find.text('Ecología'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Libros').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.rows['icon-reward']!.values['icon'], 'book');
    expect(repo.rows['icon-reward']!.values['cost'], 25);
    expect(repo.rows['icon-reward']!.values['stock'], 3);
  });

  test(
    'rechaza coordenadas parciales, infinitas y stock o costo inválidos',
    () {
      for (final values in [
        {'name': 'Tacho', 'enabled': true, 'lat': 1, 'lng': null},
        {'name': 'Tacho', 'enabled': true, 'lat': double.nan, 'lng': 0},
        {'name': 'Tacho', 'enabled': true, 'lat': 0, 'lng': 181},
      ]) {
        expect(
          () => RemoteCatalogInput(RemoteCatalogKind.points, values),
          throwsFormatException,
        );
      }
      for (final values in [
        {'title': 'Premio', 'enabled': true, 'cost': 0},
        {'title': 'Premio', 'enabled': true, 'cost': 1, 'stock': -1},
        {'title': 'Premio', 'enabled': true, 'cost': 1.2},
      ]) {
        expect(
          () => RemoteCatalogInput(RemoteCatalogKind.rewards, values),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'reintento de alta conserva ID y formulario después de perder respuesta',
    () async {
      final repo = _Catalog()..failWrite = true;
      final vm = ConnectedCatalogViewModel(repo, RemoteCatalogKind.points);
      addTearDown(vm.dispose);
      await vm.load();
      expect(await vm.save(_point()), isFalse);
      expect(vm.error, contains('Reintenta'));
      repo.failWrite = false;
      expect(await vm.save(_point()), isTrue);
      expect(repo.savedIds.toSet(), hasLength(1));
      expect(repo.rows, hasLength(1));
    },
  );
  test('ID inexistente bloquea guardado y eliminación', () async {
    final repo = _Catalog();
    final vm = ConnectedCatalogViewModel(
      repo,
      RemoteCatalogKind.points,
      id: 'missing',
    );
    addTearDown(vm.dispose);
    await vm.load();
    expect(vm.missing, isTrue);
    expect(await vm.save(_point()), isFalse);
    expect(await vm.delete(), isFalse);
    expect(repo.savedIds, isEmpty);
  });
  test(
    'eliminar un elemento usado conserva historial desactivándolo',
    () async {
      final repo = _Catalog()..used = true;
      repo.rows['used'] = RemoteCatalogItem('used', 7, _point().values);
      final vm = ConnectedCatalogViewModel(
        repo,
        RemoteCatalogKind.points,
        id: 'used',
      );
      addTearDown(vm.dispose);
      await vm.load();
      expect(await vm.delete(), isTrue);
      expect(vm.deactivated, isTrue);
      expect(repo.rows['used']!.enabled, isFalse);
    },
  );
  testWidgets('crear tacho actualiza catálogo y edición recupera el ID', (
    tester,
  ) async {
    final repo = _Catalog();
    await tester.pumpWidget(
      MaterialApp(home: ConnectedCatalogView(repository: repo)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuevo tacho'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Completa este campo.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Tacho de prueba');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Tacho de prueba'), findsOneWidget);
    expect(repo.rows, hasLength(1));
    await tester.tap(find.text('Tacho de prueba'));
    await tester.pumpAndSettle();
    expect(find.text('Editar tacho'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ConnectedCatalogForm),
        matching: find.text('Tacho de prueba'),
      ),
      findsOneWidget,
    );
  });
  testWidgets('formulario sin ID válido muestra estado inexistente', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ConnectedCatalogForm(
          repository: _Catalog(),
          kind: RemoteCatalogKind.points,
          id: 'missing',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Este elemento ya no existe.'), findsOneWidget);
    expect(find.text('Guardar'), findsNothing);
  });
  testWidgets('formulario remoto accesible a 320dp y texto 2x en ambos temas', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: ConnectedCatalogForm(
            repository: _Catalog(),
            kind: RemoteCatalogKind.rewards,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Guardar').hitTestable(), findsOneWidget);
      await tester.ensureVisible(find.text('Activo'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
