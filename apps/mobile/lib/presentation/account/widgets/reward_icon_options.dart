import 'package:flutter/material.dart';

/// Stable SVG names stored in rewards.icon; gift preserves category detection.
const rewardIconOptions = <String, ({String label, IconData icon})>{
  'gift': (label: 'Según categoría', icon: Icons.card_giftcard_outlined),
  'leaf': (label: 'Ecología', icon: Icons.eco_outlined),
  'tree': (label: 'Árbol', icon: Icons.park),
  'star': (label: 'Estrella', icon: Icons.star_outline),
  'trophy': (label: 'Trofeo', icon: Icons.emoji_events_outlined),
  'award': (label: 'Reconocimiento', icon: Icons.workspace_premium_outlined),
  'coffee': (label: 'Cafetería', icon: Icons.local_cafe_outlined),
  'book': (label: 'Libros', icon: Icons.menu_book),
  'pages': (label: 'Fotocopias', icon: Icons.description_outlined),
  'printer': (label: 'Impresiones', icon: Icons.print_outlined),
  'phone': (label: 'Recarga móvil', icon: Icons.phone_android),
  'wallet': (label: 'Billetera', icon: Icons.account_balance_wallet_outlined),
  'bus': (label: 'Transporte', icon: Icons.directions_bus_outlined),
  'ticket': (label: 'Entradas', icon: Icons.confirmation_number_outlined),
  'tag': (label: 'Descuento', icon: Icons.local_offer_outlined),
  'robot': (label: 'Tecnología', icon: Icons.smart_toy_outlined),
  'sun': (label: 'Bienestar', icon: Icons.light_mode_outlined),
  'graduation': (label: 'Educación', icon: Icons.school_outlined),
  'meal': (label: 'Alimentación', icon: Icons.restaurant_outlined),
  'sports': (label: 'Deportes', icon: Icons.sports_soccer),
  'shopping': (label: 'Compras', icon: Icons.shopping_bag_outlined),
  'heart': (label: 'Salud', icon: Icons.favorite_border),
};
