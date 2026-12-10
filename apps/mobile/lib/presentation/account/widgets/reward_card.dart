import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/brand_surfaces.dart';
import 'reward_category_icon.dart';

/// Tarjeta ordenada de recompensa (OBS-11 + OBS-12):
/// jerarquía clara Nombre → Descripción → Costo/Disponibilidad → Acción,
/// con íconos diferenciados por categoría y soporte de 320–800 dp hasta 2×.
class RewardCard extends StatelessWidget {
  const RewardCard({
    super.key,
    required this.reward,
    required this.availablePoints,
    required this.canRedeem,
    required this.onRedeem,
  });

  final Map<String, dynamic> reward;
  final int availablePoints;
  final bool canRedeem;
  final VoidCallback? onRedeem;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final cost = reward['cost'] as int;
    final stock = reward['stock'] as int?;
    final soldOut = stock == 0;
    final affordable = availablePoints >= cost && !soldOut;
    final missing = cost - availablePoints;
    final description = rewardDisplayDescription(reward);
    final statusPill = StatusPill(
      label: soldOut
          ? 'Agotado'
          : affordable
          ? 'Disponible'
          : 'Bloqueado',
      icon: soldOut
          ? Icons.block_rounded
          : affordable
          ? Icons.check_rounded
          : Icons.lock_outline,
      highlighted: affordable,
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(icon: rewardIconFor(reward), size: 44),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reward['title'] as String,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        description,
                        style: TextStyle(
                          color: palette.textMuted,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$cost EcoPuntos',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontWeight: FontWeight.w700,
                      fontSize: 20,
                      color: palette.brand,
                    ),
                  ),
                  if (!soldOut && missing > 0)
                    Text(
                      missing == 1
                          ? 'Te falta 1 EcoPunto'
                          : 'Te faltan $missing EcoPuntos',
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 12.5,
                      ),
                    )
                  else if (stock != null && stock > 0 && stock <= 5)
                    Text(
                      stock == 1 ? 'Queda 1 unidad' : 'Quedan $stock unidades',
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
              statusPill,
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            onPressed: canRedeem && affordable ? onRedeem : null,
            child: Text(soldOut ? 'Agotado' : 'Canjear'),
          ),
        ],
      ),
    );
  }
}
