import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_modal_sheet.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/web_icon.dart';
import '../../recycling/record_format.dart';
import 'reward_category_icon.dart';

/// Formatea `created_at` ISO en fecha y hora local legible; devuelve `null` si
/// el valor falta o no es válido.
String? formatRedemptionDateTime(BuildContext context, Object? rawCreatedAt) {
  if (rawCreatedAt is! String || rawCreatedAt.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(rawCreatedAt);
  if (parsed == null) return null;
  return RecordFormat.dateTime(context, parsed);
}

/// Ventana secundaria de detalle y copia del código de canje (OBS-18 + OBS-19).
/// Usa `palette.onNotice` sobre `palette.notice` (contraste > 8:1 en claro y
/// oscuro, corrigiendo el bajo contraste previo de `palette.brandStrong`).
class RedemptionCodeSheet extends StatelessWidget {
  const RedemptionCodeSheet({
    super.key,
    required this.rewardTitle,
    required this.code,
    this.cost,
    this.createdAt,
    this.instructions,
    this.onCopy,
  });

  final String rewardTitle;
  final String code;
  final int? cost;
  final Object? createdAt;
  final String? instructions;
  final Future<void> Function(String code)? onCopy;

  Future<void> _copy(BuildContext context) async {
    if (onCopy != null) {
      await onCopy!(code);
    } else {
      await Clipboard.setData(ClipboardData(text: code));
    }
    if (context.mounted) {
      AppToast.success(context, 'Código copiado');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final formattedDate = formatRedemptionDateTime(context, createdAt);
    final subtitleParts = [if (cost != null) '$cost EcoPuntos', ?formattedDate];

    return AppModalSheet(
      title: 'Código de canje',
      subtitle: subtitleParts.isEmpty ? null : subtitleParts.join(' · '),
      icon: Icons.qr_code_2,
      footer: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cerrar'),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              onPressed: () => _copy(context),
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copiar código'),
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            rewardTitle,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: palette.notice,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: palette.brand.withValues(alpha: 0.4)),
            ),
            child: Column(
              children: [
                Text(
                  'Presenta este código para reclamar tu premio',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.onNotice.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SelectableText(
                  code,
                  key: const ValueKey('redemption-code-value'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: palette.onNotice,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          if (instructions != null && instructions!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              instructions!,
              style: TextStyle(
                color: palette.textMuted,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ventana clara de confirmación de «Canje registrado» (OBS-18):
/// destaca el nombre del premio y el éxito, reservando el código extenso para
/// la vista secundaria `RedemptionCodeSheet` con alto contraste y copia fácil.
class RedemptionSuccessSheet extends StatelessWidget {
  const RedemptionSuccessSheet({
    super.key,
    required this.redemption,
    this.reward,
    this.onCopy,
  });

  final Map<String, dynamic> redemption;
  final Map<String, dynamic>? reward;
  final Future<void> Function(String code)? onCopy;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final rewardTitle =
        (redemption['reward_title'] ?? reward?['title'] ?? 'Recompensa')
            as String;
    final cost = (redemption['cost'] ?? reward?['cost']) as int?;
    final code = '${redemption['code'] ?? ''}';
    final instructions = rewardClaimInstructions(
      reward ?? {'reward_title': rewardTitle},
    );

    return AppModalSheet(
      title: 'Canje registrado',
      subtitle: 'Tu recompensa quedó guardada en «Mis canjes»',
      icon: Icons.check_circle_outline,
      footer: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cerrar'),
            ),
          ),
          if (code.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  showRedemptionCodeSheet(
                    context: navigator.context,
                    rewardTitle: rewardTitle,
                    code: code,
                    cost: cost,
                    createdAt: redemption['created_at'],
                    instructions: instructions,
                    onCopy: onCopy,
                  );
                },
                icon: const WebIcon(Icons.visibility, size: 18),
                label: const Text('Ver código'),
              ),
            ),
          ],
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconBadge(
                  icon: rewardIconFor(reward ?? {'reward_title': rewardTitle}),
                  size: 44,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rewardTitle,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (cost != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          '-$cost EcoPuntos',
                          style: TextStyle(
                            color: palette.brand,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            instructions,
            style: TextStyle(
              color: palette.textMuted,
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showRedemptionCodeSheet({
  required BuildContext context,
  required String rewardTitle,
  required String code,
  int? cost,
  Object? createdAt,
  String? instructions,
  Future<void> Function(String code)? onCopy,
}) => showAppModalSheet<void>(
  context: context,
  builder: (_) => RedemptionCodeSheet(
    rewardTitle: rewardTitle,
    code: code,
    cost: cost,
    createdAt: createdAt,
    instructions: instructions,
    onCopy: onCopy,
  ),
);

Future<void> showRedemptionSuccessSheet({
  required BuildContext context,
  required Map<String, dynamic> redemption,
  Map<String, dynamic>? reward,
  Future<void> Function(String code)? onCopy,
}) => showAppModalSheet<void>(
  context: context,
  builder: (_) => RedemptionSuccessSheet(
    redemption: redemption,
    reward: reward,
    onCopy: onCopy,
  ),
);
