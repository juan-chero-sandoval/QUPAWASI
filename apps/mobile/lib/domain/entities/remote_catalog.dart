enum RemoteCatalogKind { points, rewards }

class RemoteCatalogItem {
  const RemoteCatalogItem(this.id, this.revision, this.values);
  final String id;
  final int revision;
  final Map<String, dynamic> values;
  String get title => (values['name'] ?? values['title']) as String;
  bool get enabled => values['enabled'] == true;
}

/// Validates only editable catalog data. Points, balances and account roles
/// cannot be changed through this contract.
class RemoteCatalogInput {
  RemoteCatalogInput(this.kind, Map<String, dynamic> values)
    : values = Map.unmodifiable(values) {
    final title = values[kind == RemoteCatalogKind.points ? 'name' : 'title'];
    if (title is! String || title.trim().isEmpty || title.length > 100) {
      throw const FormatException('Escribe un nombre de hasta 100 caracteres.');
    }
    if (values['enabled'] is! bool) {
      throw const FormatException('Selecciona el estado del elemento.');
    }
    for (final field in ['note', 'hours', 'detail', 'partner']) {
      if (values[field] != null &&
          (values[field] is! String ||
              (values[field] as String).length > 500)) {
        throw const FormatException('Los textos admiten hasta 500 caracteres.');
      }
    }
    if (kind == RemoteCatalogKind.points) {
      final lat = values['lat'];
      final lng = values['lng'];
      if ((lat == null) != (lng == null) ||
          (lat != null &&
              (lat is! num || !lat.isFinite || lat < -90 || lat > 90)) ||
          (lng != null &&
              (lng is! num || !lng.isFinite || lng < -180 || lng > 180))) {
        throw const FormatException(
          'Indica ambas coordenadas válidas o deja ambas vacías.',
        );
      }
    } else {
      final icon = values['icon'];
      if (icon != null &&
          (icon is! String ||
              !RegExp(r'^[a-z][a-z0-9_]{0,49}$').hasMatch(icon))) {
        throw const FormatException('Icono inválido.');
      }
      final cost = values['cost'];
      final stock = values['stock'];
      if (cost is! int ||
          cost < 1 ||
          cost > 1000000 ||
          (stock != null && (stock is! int || stock < 0 || stock > 1000000))) {
        throw const FormatException(
          'Costo: 1–1000000. Stock: vacío o 0–1000000.',
        );
      }
    }
  }
  final RemoteCatalogKind kind;
  final Map<String, dynamic> values;
}

abstract interface class RemoteCatalogRepository {
  Future<List<RemoteCatalogItem>> list(RemoteCatalogKind kind);
  Future<RemoteCatalogItem?> get(RemoteCatalogKind kind, String id);
  Future<Map<String, String>> categories();
  Future<void> save(String id, int? revision, RemoteCatalogInput input);

  /// Returns true if history requires deactivation instead of physical deletion.
  Future<bool> delete(RemoteCatalogKind kind, String id, int revision);
}
