import '../../core/widgets/web_icon.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app/dependencies.dart';
import '../../app/routes.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/brand_surfaces.dart';
import 'qr_camera_view.dart';
import 'qr_deposit_view_model.dart';
import 'record_format.dart';

class QrDepositView extends StatelessWidget {
  const QrDepositView({super.key, this.pointId});
  final String? pointId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => QrDepositViewModel(
      deposits: context.read<AppDependencies>().local.deposits,
      overview: context.read<AppDependencies>().local.overview,
      expectedPointId: pointId,
    ),
    child: const _Body(),
  );
}

class _Body extends StatefulWidget {
  const _Body();
  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  bool scanning = false;

  Future<void> scan() async {
    if (scanning) return;
    setState(() => scanning = true);
    final vm = context.read<QrDepositViewModel>();
    final adapter = context.read<AppDependencies>().scanQr;
    try {
      final raw = adapter != null
          ? await adapter()
          : await Navigator.of(context, rootNavigator: true).push<String>(
              MaterialPageRoute(builder: (_) => const QrCameraView()),
            );
      if (raw != null && mounted) {
        await vm.read(raw);
        if (mounted && vm.error != null) AppToast.error(context, vm.error!);
      }
    } catch (_) {
      if (mounted) {
        AppToast.error(context, 'No se pudo abrir la cámara. Reintenta.');
      }
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<QrDepositViewModel>();
    final receipt = vm.receipt;
    final palette = AppPalette.of(context);
    return AppPage(
      title: 'Registrar reciclaje',
      showBack: true,
      bottomAction: receipt == null
          ? FilledButton.icon(
              onPressed: scanning || vm.busy ? null : scan,
              icon: const WebIcon(Icons.qr_code_scanner_rounded),
              label: const Text('Escanear QR'),
            )
          : FilledButton.icon(
              onPressed: vm.busy
                  ? null
                  : () async {
                      final id = await vm.confirm();
                      if (!context.mounted) return;
                      if (id != null) {
                        AppToast.success(context, 'Reciclaje registrado');
                        context.go(AppRoutes.recordDetail(id));
                      } else if (vm.error != null) {
                        AppToast.error(context, vm.error!);
                      }
                    },
              icon: const WebIcon(Icons.check_rounded),
              label: Text(vm.busy ? 'Guardando…' : 'Confirmar reciclaje'),
            ),
      children: [
        Row(
          children: [
            Expanded(
              child: _ScanStep(
                number: '01',
                label: 'Escanea',
                active: receipt == null,
                completed: receipt != null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ScanStep(
                number: '02',
                label: 'Confirma',
                active: receipt != null,
                completed: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        if (receipt == null) ...[
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                const Center(child: ScanEmblem(size: 152)),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Escanea el recibo QR del tacho',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Apunta la cámara al código en pantalla para validar material, cantidad y EcoPuntos.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ] else ...[
          BrandSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusPill(
                  label: '+${vm.points} EcoPuntos',
                  icon: Icons.eco_outlined,
                  highlighted: true,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  RecordFormat.quantity(
                    receipt.input.material,
                    receipt.input.quantity,
                  ),
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(color: palette.onBrandStrong),
                ),
                const SizedBox(height: 4),
                Text(
                  vm.point!.name,
                  style: TextStyle(
                    color: palette.onBrandStrong.withValues(alpha: 0.88),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ReceiptLine(
                  icon: Icons.schedule_outlined,
                  label: 'Fecha y hora',
                  value: RecordFormat.dateTime(
                    context,
                    receipt.input.occurredAt,
                  ),
                ),
                const Divider(),
                _ReceiptLine(
                  icon: Icons.location_on_outlined,
                  label: 'Ubicación',
                  value: '${receipt.latitude}, ${receipt.longitude}',
                ),
                const Divider(),
                _ReceiptLine(
                  icon: Icons.receipt_long_outlined,
                  label: 'Depósito',
                  value: receipt.depositId,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: vm.busy ? null : vm.clear,
            icon: const WebIcon(Icons.qr_code_scanner_rounded),
            label: const Text('Leer otro QR'),
          ),
        ],
      ],
    );
  }
}

class _ScanStep extends StatelessWidget {
  const _ScanStep({
    required this.number,
    required this.label,
    required this.active,
    required this.completed,
  });

  final String number;
  final String label;
  final bool active;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Semantics(
      selected: active,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: active ? p.notice : p.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active || completed ? p.brand : p.border,
            width: active ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: completed || active ? p.brandStrong : p.iconBadge,
                borderRadius: BorderRadius.circular(10),
              ),
              child: completed
                  ? ExcludeSemantics(
                      child: WebIcon(
                        Icons.check_rounded,
                        size: 16,
                        color: p.onBrandStrong,
                      ),
                    )
                  : Text(
                      number,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: active ? p.onBrandStrong : p.brand,
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: p.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptLine extends StatelessWidget {
  const _ReceiptLine({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: WebIcon(icon, size: 20, color: p.brand)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 12, color: p.textMuted)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
