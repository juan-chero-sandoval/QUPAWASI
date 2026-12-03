import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../data/remote/supabase_account_repository.dart';
import '../../domain/entities/remote_catalog.dart';

class ConnectedCatalogListViewModel extends ChangeNotifier {
  ConnectedCatalogListViewModel(this.repository);
  final RemoteCatalogRepository repository;
  RemoteCatalogKind kind = RemoteCatalogKind.points;
  List<RemoteCatalogItem> items = [];
  bool loading = false;
  bool _disposed = false;
  String? error;
  Future<void> load([RemoteCatalogKind? selected]) async {
    if (loading || _disposed) return;
    kind = selected ?? kind;
    items = [];
    error = null;
    loading = true;
    notifyListeners();
    try {
      items = await repository.list(kind);
    } catch (failure) {
      error = accountError(failure);
    } finally {
      loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class ConnectedCatalogViewModel extends ChangeNotifier {
  ConnectedCatalogViewModel(this.repository, this.kind, {String? id})
    : id = id ?? const Uuid().v4(),
      creating = id == null;
  final RemoteCatalogRepository repository;
  final RemoteCatalogKind kind;
  final String id;
  bool creating;
  bool loading = false;
  bool working = false;
  bool missing = false;
  bool _disposed = false;
  RemoteCatalogItem? item;
  Map<String, String> categories = {};
  String? error;

  Future<void> load() async {
    if (loading || working || _disposed) return;
    loading = true;
    error = null;
    _notify();
    try {
      categories = kind == RemoteCatalogKind.rewards
          ? await repository.categories()
          : {};
      item = creating ? null : await repository.get(kind, id);
      missing = !creating && item == null;
    } catch (failure) {
      error = accountError(failure);
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<bool> save(RemoteCatalogInput input) => _write(() async {
    if (input.kind != kind) {
      throw const AccountFailure('Formulario incompatible.');
    }
    await repository.save(id, creating ? null : item!.revision, input);
  });

  bool deactivated = false;
  Future<bool> delete() => _write(() async {
    deactivated = await repository.delete(kind, id, item!.revision);
  });

  Future<bool> _write(Future<void> Function() action) async {
    if (working ||
        loading ||
        missing ||
        _disposed ||
        (!creating && item == null)) {
      return false;
    }
    working = true;
    error = null;
    _notify();
    try {
      await action();
      return true;
    } catch (failure) {
      error = accountError(failure);
      return false;
    } finally {
      working = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
