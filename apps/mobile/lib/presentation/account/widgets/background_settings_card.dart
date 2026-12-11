import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_card.dart';
import '../../../domain/entities/background_sync_status.dart';
import '../../recycling/record_format.dart';
import '../background_sync_view_model.dart';

/// Sección de Perfil para controlar servicios en segundo plano y visualizar la
/// última sincronización automática (`RF-BG-08`, `RF-BG-09`, `RNF-BG-16`).
class BackgroundSettingsCard extends StatelessWidget {
  const BackgroundSettingsCard({super.key, required this.viewModel});

  final BackgroundSyncViewModel viewModel;

  String _statusSummary(BuildContext context, BackgroundSyncStatus status) {
    final lastRun = status.lastRunAt;
    if (lastRun == null) {
      return 'Aún sin ejecuciones en segundo plano.';
    }
    final formatted = RecordFormat.dateTime(context, lastRun);
    final outcomeLabel = switch (status.lastOutcome) {
      BackgroundRunOutcome.ok => 'Sincronizado',
      BackgroundRunOutcome.partial => 'Pendiente de reintento',
      BackgroundRunOutcome.failed => 'Requiere revisión',
      BackgroundRunOutcome.reauthRequired => 'Sesión por renovar',
      null => 'Completado',
    };
    return 'Última sincronización: $formatted · $outcomeLabel';
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    final prefs = viewModel.preferences;
    final status = viewModel.status;

    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Text(
              _statusSummary(context, status),
              style: TextStyle(color: palette.textMuted, fontSize: 13),
            ),
          ),
          if (status.needsReauth)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.sm + 2),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Tu sesión en segundo plano venció. Cierra sesión y vuelve a ingresar para reanudar.',
                  style: TextStyle(
                    color: scheme.onErrorContainer,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          SwitchListTile(
            title: const Text('Sincronización en segundo plano'),
            subtitle: const Text(
              'Envía reciclajes y canjes pendientes cuando recuperes Internet.',
            ),
            value: prefs.bgSyncEnabled,
            onChanged: viewModel.busy
                ? null
                : (value) => unawaited(viewModel.setBgSyncEnabled(value)),
          ),
          const Divider(indent: 16, endIndent: 16),
          SwitchListTile(
            title: const Text('Avisos de sincronización'),
            subtitle: const Text(
              'Muestra una notificación cuando tus envíos pendientes se acrediten.',
            ),
            value: prefs.syncNotificationsEnabled,
            onChanged: viewModel.busy
                ? null
                : (value) =>
                      unawaited(viewModel.setSyncNotificationsEnabled(value)),
          ),
          const Divider(indent: 16, endIndent: 16),
          SwitchListTile(
            title: const Text('Recordatorio diario de racha'),
            subtitle: const Text(
              'Un aviso si aún no reciclas hoy y tienes una racha activa.',
            ),
            value: prefs.streakReminderEnabled,
            onChanged: viewModel.busy
                ? null
                : (value) =>
                      unawaited(viewModel.setStreakReminderEnabled(value)),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Horario en este dispositivo',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  key: ValueKey('start-${prefs.streakStartHour}'),
                  initialValue: prefs.streakStartHour,
                  decoration: const InputDecoration(labelText: 'Desde'),
                  items: [
                    for (var hour = 8; hour <= 20; hour++)
                      DropdownMenuItem(
                        value: hour,
                        child: Text('${hour.toString().padLeft(2, '0')}:00'),
                      ),
                  ],
                  onChanged: viewModel.busy
                      ? null
                      : (hour) {
                          if (hour != null) {
                            unawaited(
                              viewModel.setStreakWindow(
                                hour,
                                prefs.streakEndHour < hour
                                    ? hour
                                    : prefs.streakEndHour,
                              ),
                            );
                          }
                        },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  key: ValueKey(
                    'end-${prefs.streakStartHour}-${prefs.streakEndHour}',
                  ),
                  initialValue: prefs.streakEndHour,
                  decoration: const InputDecoration(labelText: 'Hasta'),
                  items: [
                    for (var hour = prefs.streakStartHour; hour <= 20; hour++)
                      DropdownMenuItem(
                        value: hour,
                        child: Text('${hour.toString().padLeft(2, '0')}:59'),
                      ),
                  ],
                  onChanged: viewModel.busy
                      ? null
                      : (hour) {
                          if (hour != null) {
                            unawaited(
                              viewModel.setStreakWindow(
                                prefs.streakStartHour,
                                hour,
                              ),
                            );
                          }
                        },
                ),
                const SizedBox(height: 8),
                const Text(
                  'Hora local aproximada. Android puede retrasar el aviso para ahorrar batería. Sin avisos entre las 21:00 y las 08:00.',
                ),
              ],
            ),
          ),
          if (viewModel.notice case final message?)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(
                    color: palette.brand,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
