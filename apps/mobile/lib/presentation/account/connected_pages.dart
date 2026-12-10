import '../../core/widgets/web_icon.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_modal_sheet.dart';
import '../../core/widgets/app_page.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/brand_surfaces.dart';
import '../../core/widgets/state_message.dart';
import '../../data/local/connected_offline_store.dart';
import '../../data/location/device_location.dart';
import '../../data/remote/supabase_account_repository.dart';
import '../../domain/entities/app_preferences.dart';
import '../../domain/entities/recycling_statistics.dart';
import '../../domain/entities/remote_catalog.dart';
import '../../domain/policies/nearest_point.dart';
import '../common/connection_view_model.dart';
import '../common/user_avatar.dart';
import '../home/widgets/points_summary_card.dart';
import '../recycling/qr_camera_view.dart';
import '../settings/app_settings_view_model.dart';
import '../shell/app_shell.dart';
import 'connected_account_view_model.dart';
import 'connected_catalog_view.dart';
import 'widgets/material_format.dart';
import 'widgets/offline_map_notice.dart';

class ConnectedPages extends StatefulWidget {
  const ConnectedPages({
    super.key,
    required this.settings,
    required this.onSignOut,
    this.scanQr,
  });

  final AppSettingsViewModel settings;
  final Future<void> Function() onSignOut;
  final Future<String?> Function()? scanQr;

  @override
  State<ConnectedPages> createState() => _ConnectedPagesState();
}

