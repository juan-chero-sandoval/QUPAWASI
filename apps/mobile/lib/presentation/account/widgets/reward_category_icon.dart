import 'package:flutter/material.dart';

import 'reward_icon_options.dart';

/// Categorías semánticas reconocidas para asignar íconos uniformes e
/// instrucciones claras de entrega en recompensas conectadas.
enum RewardKind {
  yape,
  mobileTopUp,
  cafeteria,
  photocopies,
  stationery,
  transport,
  discount,
  other,
}

String _normalize(String? value) {
  if (value == null) return '';
  return value
      .trim()
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ñ', 'n');
}

/// Clasifica una recompensa del catálogo remoto a partir del nombre de
/// categoría, `category_id` y título para mantener compatibilidad con
/// nuevas categorías creadas desde administración.
RewardKind rewardKindFor(Map<String, dynamic> reward) {
  final categoryName = _normalize(
    (reward['categories'] as Map?)?['name'] as String?,
  );
  final categoryId = _normalize(reward['category_id'] as String?);
  final title = _normalize(
    (reward['title'] ?? reward['reward_title']) as String?,
  );
  final haystack = '$categoryName $categoryId $title';

  if (haystack.contains('yape') || haystack.contains('billetera')) {
    return RewardKind.yape;
  }
  if (haystack.contains('movil') ||
      haystack.contains('mobile') ||
      haystack.contains('recarga') ||
      haystack.contains('saldo')) {
    return RewardKind.mobileTopUp;
  }
  if (haystack.contains('cafeteria') ||
      haystack.contains('cafe') ||
      haystack.contains('coffee') ||
      haystack.contains('bebida') ||
      haystack.contains('comedor')) {
    return RewardKind.cafeteria;
  }
  if (haystack.contains('fotocopia') ||
      haystack.contains('photocop') ||
      haystack.contains('impresion') ||
      haystack.contains('anillado') ||
      haystack.contains('hoja')) {
    return RewardKind.photocopies;
  }
  if (haystack.contains('libreria') ||
      haystack.contains('utiles') ||
      haystack.contains('cuaderno') ||
      haystack.contains('libro')) {
    return RewardKind.stationery;
  }
  if (haystack.contains('bus') || haystack.contains('transporte')) {
    return RewardKind.transport;
  }
  if (haystack.contains('descuento') ||
      haystack.contains('cupon') ||
      haystack.contains('vale')) {
    return RewardKind.discount;
  }
  return RewardKind.other;
}

/// Devuelve el ícono de la familia SVG (`WebIcon.assets`) acorde a la categoría.
IconData rewardIconFor(Map<String, dynamic> reward) {
  final selected = reward['icon'];
  if (selected != 'gift' && rewardIconOptions.containsKey(selected)) {
    return rewardIconOptions[selected]!.icon;
  }
  return switch (rewardKindFor(reward)) {
    RewardKind.yape => Icons.account_balance_wallet_outlined,
    RewardKind.mobileTopUp => Icons.phone_android,
    RewardKind.cafeteria => Icons.local_cafe_outlined,
    RewardKind.photocopies => Icons.description_outlined,
    RewardKind.stationery => Icons.menu_book,
    RewardKind.transport => Icons.directions_bus_outlined,
    RewardKind.discount => Icons.local_offer_outlined,
    RewardKind.other => Icons.card_giftcard_outlined,
  };
}

/// Instrucciones claras y honestas de entrega según el tipo de recompensa
/// (OBS-15 / I3-15 / Mejora 06).
String rewardClaimInstructions(Map<String, dynamic> reward) {
  final partner = (reward['partner'] as String?)?.trim();
  final partnerText = (partner != null && partner.isNotEmpty)
      ? ' en $partner'
      : '';
  return switch (rewardKindFor(reward)) {
    RewardKind.mobileTopUp => 'Al confirmar recibirás un código de canje. Preséntalo en el módulo de atención Q’UPA WASI e indica tu número celular y operador para procesar tu recarga.',
    RewardKind.yape => 'Al confirmar recibirás un código de canje. Preséntalo en el módulo de atención Q’UPA WASI junto con tu número Yape para validar y procesar el envío.',
    RewardKind.photocopies =>
      'Al confirmar recibirás un código de canje para presentarlo$partnerText al solicitar tus fotocopias.',
    RewardKind.cafeteria =>
      'Al confirmar recibirás un código de canje para presentarlo$partnerText al momento de tu compra.',
    _ =>
      'Al confirmar recibirás un código de canje. Preséntalo$partnerText en el módulo de atención Q’UPA WASI para reclamar tu recompensa.',
  };
}

/// Normaliza descripciones heredadas que prometían envío automático a un número
/// registrado cuando la app opera mediante código de canje en módulo.
String rewardDisplayDescription(Map<String, dynamic> reward) {
  final raw = (reward['detail'] as String?)?.trim() ?? '';
  if (rewardKindFor(reward) == RewardKind.yape &&
      _normalize(raw).contains('numero yape registrado')) {
    return 'Presenta tu código de canje en el módulo Q’UPA WASI con tu número Yape.';
  }
  return raw;
}
