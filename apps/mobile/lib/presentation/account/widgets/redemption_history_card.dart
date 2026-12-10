import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_modal_sheet.dart';
import '../../../core/widgets/brand_surfaces.dart';
import '../../../core/widgets/web_icon.dart';
import '../../common/connection_view_model.dart';
import 'redemption_code_sheet.dart';

/// Tarjeta simplificada para «Mis canjes» (OBS-19 + OBS-20):
/// - Destaca nombre del premio, estado, costo y fecha/hora local.
/// - Oculta el código extenso de 36 caracteres y ofrece «Ver código».
/// - Dispone de acción de cancelación con advertencia explícita.
class RedemptionHistoryCard extends StatelessWidget {
  const RedemptionHistoryCard({
    super.key,
    required this.redemption,
    required this.canActOnline,
    required this.onViewCode,
    required this.onCancel,
  });

  final Map<String, dynamic> redemption;
  final bool canActOnline;
  final VoidCallback onViewCode;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final title = redemption['reward_title'] as String? ?? 'Recompensa';
    final cost = redemption['cost'] as int?;
    final isCanceled = redemption['canceled_at'] != null;
    final isFulfilled = redemption['fulfilled'] == true;
    final isActive = !isCanceled && !isFulfilled;
    final canCancel = isActive && redemption['stock_reserved'] != null;
    final formattedDate = formatRedemptionDateTime(
      context,
      redemption['created_at'],
    );
    final metadataParts = [if (cost != null) '$cost EcoPuntos', ?formattedDate];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (metadataParts.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        metadataParts.join(' · '),
                        style: TextStyle(
                          color: palette.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              StatusPill(
                label: isCanceled
                    ? 'Cancelado'
                    : isFulfilled
                    ? 'Entregado'
                    : 'Activo',
                icon: isCanceled ? Icons.block_rounded : Icons.check_rounded,
                highlighted: isActive,
              ),
            ],
          ),
          if (isActive) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                OutlinedButton.icon(
                  onPressed: onViewCode,
                  icon: const WebIcon(Icons.visibility, size: 18),
                  label: const Text('Ver código'),
                ),
                if (canCancel)
                  OutlinedButton(
                    onPressed: canActOnline ? onCancel : null,
                    child: const Text('Cancelar canje'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Modal de advertencia explícita antes de cancelar un canje activo (OBS-20):
/// explica invalidación permanente del código y política de devolución de
/// EcoPuntos, bloqueando doble toque y reaccionando a desconexión.
class RedemptionCancelSheet extends StatefulWidget {
  const RedemptionCancelSheet({
    super.key,
    required this.redemption,
    required this.connection,
  });

  final Map<String, dynamic> redemption;
  final ConnectionViewModel connection;

  @override
  State<RedemptionCancelSheet> createState() => _RedemptionCancelSheetState();
}

class _RedemptionCancelSheetState extends State<RedemptionCancelSheet> {
  bool _decided = false;

  void _finish(bool confirmed) {
    if (_decided) return;
    setState(() => _decided = true);
    Navigator.of(context).pop(confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final title = widget.redemption['reward_title'] as String? ?? 'Recompensa';
    final cost = widget.redemption['cost'] as int?;

    return ListenableBuilder(
      listenable: widget.connection,
      builder: (context, _) {
        final offline = widget.connection.state == InternetState.offline;
        return AppModalSheet(
          title: '¿Cancelar este canje?',
          subtitle: cost != null ? '$title · $cost EcoPuntos' : title,
          icon: Icons.warning_amber_rounded,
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
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  ),
                  onPressed: _decided || offline ? null : () => _finish(true),
                  child: const Text('Sí, cancelar canje'),
                ),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: palette.notice,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: palette.brand.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• El código de canje quedará anulado de forma permanente y ya no podrás usarlo para reclamar el premio.',
                      style: TextStyle(
                        color: palette.onNotice,
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      cost != null
                          ? '• Se devolverán $cost EcoPuntos a tu saldo disponible.'
                          : '• Los EcoPuntos de este canje se devolverán a tu saldo disponible.',
                      style: TextStyle(
                        color: palette.onNotice,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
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
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      'Sin conexión a Internet. Conéctate para cancelar este canje.',
                      style: TextStyle(
                        color: scheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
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

Future<bool> showRedemptionCancelSheet({
  required BuildContext context,
  required Map<String, dynamic> redemption,
  required ConnectionViewModel connection,
}) async =>
    await showAppModalSheet<bool>(
      context: context,
      builder: (_) =>
          RedemptionCancelSheet(redemption: redemption, connection: connection),
    ) ??
    false;