class _ConnectedPagesState extends State<ConnectedPages>
    with WidgetsBindingObserver {
  int _tab = 0;
  bool _scanning = false;
  bool _signingOut = false;
  bool _retryLocateOnResume = false;
  String? _rewardCategory;
  InternetState _lastInternetState = InternetState.unknown;

  late final ConnectedAccountViewModel _account = context
      .read<ConnectedAccountViewModel>();
  late final ConnectionViewModel _connection = context
      .read<ConnectionViewModel>();

  bool get _isOffline => _connection.state == InternetState.offline;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastInternetState = _connection.state;
    _connection.addListener(_onConnectionChanged);
  }

  void _onConnectionChanged() {
    final current = _connection.state;
    final reconnected =
        current == InternetState.online &&
        _lastInternetState != InternetState.online;
    _lastInternetState = current;
    if (reconnected && mounted) {
      unawaited(_syncNow(silentIfEmpty: true));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_retryLocateOnResume) {
      _retryLocateOnResume = false;
      unawaited(_locateNearest());
      return;
    }
    if (!_isOffline && !_account.working) {
      unawaited(_syncNow(silentIfEmpty: true));
    }
  }

  @override
  void dispose() {
    _connection.removeListener(_onConnectionChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _syncNow({bool silentIfEmpty = false}) async {
    if (_isOffline) {
      if (!silentIfEmpty && mounted) {
        AppToast.info(
          context,
          'Estás sin conexión. Tus reciclajes se sincronizarán cuando recuperes Internet.',
        );
      }
      return;
    }
    final hadPending = _account.pendingSyncCount > 0;
    if (hadPending) {
      final report = await _account.syncPending();
      if (!mounted) return;
      if (report.synced > 0) {
        final label = report.synced == 1
            ? '1 movimiento sincronizado'
            : '${report.synced} movimientos sincronizados';
        AppToast.success(context, label);
      }
      if (report.failed > 0) {
        AppToast.error(
          context,
          'Algunos envíos pendientes requieren revisión.',
        );
      }
    } else if (!silentIfEmpty || _account.profile == null) {
      await _account.refresh();
    }
  }

  Future<void> _locateNearest() async {
    await _account.findNearest();
    if (!mounted) return;
    final requirement = _account.locationRequirement;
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

  Future<void> _scan({String? pointId, String? pointName}) async {
    if (_scanning || _account.working || _signingOut) return;
    if (_account.isOnCooldown) {
      AppToast.info(
        context,
        'Espera ${_account.cooldownRemainingSeconds} s antes de registrar otro reciclaje.',
      );
      return;
    }
    _account.clearActionError();
    setState(() => _scanning = true);
    try {
      final raw = widget.scanQr != null
          ? await widget.scanQr!()
          : await Navigator.of(context).push<String>(
              MaterialPageRoute(
                builder: (_) => const QrCameraView(simulated: false),
              ),
            );
      if (!mounted || raw == null) return;

      if (_isOffline) {
        await _confirmAndQueueOffline(
          raw,
          pointId: pointId,
          pointName: pointName,
        );
        return;
      }

      final captureId = ConnectedAccountViewModel.parseCaptureId(
        raw,
        expectedPoint: pointId,
      );
      AccountRow capture;
      try {
        capture = await _account.preview(raw, expectedPoint: pointId);
      } catch (error) {
        if (!mounted) return;
        // Solo guardar en cola offline si hubo un fallo transitorio de red al consultar.
        if (ConnectedAccountViewModel.isTransientError(error)) {
          await _confirmAndQueueOffline(
            raw,
            pointId: pointId,
            pointName: pointName,
          );
          return;
        }
        rethrow;
      }
      if (!mounted) return;
      if (capture['already_claimed'] == true ||
          _account.isCaptureAlreadyRegistered(captureId)) {
        AppToast.info(
          context,
          'Este código QR ya fue registrado. No se agregarán EcoPuntos adicionales.',
        );
        return;
      }
      final confirmed = await _confirmCapture(capture);
      if (!mounted || !confirmed) return;
      final outcome = await _account.claimOrQueue(capture);
      if (!mounted) return;
      switch (outcome) {
        case SyncWriteOutcome.synced:
          AppToast.success(context, 'Depósito registrado');
        case SyncWriteOutcome.queued:
          AppToast.info(
            context,
            'Reciclaje guardado. Se sincronizará cuando recuperes Internet.',
          );
        case SyncWriteOutcome.failed:
          if (_account.locationRequirement != null) {
            await _handleLocationRequirement(_account.locationRequirement!);
          }
          if (mounted && _account.actionError != null) {
            AppToast.error(context, _account.actionError!);
          }
      }
    } catch (error) {
      if (mounted) AppToast.error(context, accountError(error));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _handleLocationRequirement(
    LocationRequirement requirement,
  ) async {
    try {
      switch (requirement) {
        case LocationRequirement.serviceDisabled:
          await openDeviceLocationSettings();
        case LocationRequirement.permissionDeniedForever:
          await openDeviceAppSettings();
      }
    } catch (_) {
      // El toast de error ya informó al usuario.
    }
  }

  Future<void> _confirmAndQueueOffline(
    String raw, {
    String? pointId,
    String? pointName,
  }) async {
    final captureId = ConnectedAccountViewModel.parseCaptureId(
      raw,
      expectedPoint: pointId,
    );
    if (_account.isCaptureAlreadyRegistered(captureId)) {
      AppToast.info(
        context,
        'Este código QR ya fue registrado. No se agregarán EcoPuntos adicionales.',
      );
      return;
    }
    if (_account.isCaptureAlreadyQueued(captureId)) {
      AppToast.info(
        context,
        'Este código QR ya está guardado y se sincronizará cuando recuperes Internet.',
      );
      return;
    }
    final confirmed = await _confirm(
      'Guardar reciclaje sin conexión',
      'Este reciclaje se guardará en tu dispositivo y se sincronizará automáticamente cuando recuperes Internet.',
      'Guardar',
      icon: Icons.qr_code_scanner_rounded,
    );
    if (!mounted || !confirmed) return;
    if (await _account.queueOfflineCapture(
          raw,
          expectedPoint: pointId,
          pointName: pointName,
        ) &&
        mounted) {
      AppToast.info(
        context,
        'Reciclaje guardado. Se sincronizará cuando recuperes Internet.',
      );
    }
  }

  Future<bool> _confirmCapture(AccountRow capture) async =>
      await showAppModalSheet<bool>(
        context: context,
        builder: (sheetContext) {
          final palette = AppPalette.of(sheetContext);
          final points = capture['points'];
          return AppModalSheet(
            title: 'Confirmar depósito',
            subtitle: 'Verifica el recibo antes de acreditar',
            icon: Icons.qr_code_scanner_rounded,
            footer: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext, false),
                    child: const Text('Volver'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(sheetContext, true),
                    icon: const WebIcon(Icons.check_rounded),
                    label: const Text('Registrar'),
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
                        '${capture['point_name'] ?? 'Tacho UNP'}',
                        style: Theme.of(sheetContext).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _items(capture['items']),
                        style: TextStyle(color: palette.textMuted),
                      ),
                      if (points is int && points > 0) ...[
                        const SizedBox(height: AppSpacing.md),
                        StatusPill(
                          label: '+$points EcoPuntos',
                          icon: Icons.eco_outlined,
                          highlighted: true,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ) ??
      false;

  Future<bool> _confirm(
    String title,
    String description,
    String action, {
    IconData icon = Icons.info_outline,
    bool destructive = false,
  }) async =>
      await showAppModalSheet<bool>(
        context: context,
        builder: (sheetContext) {
          final scheme = Theme.of(sheetContext).colorScheme;
          return AppModalSheet(
            title: title,
            icon: destructive ? Icons.warning_amber_rounded : icon,
            footer: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext, false),
                    child: const Text('Volver'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    style: destructive
                        ? FilledButton.styleFrom(
                            backgroundColor: scheme.error,
                            foregroundColor: scheme.onError,
                          )
                        : null,
                    onPressed: () => Navigator.pop(sheetContext, true),
                    child: Text(action),
                  ),
                ),
              ],
            ),
            child: Text(
              description,
              style: Theme.of(sheetContext).textTheme.bodyLarge,
            ),
          );
        },
      ) ??
      false;

  Future<void> _redeem(String rewardId, {AccountRow? reward}) async {
    if (reward != null &&
        !await _confirm(
          'Canjear recompensa',
          '${reward['title']} · ${reward['cost']} EcoPuntos',
          'Canjear',
          icon: Icons.card_giftcard_outlined,
        )) {
      return;
    }
    if (!mounted) return;
    final result = await _account.redeem(rewardId);
    if (result == null || !mounted) return;
    await showAppModalSheet<void>(
      context: context,
      builder: (sheetContext) {
        final palette = AppPalette.of(sheetContext);
        return AppModalSheet(
          title: 'Canje registrado',
          subtitle: 'Presenta este código para recibir tu recompensa',
          icon: Icons.check_circle_outline,
          footer: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(sheetContext),
              child: const Text('Cerrar'),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: palette.notice,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: palette.brand.withValues(alpha: 0.35)),
            ),
            child: Column(
              children: [
                Text(
                  'Código de canje',
                  style: TextStyle(
                    color: palette.onNotice,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SelectableText(
                  '${result['code']}',
                  textAlign: TextAlign.center,
                  style: Theme.of(sheetContext).textTheme.headlineSmall
                      ?.copyWith(
                        color: palette.brandStrong,
                        letterSpacing: 1.5,
                      ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _edit(String id) async {
    final record = _account.record(id, offline: _isOffline);
    final note = await showAppModalSheet<String>(
      context: context,
      routeSettings: RouteSettings(name: '/recycling/$id'),
      builder: (sheetContext) => FutureBuilder<AccountRow?>(
        future: record,
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return _RecordNoteSheet(record: snapshot.data!);
          }
          final loading = snapshot.connectionState != ConnectionState.done;
          return AppModalSheet(
            title: 'Depósito',
            icon: Icons.recycling_outlined,
            footer: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(sheetContext),
                child: const Text('Cerrar'),
              ),
            ),
            child: loading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                    child: LinearProgressIndicator(
                      semanticsLabel: 'Consultando depósito',
                    ),
                  )
                : Text(
                    snapshot.hasError
                        ? accountError(snapshot.error!)
                        : 'Este depósito ya no está disponible.',
                  ),
          );
        },
      ),
    );
    if (!mounted || note == null) return;
    final outcome = await _account.noteOrQueue(id, note, offline: _isOffline);
    if (!mounted) return;
    if (outcome == SyncWriteOutcome.synced) {
      AppToast.success(context, 'Nota guardada');
    } else if (outcome == SyncWriteOutcome.queued) {
      AppToast.info(
        context,
        'Nota guardada. Se sincronizará cuando recuperes Internet.',
      );
    }
  }

  Future<void> _confirmAndSignOut() async {
    if (_signingOut || _account.working) return;
    final description = _account.outbox.isNotEmpty
        ? 'Tienes ${_account.outbox.length} envío(s) pendiente(s) por sincronizar. '
              'Se conservarán en este dispositivo, pero necesitarás Internet para volver a ingresar y enviarlos.'
        : _isOffline
        ? 'Estás sin conexión a Internet. Si cierras sesión ahora, no podrás volver a ingresar hasta recuperar conexión.'
        : 'Saldrás de tu cuenta institucional en este dispositivo. '
              'Necesitarás conexión a Internet para volver a iniciar sesión.';
    final confirmed = await _confirm(
      '¿Cerrar sesión?',
      description,
      'Cerrar sesión',
      icon: Icons.logout,
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    await _signOut();
  }

  Future<void> _signOut() async {
    if (_signingOut || _account.working) return;
    setState(() => _signingOut = true);
    try {
      await widget.onSignOut();
    } catch (error) {
      if (mounted) AppToast.error(context, accountError(error));
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final account = context.watch<ConnectedAccountViewModel>();
    final offline =
        context.watch<ConnectionViewModel>().state == InternetState.offline;
    final title = AppShell.destinations[_tab].label;
    final available = account.profile?['points'] as int? ?? 0;
    final canActOnline =
        !offline &&
        !account.loading &&
        !account.working &&
        !_scanning &&
        !_signingOut;
    final canScan = !account.working && !_scanning && !_signingOut;
    final canLocate = !account.working && !_scanning && !_signingOut;

    final body = [
      if (offline)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: palette.notice,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: palette.brand.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const IconBadge(icon: Icons.wifi_off_rounded, size: 38),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Estás sin conexión',
                          style: TextStyle(
                            color: palette.onNotice,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Puedes seguir registrando tus reciclajes. Los datos se sincronizarán automáticamente cuando recuperes Internet.',
                          style: TextStyle(
                            color: palette.onNotice.withValues(alpha: 0.85),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      if (account.loading || account.working || account.syncing || _scanning)
        const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.md),
          child: LinearProgressIndicator(semanticsLabel: 'Cargando'),
        ),
      if (account.outbox.isNotEmpty && (_tab == 0 || _tab == 1))
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: _OutboxBanner(
            items: account.outbox,
            offline: offline,
            syncing: account.syncing,
            onSync: () => _syncNow(),
            onRetry: account.retryOutboxItem,
            onDismiss: account.dismissOutboxItem,
          ),
        ),
      if (!offline)
        if (account.errorForTab(_tab) case final error?)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Semantics(
              liveRegion: true,
              child: StateMessage(
                icon: Icons.error_outline,
                title: 'No se pudo actualizar',
                message: error,
                actionLabel: 'Reintentar',
                onAction: canActOnline ? () => _syncNow() : null,
              ),
            ),
          ),
      if (account.profile != null)
        ...switch (_tab) {
          0 => _home(account, available, canScan),
          1 => _recycling(account, canScan),
          2 => _map(account, canScan, canLocate, offline),
          3 => _rewards(account, available, canActOnline),
          _ => _profile(account, offline),
        }
      else if (offline && !account.loading)
        StateMessage(
          icon: Icons.qr_code_scanner_rounded,
          title: 'Sin conexión por ahora',
          message: 'Puedes escanear los códigos QR ahora mismo. Se guardarán en tu dispositivo y se sincronizarán cuando recuperes Internet.',
          actionLabel: 'Escanear QR del tacho',
          onAction: canScan ? _scan : null,
        ),
    ];
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: Scaffold(
        body: AppPage(
          title: title,
          simulated: false,
          actions: [
            if (_tab == 4 || account.profile == null)
              IconButton(
                tooltip: 'Cerrar sesión',
                onPressed: account.working || _signingOut
                    ? null
                    : _confirmAndSignOut,
                icon: const WebIcon(Icons.logout),
              ),
            IconButton(
              tooltip: 'Actualizar',
              onPressed: canActOnline ? () => _syncNow() : null,
              icon: const WebIcon(Icons.refresh),
            ),
          ],
          bottomAction: _tab == 1
              ? FilledButton.icon(
                  onPressed: canScan && !account.isOnCooldown ? _scan : null,
                  icon: WebIcon(
                    account.isOnCooldown
                        ? Icons.timer_outlined
                        : Icons.qr_code_scanner,
                  ),
                  label: Text(
                    account.isOnCooldown
                        ? 'Disponible en ${account.cooldownRemainingSeconds} s'
                        : 'Escanear QR del tacho',
                  ),
                )
              : null,
          children: body,
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border(top: BorderSide(color: palette.border)),
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            destinations: AppShell.destinations,
            onDestinationSelected: _scanning || account.working
                ? null
                : (index) => setState(() => _tab = index),
          ),
        ),
      ),
    );
  }

  List<Widget> _home(
    ConnectedAccountViewModel account,
    int available,
    bool canScan,
  ) {
    final palette = AppPalette.of(context);
    final profile = account.profile!;
    final name = (profile['full_name'] as String?)?.trim();
    final displayName = (name == null || name.isEmpty) ? 'estudiante' : name;
    final earned = profile['lifetime_points'] as int? ?? 0;
    final streak = profile['streak_days'] as int? ?? 0;
    final level = EcoLevel.values.lastWhere(
      (level) => level.threshold <= earned,
      orElse: () => EcoLevel.seed,
    );
    final next = EcoLevel.values
        .where((value) => value.threshold > level.threshold)
        .firstOrNull;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Q'UPA WASI UNP",
                  style: TextStyle(
                    color: palette.brand,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Hola, $displayName',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          UserAvatar(alias: displayName, onTap: () => setState(() => _tab = 4)),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      PointsSummaryCard(
        simulated: false,
        points: available,
        levelName: level.label,
        progress: next == null
            ? 1
            : (earned - level.threshold) / (next.threshold - level.threshold),
        nextLevelText: next == null
            ? 'Nivel máximo'
            : '${next.threshold - earned} EcoPuntos para ${next.label}',
        onRegister: () {
          setState(() => _tab = 1);
          if (canScan) unawaited(_scan());
        },
      ),
      const SizedBox(height: AppSpacing.md),
      Row(
        children: [
          Expanded(
            child: _MetricTile(
              icon: Icons.eco_outlined,
              value: '$earned',
              label: 'Acumulados',
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _MetricTile(
              icon: Icons.local_fire_department_outlined,
              value: streak == 1 ? '1 día' : '$streak días',
              label: 'Racha actual',
            ),
          ),
        ],
      ),
      const SectionHeader(title: 'Actividad reciente'),
      if (account.activity.isEmpty &&
          !account.loading &&
          !account.sectionErrors.containsKey(AccountSection.activity))
        StateMessage(
          icon: Icons.history,
          title: 'Aún no tienes movimientos.',
          actionLabel: 'Escanear QR',
          onAction: canScan ? _scan : null,
        )
      else if (account.activity.isNotEmpty)
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            children: [
              for (final (index, row) in account.activity.take(5).indexed) ...[
                if (index > 0) const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: IconBadge(
                    icon: row['type'] == 'recycle'
                        ? Icons.recycling_outlined
                        : Icons.card_giftcard_outlined,
                    size: 40,
                  ),
                  title: Text(_activityTitle(row)),
                  trailing: Text(
                    '${row['points']} pts',
                    style: TextStyle(
                      color: palette.brand,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
    ];
  }

  List<Widget> _recycling(ConnectedAccountViewModel account, bool canScan) {
    final palette = AppPalette.of(context);
    final records = account.activity.where((row) => row['type'] == 'recycle');
    return [
      if (account.isOnCooldown)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: palette.notice,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: palette.brand.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const IconBadge(icon: Icons.timer_outlined, size: 38),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Espera ${account.cooldownRemainingSeconds} s para registrar otro reciclaje.',
                      style: TextStyle(
                        color: palette.onNotice,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      const SectionHeader(title: 'Mis depósitos'),
      if (records.isEmpty &&
          !account.loading &&
          !account.sectionErrors.containsKey(AccountSection.activity))
        StateMessage(
          icon: Icons.recycling,
          title: 'Aún no hay depósitos en esta página del historial.',
          actionLabel: 'Escanear QR del tacho',
          onAction: canScan ? _scan : null,
        ),
      for (final record in records)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: AppCard(
            onTap: canScan ? () => _edit(record['id'] as String) : null,
            child: Row(
              children: [
                const IconBadge(icon: Icons.recycling),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _activityTitle(record),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _items(record['items']),
                        style: TextStyle(
                          color: palette.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Ver depósito y editar nota',
                  onPressed: canScan
                      ? () => _edit(record['id'] as String)
                      : null,
                  icon: const WebIcon(Icons.edit_note),
                ),
              ],
            ),
          ),
        ),
      if (account.moreActivity && !_isOffline) ...[
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          onPressed: canScan
              ? () => account.nextPage(redemptionsOnly: false)
              : null,
          child: const Text('Cargar más actividad'),
        ),
      ],
    ];
  }

  List<Widget> _map(
    ConnectedAccountViewModel account,
    bool canScan,
    bool canLocate,
    bool offline,
  ) {
    final palette = AppPalette.of(context);
    final points = account.points;
    final mapped = points
        .where((point) => point['lat'] is num && point['lng'] is num)
        .toList();
    LatLng coords(AccountRow point) => LatLng(
      (point['lat'] as num).toDouble(),
      (point['lng'] as num).toDouble(),
    );
    final nearest = account.nearest;
    final center =
        mapped.where((point) => point['id'] == nearest?.point.id).firstOrNull ??
        mapped.firstOrNull;
    return [
      if (center != null) ...[
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            border: Border.all(color: palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: 250,
            child: Stack(
              children: [
                FlutterMap(
                  key: ValueKey(center['id']),
                  options: MapOptions(
                    initialCenter: coords(center),
                    initialZoom: 16,
                  ),
                  children: [
                    if (!offline)
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'pe.edu.unp.qupawasi',
                      ),
                    MarkerLayer(
                      markers: [
                        for (final point in mapped)
                          Marker(
                            point: coords(point),
                            child: Tooltip(
                              message: point['name'] as String,
                              child: WebIcon(
                                Icons.location_on,
                                size: 32,
                                color: AppPalette.light.brandStrong,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (!offline)
                      const RichAttributionWidget(
                        attributions: [
                          TextSourceAttribution('OpenStreetMap contributors'),
                        ],
                      ),
                  ],
                ),
                if (offline) const OfflineMapNotice(),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      OutlinedButton.icon(
        onPressed: canLocate && mapped.isNotEmpty ? _locateNearest : null,
        icon: const WebIcon(Icons.my_location),
        label: const Text('Buscar el tacho más cercano'),
      ),
      if (nearest != null && center?['id'] == nearest.point.id) ...[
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
                  '${nearest.point.name} · ${formatDistanceMeters(nearest.meters)}',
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
      const SectionHeader(title: 'Tachos de reciclaje'),
      if (points.isEmpty)
        const StateMessage(
          icon: Icons.map_outlined,
          title: 'No hay tachos disponibles.',
        ),
      for (final point in points)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: AppCard(
            child: Row(
              children: [
                const IconBadge(icon: Icons.place_outlined),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        point['name'] as String,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if ([point['hours'], point['note']]
                          .whereType<String>()
                          .where((s) => s.isNotEmpty)
                          .isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            [point['hours'], point['note']]
                                .whereType<String>()
                                .where((s) => s.isNotEmpty)
                                .join(' · '),
                            style: TextStyle(
                              color: palette.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Escanear en ${point['name']}',
                  onPressed: canScan
                      ? () => _scan(
                          pointId: point['id'] as String,
                          pointName: point['name'] as String?,
                        )
                      : null,
                  icon: const WebIcon(Icons.qr_code_scanner),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _rewards(
    ConnectedAccountViewModel account,
    int available,
    bool canAct,
  ) {
    final palette = AppPalette.of(context);
    return [
      BrandSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                WebIcon(
                  Icons.account_balance_wallet_outlined,
                  color: palette.accent,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  'Tu saldo',
                  style: TextStyle(
                    color: palette.onBrandStrong.withValues(alpha: 0.88),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '$available EcoPuntos disponibles',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: palette.onBrandStrong),
            ),
          ],
        ),
      ),
      if (account.pendingReward case final pending?) ...[
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Row(
            children: [
              const IconBadge(icon: Icons.replay_rounded, size: 40),
              const SizedBox(width: AppSpacing.md),
              const Expanded(
                child: Text(
                  'Hay un canje pendiente de confirmar',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: canAct ? () => _redeem(pending.rewardId) : null,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      ],
      const SectionHeader(title: 'Recompensas'),
      if (account.rewards.isNotEmpty) ...[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: ChoiceChip(
                  label: const Text('Todas'),
                  selected: _rewardCategory == null,
                  onSelected: (_) => setState(() => _rewardCategory = null),
                ),
              ),
              for (final category in {
                for (final reward in account.rewards)
                  reward['category_id'] as String:
                      (reward['categories'] as Map?)?['name'] as String? ??
                      'Otros',
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: ChoiceChip(
                    label: Text(category.value),
                    selected: _rewardCategory == category.key,
                    onSelected: (_) =>
                        setState(() => _rewardCategory = category.key),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (account.rewards.isEmpty)
        const StateMessage(
          icon: Icons.card_giftcard_outlined,
          title: 'No hay premios disponibles.',
        ),
      for (final reward in account.rewards.where(
        (row) =>
            _rewardCategory == null || row['category_id'] == _rewardCategory,
      )) ...[
        Builder(
          builder: (context) {
            final cost = reward['cost'] as int;
            final soldOut = reward['stock'] == 0;
            final affordable = available >= cost && !soldOut;
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        const IconBadge(
                          icon: Icons.card_giftcard_outlined,
                          size: 44,
                        ),
                        StatusPill(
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
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      reward['title'] as String,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (reward['detail'] case final String description
                        when description.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        description,
                        style: TextStyle(
                          color: palette.textMuted,
                          fontSize: 14,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      '$cost EcoPuntos',
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                        color: palette.brand,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton(
                      onPressed:
                          canAct &&
                              account.pendingReward == null &&
                              !soldOut &&
                              available >= cost
                          ? () =>
                                _redeem(reward['id'] as String, reward: reward)
                          : null,
                      child: Text(soldOut ? 'Agotado' : 'Canjear'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
      const SectionHeader(title: 'Mis canjes'),
      if (account.redemptions.isEmpty)
        const StateMessage(
          icon: Icons.receipt_long_outlined,
          title: 'Aún no tienes canjes.',
        ),
      for (final row in account.redemptions)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        row['reward_title'] as String,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    StatusPill(
                      label: row['canceled_at'] != null
                          ? 'Cancelado'
                          : row['fulfilled'] == true
                          ? 'Entregado'
                          : 'Activo',
                      icon: row['canceled_at'] != null
                          ? Icons.block_rounded
                          : Icons.check_rounded,
                      highlighted:
                          row['canceled_at'] == null &&
                          row['fulfilled'] != true,
                    ),
                  ],
                ),
                if (row['canceled_at'] == null && row['fulfilled'] != true) ...[
                  const SizedBox(height: AppSpacing.sm),
                  SelectableText(
                    'Código ${row['code']}',
                    style: TextStyle(
                      color: palette.brand,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (row['stock_reserved'] != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton(
                      onPressed: canAct
                          ? () async {
                              if (await _confirm(
                                    'Cancelar canje',
                                    'Los EcoPuntos se devolverán a tu saldo.',
                                    'Cancelar canje',
                                    destructive: true,
                                  ) &&
                                  mounted) {
                                if (await _account.cancel(
                                      row['id'] as String,
                                    ) &&
                                    mounted) {
                                  AppToast.success(context, 'Canje cancelado');
                                }
                              }
                            }
                          : null,
                      child: const Text('Cancelar canje'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      if (account.moreRedemptions && canAct) ...[
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton(
          onPressed: () => account.nextPage(redemptionsOnly: true),
          child: const Text('Cargar más canjes'),
        ),
      ],
    ];
  }

  List<Widget> _profile(ConnectedAccountViewModel account, bool offline) {
    final palette = AppPalette.of(context);
    final profile = account.profile!;
    final name = (profile['full_name'] as String?)?.trim();
    final displayName = (name == null || name.isEmpty) ? 'Mi cuenta' : name;
    final earned = profile['lifetime_points'] as int? ?? 0;
    final streak = profile['streak_days'] as int? ?? 0;
    final faculty = profile['faculty'] as String?;
    final school = profile['school'] as String?;
    return [
      BrandSurface(
        child: Row(
          children: [
            UserAvatar(alias: displayName, radius: 28, inverted: true),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    style: TextStyle(
                      color: palette.onBrandStrong,
                      fontFamily: 'Outfit',
                      fontWeight: FontWeight.w600,
                      fontSize: 22,
                    ),
                  ),
                  if (faculty != null && faculty.isNotEmpty)
                    Text(
                      faculty,
                      style: TextStyle(
                        color: palette.onBrandStrong.withValues(alpha: 0.88),
                        fontSize: 13,
                      ),
                    ),
                  if (school != null && school.isNotEmpty)
                    Text(
                      school,
                      style: TextStyle(
                        color: palette.onBrandStrong.withValues(alpha: 0.78),
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Row(
        children: [
          Expanded(
            child: _MetricTile(
              icon: Icons.eco_outlined,
              value: '$earned',
              label: 'EcoPuntos acumulados',
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _MetricTile(
              icon: Icons.local_fire_department_outlined,
              value: streak == 1 ? '1 día' : '$streak días',
              label: 'Racha de reciclaje',
            ),
          ),
        ],
      ),
      if (profile['role'] == 'admin') ...[
        const SectionHeader(title: 'Administración'),
        AppCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            enabled: !offline,
            leading: const IconBadge(
              icon: Icons.admin_panel_settings_outlined,
              size: 40,
            ),
            title: const Text('Administrar tachos y recompensas'),
            subtitle: offline
                ? const Text('Requiere conexión a internet')
                : null,
            trailing: const WebIcon(Icons.chevron_right),
            onTap: offline
                ? null
                : () async {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        settings: const RouteSettings(name: '/admin'),
                        builder: (_) => ConnectedCatalogView(
                          repository: context.read<RemoteCatalogRepository>(),
                        ),
                      ),
                    );
                    if (mounted) await account.refresh();
                  },
          ),
        ),
      ],
      const SectionHeader(title: 'Apariencia'),
      AppCard(
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final preference in ThemePreference.values)
              ChoiceChip(
                label: Text(switch (preference) {
                  ThemePreference.system => 'Sistema',
                  ThemePreference.light => 'Claro',
                  ThemePreference.dark => 'Oscuro',
                }),
                selected: widget.settings.themePreference == preference,
                onSelected: (_) =>
                    unawaited(widget.settings.setTheme(preference)),
              ),
          ],
        ),
      ),
    ];
  }
}

class _OutboxBanner extends StatelessWidget {
  const _OutboxBanner({
    required this.items,
    required this.offline,
    required this.syncing,
    required this.onSync,
    required this.onRetry,
    required this.onDismiss,
  });

  final List<OutboxItem> items;
  final bool offline;
  final bool syncing;
  final VoidCallback onSync;
  final Future<void> Function(String id) onRetry;
  final Future<void> Function(String id) onDismiss;

  String _itemTitle(OutboxItem item) => switch (item.kind) {
    OutboxKind.claimCapture =>
      'Depósito QR · ${item.payload['pointName'] ?? 'Tacho UNP'}',
    OutboxKind.updateNote => 'Actualización de nota',
    OutboxKind.redeemReward =>
      'Canje · ${item.payload['title'] ?? 'Recompensa'}',
    OutboxKind.cancelRedemption => 'Cancelación de canje',
  };

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final pendingCount = items
        .where((i) => i.status == OutboxStatus.pending)
        .length;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconBadge(icon: Icons.cloud_upload_outlined, size: 40),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pendingCount > 0
                          ? '$pendingCount pendiente(s) por enviar'
                          : 'Envíos por revisar',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      offline
                          ? 'Guardado en tu dispositivo. Se sincronizará cuando recuperes Internet.'
                          : 'Listo para sincronizar con tu cuenta.',
                      style: TextStyle(color: palette.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final item in items) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _itemTitle(item),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      StatusPill(
                        label: item.status == OutboxStatus.failed
                            ? 'Revisar'
                            : 'En cola',
                        highlighted: item.status == OutboxStatus.pending,
                      ),
                    ],
                  ),
                  if (item.errorMessage case final msg?) ...[
                    const SizedBox(height: 4),
                    Text(
                      msg,
                      style: TextStyle(color: scheme.error, fontSize: 13),
                    ),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        if (!offline)
                          TextButton(
                            onPressed: syncing ? null : () => onRetry(item.id),
                            child: const Text('Reintentar'),
                          ),
                        TextButton(
                          onPressed: syncing ? null : () => onDismiss(item.id),
                          child: const Text('Descartar'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (!offline && pendingCount > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: syncing ? null : onSync,
              icon: const WebIcon(Icons.refresh),
              label: Text(syncing ? 'Sincronizando…' : 'Sincronizar ahora'),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon, size: 38),
          const SizedBox(height: AppSpacing.sm + 4),
          Text(value, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: palette.textMuted, fontSize: 13)),
        ],
      ),
    );
  }
}

String _items(Object? value) => formatRecycledItems(value);

String _activityTitle(AccountRow row) =>
    (row['point_name'] ??
            row['label'] ??
            row['reward_title'] ??
            'Movimiento de EcoPuntos')
        as String;

class _RecordNoteSheet extends StatefulWidget {
  const _RecordNoteSheet({required this.record});
  final AccountRow record;

  @override
  State<_RecordNoteSheet> createState() => _RecordNoteSheetState();
}

class _RecordNoteSheetState extends State<_RecordNoteSheet> {
  late final _controller = TextEditingController(
    text: widget.record['note'] as String? ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return AppModalSheet(
      title: _activityTitle(widget.record),
      subtitle: MaterialLocalizations.of(context).formatShortDate(
        DateTime.parse(widget.record['created_at'] as String).toLocal(),
      ),
      icon: Icons.edit_note,
      footer: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Volver'),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 2,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _controller.text),
              child: const Text('Guardar nota'),
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _items(widget.record['items']),
                    style: TextStyle(color: palette.textMuted),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                StatusPill(
                  label: '${widget.record['points']} EcoPuntos',
                  icon: Icons.eco_outlined,
                  highlighted: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _controller,
            maxLength: 200,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Nota del depósito'),
          ),
        ],
      ),
    );
  }
}
