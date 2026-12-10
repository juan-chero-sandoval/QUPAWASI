import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_modal_sheet.dart';
import '../../../core/widgets/web_icon.dart';
import '../../common/connection_view_model.dart';
import 'reward_category_icon.dart';

/// Hoja modal de confirmación de canje (OBS-15, OBS-16, OBS-17):
/// - Muestra instrucciones explícitas de entrega por categoría.
/// - Escucha `ConnectionViewModel` en vivo y deshabilita el botón final sin red.
/// - Bloquea doble/triple pulsación rápida con bandera local `_decided`.
class RedemptionConfirmSheet extends StatefulWidget {
  const RedemptionConfirmSheet({
    super.key,
    required this.reward,
    required this.availablePoints,
    required this.connection,
  });

  final Map<String, dynamic> reward;
  final int availablePoints;
  final ConnectionViewModel connection;

  @override
  State<RedemptionConfirmSheet> createState() => _RedemptionConfirmSheetState();
}

class _RedemptionConfirmSheetState extends State<RedemptionConfirmSheet> {
  bool _decided = false;

  void _finish(bool confirmed) {
    if (_decided) return;
    setState(() => _decided = true);
    Navigator.of(context).pop(confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final title = widget.reward['title'] as String? ?? 'Recompensa';
    final cost = widget.reward['cost'] as int? ?? 0;
    final remaining = widget.availablePoints - cost;
    final instructions = rewardClaimInstructions(widget.reward);

    return ListenableBuilder(
      listenable: widget.connection,
      builder: (context, _) {
        final offline = widget.connection.state == InternetState.offline;
        return AppModalSheet(
          title: 'Canjear recompensa',
          subtitle: 'Revisa los detalles antes de confirmar',
          icon: rewardIconFor(widget.reward),
          footer: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _decided ? null : () => _finish(false),
                  child: const Text('Volver'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _decided || offline ? null : () => _finish(true),
                  child: const Text('Canjear'),
                ),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '$cost EcoPuntos',
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: palette.brand,
                      ),
                    ),
                    if (remaining >= 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Te quedarán $remaining EcoPuntos disponibles.',
                        style: TextStyle(
                          color: palette.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: palette.notice,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: palette.brand.withValues(alpha: 0.28),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: WebIcon(
                        Icons.info_outline,
                        size: 18,
                        color: palette.brand,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '¿Cómo recibir tu premio?',
                            style: TextStyle(
                              color: palette.onNotice,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            instructions,
                            style: TextStyle(
                              color: palette.onNotice,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (offline) ...[
                const SizedBox(height: AppSpacing.md),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm + 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.wifi_off_rounded,
                          size: 18,
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'Sin conexión a Internet. Conéctate para confirmar este canje.',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onErrorContainer,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Muestra un modal de confirmación de canje y retorna `true` solo si el usuario
/// confirma con conexión activa.
Future<bool> showRedemptionConfirmSheet({
  required BuildContext context,
  required Map<String, dynamic> reward,
  required int availablePoints,
  required ConnectionViewModel connection,
}) async =>
    await showAppModalSheet<bool>(
      context: context,
      builder: (_) => RedemptionConfirmSheet(
        reward: reward,
        availablePoints: availablePoints,
        connection: connection,
      ),
    ) ??
    false;
