import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Uses the web's original SVGs and inherits the native control's icon theme.
class WebIcon extends Icon {
  const WebIcon(
    super.icon, {
    super.key,
    super.size,
    super.color,
    super.semanticLabel,
  });

  static final assets = <IconData, String>{
    Icons.home: 'home',
    Icons.home_outlined: 'home',
    Icons.recycling: 'recycle',
    Icons.recycling_outlined: 'recycle',
    Icons.place: 'pin',
    Icons.place_outlined: 'pin',
    Icons.location_on: 'pin',
    Icons.location_on_outlined: 'pin',
    Icons.card_giftcard: 'gift',
    Icons.card_giftcard_outlined: 'gift',
    Icons.person: 'user',
    Icons.person_outline: 'user',
    Icons.qr_code_scanner: 'qr',
    Icons.qr_code_scanner_rounded: 'qr',
    Icons.qr_code_2: 'qr',
    Icons.eco: 'leaf',
    Icons.eco_outlined: 'leaf',
    Icons.check: 'check',
    Icons.check_rounded: 'check',
    Icons.check_circle_rounded: 'success',
    Icons.check_circle_outline: 'success',
    Icons.info_outline: 'info',
    Icons.info: 'info',
    Icons.warning_amber_rounded: 'warning',
    Icons.error_rounded: 'warning',
    Icons.error_outline: 'warning',
    Icons.lock_outline: 'lock',
    Icons.lock: 'lock',
    Icons.arrow_back: 'back',
    Icons.chevron_left: 'back',
    Icons.close: 'close',
    Icons.close_rounded: 'close',
    Icons.edit: 'edit',
    Icons.edit_outlined: 'edit',
    Icons.edit_note: 'edit',
    Icons.delete: 'trash',
    Icons.delete_outline: 'trash',
    Icons.visibility: 'eye',
    Icons.visibility_off: 'eye_off',
    Icons.add: 'add',
    Icons.add_rounded: 'add',
    Icons.admin_panel_settings_outlined: 'shield',
    Icons.shield_outlined: 'shield',
    Icons.smart_toy_outlined: 'robot',
    Icons.camera_alt_outlined: 'camera',
    Icons.camera_alt: 'camera',
    Icons.public: 'globe',
    Icons.language: 'globe',
    Icons.emoji_events: 'trophy',
    Icons.emoji_events_outlined: 'trophy',
    Icons.park: 'tree',
    Icons.inventory_2_outlined: 'inbox',
    Icons.star: 'star',
    Icons.star_outline: 'star',
    Icons.local_cafe: 'coffee',
    Icons.local_cafe_outlined: 'coffee',
    Icons.phone_android: 'phone',
    Icons.phone_android_outlined: 'phone',
    Icons.smartphone: 'phone',
    Icons.credit_card: 'card',
    Icons.account_balance_wallet: 'wallet',
    Icons.account_balance_wallet_outlined: 'wallet',
    Icons.description: 'pages',
    Icons.description_outlined: 'pages',
    Icons.print: 'printer',
    Icons.print_outlined: 'printer',
    Icons.directions_bus_outlined: 'bus',
    Icons.confirmation_number_outlined: 'ticket',
    Icons.my_location: 'target',
    Icons.gps_fixed: 'target',
    Icons.menu_book: 'book',
    Icons.local_offer_outlined: 'tag',
    Icons.light_mode_outlined: 'sun',
    Icons.light_mode: 'sun',
    Icons.notifications_outlined: 'bell',
    Icons.workspace_premium_outlined: 'award',
    Icons.school_outlined: 'graduation',
    Icons.restaurant_outlined: 'meal',
    Icons.sports_soccer: 'sports',
    Icons.shopping_bag_outlined: 'shopping',
    Icons.favorite_border: 'heart',
  };

  @override
  Widget build(BuildContext context) {
    final asset = assets[icon];
    if (asset == null) return super.build(context);
    final theme = IconTheme.of(context);
    final resolved =
        color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    final opacity = theme.opacity ?? 1;
    final effective = opacity == 1
        ? resolved
        : resolved.withValues(alpha: resolved.a * opacity);
    return SvgPicture.asset(
      'assets/icons/web/$asset.svg',
      width: size ?? theme.size ?? 24,
      height: size ?? theme.size ?? 24,
      colorFilter: ColorFilter.mode(effective, BlendMode.srcIn),
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}
