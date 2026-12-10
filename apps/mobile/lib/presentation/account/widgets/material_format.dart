/// Formatea códigos técnicos de materiales reciclables (pet, can, aluminum, etc.)
/// en etiquetas legibles en español para el estudiante.
String formatRecycledMaterial(String rawMaterial, {int quantity = 1}) {
  final normalized = rawMaterial.trim().toLowerCase();
  final singular = quantity == 1;
  switch (normalized) {
    case 'pet':
    case 'botella':
    case 'botellas':
    case 'botella_pet':
      return singular ? 'Botella PET' : 'Botellas PET';
    case 'can':
    case 'aluminum':
    case 'aluminium':
    case 'aluminio':
    case 'lata':
    case 'latas':
      return singular ? 'Lata de aluminio' : 'Latas de aluminio';
    case 'glass':
    case 'vidrio':
      return 'Vidrio';
    case 'paper':
    case 'papel':
      return 'Papel';
    case 'cardboard':
    case 'carton':
    case 'cartón':
      return 'Cartón';
    case '':
      return 'Material reciclable';
    default:
      final clean = rawMaterial.trim();
      return '${clean[0].toUpperCase()}${clean.substring(1)}';
  }
}

/// Convierte la lista JSON de items de un depósito en texto legible
/// (ej. "2 × Botellas PET, 1 × Lata de aluminio").
String formatRecycledItems(Object? value) {
  if (value is! List) return '';
  final parts = <String>[];
  for (final row in value.whereType<Map<dynamic, dynamic>>()) {
    final qtyRaw = row['qty'];
    final qty = qtyRaw is int ? qtyRaw : int.tryParse('$qtyRaw') ?? 1;
    final material = '${row['material'] ?? ''}';
    parts.add('$qty × ${formatRecycledMaterial(material, quantity: qty)}');
  }
  return parts.join(', ');
}
