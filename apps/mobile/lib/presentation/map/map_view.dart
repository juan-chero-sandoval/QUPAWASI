import '../../core/widgets/web_icon.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../app/dependencies.dart';
import '../../app/routes.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_modal_sheet.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/brand_surfaces.dart';
import '../../core/widgets/state_message.dart';
import '../../data/location/device_location.dart';
import '../../domain/entities/deposit_qr.dart';
import '../../domain/policies/nearest_point.dart';
import '../account/widgets/offline_map_notice.dart';
import '../common/connection_view_model.dart';
import 'map_view_model.dart';

class MapView extends StatelessWidget {
  const MapView({super.key, this.pointId});
  final String? pointId;

  @override
  Widget build(BuildContext context) {
    final deps = context.read<AppDependencies>();
    return ChangeNotifierProvider(
      key: ValueKey(pointId),
      create: (_) => MapViewModel(
        overview: deps.local.overview,
        catalog: deps.local.catalog,
        locate: deps.locate,
        pointId: pointId,
      ),
      child: const _Body(),
    );
  }
}

class _Body extends StatefulWidget {
  const _Body();

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> with WidgetsBindingObserver {
  bool _retryLocateOnResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _retryLocateOnResume) {
      _retryLocateOnResume = false;
      unawaited(context.read<MapViewModel>().findNearest());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _locate(MapViewModel vm) async {
    await vm.findNearest();
    if (!mounted) return;
    final requirement = vm.locationRequirement;
    if (requirement == null) return;
    _retryLocateOnResume = true;
    try {
      switch (requirement) {
        case LocationRequirement.serviceDisabled:
          await openDeviceLocationSettings();
        case LocationRequirement.permissionDeniedForever:
          await openDeviceAppSettings();
      }
    } catch (_) {
      _retryLocateOnResume = false;
    }
  }

  Future<void> import(BuildContext context, MapViewModel vm) async {
    final controller = TextEditingController();
    final raw = await showAppModalSheet<String>(
      context: context,
      builder: (sheetContext) => AppModalSheet(
        title: 'Cargar catálogo de tachos',
        subtitle: 'Se guarda localmente en este dispositivo',
        icon: Icons.file_upload_outlined,
        footer: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(sheetContext),
                child: const Text('Cancelar'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: () => Navigator.pop(sheetContext, controller.text),
                child: const Text('Cargar'),
              ),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Pega el JSON del catálogo con las coordenadas verificadas. Se guarda en este dispositivo.',
              style: Theme.of(sheetContext).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: controller,
              minLines: 4,
              maxLines: 10,
              maxLength: 100000,
              decoration: const InputDecoration(
                labelText: 'Catálogo JSON',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
    );
    // El modal puede continuar su animación de cierre usando el controlador.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    if (raw == null) return;
    final ok = await vm.importJson(raw);
    if (ok && context.mounted) AppToast.success(context, 'Catálogo guardado');
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MapViewModel>();
    final palette = AppPalette.of(context);
    // Las teselas y la superficie del mapa son claras en ambos temas.
    const mapPalette = AppPalette.light;
    final connectionState = context.watch<ConnectionViewModel>().state;
    final online = connectionState == InternetState.online;
    final offline = connectionState == InternetState.offline;
    final geographic = vm.points
        .where((p) => validCoordinates(p.latitude, p.longitude))
        .toList();
    final point = vm.selectedPoint;
    final nearest = vm.ranked.firstOrNull;
    final distances = {for (final r in vm.ranked) r.point.id: r.meters};
    final page = AppPage(
      title: 'Mapa',
      bottomAction: point == null
          ? null
          : FilledButton.icon(
              onPressed: () =>
                  context.go(AppRoutes.newRecord(pointId: point.id)),
              icon: const WebIcon(Icons.qr_code_scanner),
              label: const Text('Registrar en este punto'),
            ),
      actions: [
        IconButton(
          tooltip: 'Cargar catálogo de tachos',
          onPressed: vm.importing ? null : () => import(context, vm),
          icon: const WebIcon(Icons.file_upload_outlined),
        ),
      ],
      children: [
        if (vm.loading)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (geographic.isEmpty)
          StateMessage(
            icon: Icons.map_outlined,
            title: 'Sin ubicaciones en el mapa',
            actionLabel: 'Cargar catálogo',
            onAction: vm.importing ? null : () => import(context, vm),
          ),
        if (geographic.isNotEmpty) ...[
          Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
              border: Border.all(color: palette.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: SizedBox(
              height: 260,
              child: Stack(
                children: [
                  FlutterMap(
                    key: ValueKey(
                      '${vm.selected}-${vm.position?.latitude}-${geographic.map((p) => '${p.id}:${p.latitude}:${p.longitude}').join(',')}',
                    ),
                    options: MapOptions(
                      initialCenter:
                          validCoordinates(point?.latitude, point?.longitude)
                          ? LatLng(point!.latitude!, point.longitude!)
                          : LatLng(
                              geographic.first.latitude!,
                              geographic.first.longitude!,
                            ),
                      initialZoom: 16,
                    ),
                    children: [
                      if (online)
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'pe.edu.unp.qupawasi',
                        ),
                      MarkerLayer(
                        markers: [
                          for (final p in geographic)
                            Marker(
                              point: LatLng(p.latitude!, p.longitude!),
                              width: 48,
                              height: 48,
                              child: IconButton(
                                tooltip: p.name,
                                onPressed: () => vm.select(p.id),
                                icon: WebIcon(
                                  Icons.location_on,
                                  color: p.id == vm.selected
                                      ? mapPalette.brandStrong
                                      : mapPalette.textMuted,
                                  size: 36,
                                ),
                              ),
                            ),
                          if (vm.position != null)
                            Marker(
                              point: LatLng(
                                vm.position!.latitude,
                                vm.position!.longitude,
                              ),
                              child: Tooltip(
                                message: 'Tu ubicación',
                                child: WebIcon(
                                  Icons.my_location,
                                  color: mapPalette.brand,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  if (offline) const OfflineMapNotice(),
                ],
              ),
            ),
          ),
          if (online)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                '© OpenStreetMap contributors',
                style: TextStyle(fontSize: 12, color: palette.textMuted),
              ),
            ),
        ],
        const SizedBox(height: AppSpacing.md),
        Tooltip(
          message: 'Tu ubicación se usa solo al pedirla y no se guarda',
          child: OutlinedButton.icon(
            onPressed: vm.locating ? null : () => _locate(vm),
            icon: vm.locating
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const WebIcon(Icons.my_location),
            label: Text(
              vm.locating ? 'Buscando ubicación…' : 'Usar mi ubicación',
            ),
          ),
        ),
        if (nearest != null) ...[
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: palette.notice,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: palette.brand.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                const IconBadge(icon: Icons.near_me_outlined, size: 40),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'Más cercano: ${nearest.point.name} · '
                    '${formatDistanceMeters(nearest.meters)}',
                    style: TextStyle(
                      color: palette.onNotice,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (point != null && validCoordinates(point.latitude, point.longitude))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: AppCard(
              child: Row(
                children: [
                  const IconBadge(icon: Icons.location_on_outlined),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          point.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${point.latitude}, ${point.longitude}',
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (distances[point.id] case final meters?)
                    StatusPill(
                      label: formatDistanceMeters(meters),
                      highlighted: true,
                    ),
                ],
              ),
            ),
          ),
        const SectionHeader(title: 'Tachos'),
        for (final p in vm.points)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Material(
              key: ValueKey('point-${p.id}'),
              color: p.id == vm.selected ? palette.notice : palette.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: p.id == vm.selected ? palette.brand : palette.border,
                  width: p.id == vm.selected ? 1.5 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => vm.select(p.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm + 4,
                  ),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: WebIcon(
                          p.id == vm.selected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: p.id == vm.selected
                              ? palette.brand
                              : palette.textMuted,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (distances[p.id] != null)
                              Text(
                                '${formatDistanceMeters(distances[p.id]!)} en línea recta',
                                style: TextStyle(
                                  color: palette.textMuted,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (p.id == vm.selected)
                        const StatusPill(
                          label: 'Seleccionado',
                          icon: Icons.check_rounded,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (!vm.loading && point == null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: StateMessage(
              icon: Icons.location_off_outlined,
              title: vm.points.isEmpty
                  ? 'No hay puntos disponibles en el catálogo local.'
                  : 'Punto no encontrado. Elige uno de la lista.',
            ),
          ),
      ],
    );
    return ToastListener(listenable: vm, message: () => vm.error, child: page);
  }
}
