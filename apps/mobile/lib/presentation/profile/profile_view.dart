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
import '../../domain/entities/app_preferences.dart';
import '../../domain/entities/recycling_statistics.dart';
import '../common/local_state.dart';
import '../common/user_avatar.dart';
import '../home/home_view.dart';
import '../home/overview_view_model.dart';
import '../settings/app_settings_view_model.dart';
import 'alias_dialog.dart';
import 'supabase_connection_tile.dart';

class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  /// Level descriptions; current progress comes from the domain policy.
  static const List<({String name, int points, IconData icon})> levels = [
    (name: 'Semilla', points: 0, icon: Icons.grass),
    (name: 'Brote', points: 200, icon: Icons.eco_outlined),
    (name: 'Árbol joven', points: 500, icon: Icons.park_outlined),
    (name: 'Guardián del bosque', points: 1000, icon: Icons.forest_outlined),
  ];

  Future<void> _changeAdminMode(BuildContext context, bool enabled) async {
    final settings = context.read<AppSettingsViewModel>();
    final saved = await settings.setAdminMode(enabled);
    if (!context.mounted) return;
    if (saved) {
      AppToast.info(
        context,
        enabled
            ? 'Modo administrador activado'
            : 'Modo administrador desactivado',
      );
    } else if (settings.errorMessage != null) {
      AppToast.error(context, settings.errorMessage!);
    }
  }

  Future<void> _changeTheme(BuildContext context, ThemePreference mode) async {
    final settings = context.read<AppSettingsViewModel>();
    final saved = await settings.setTheme(mode);
    if (!saved && context.mounted && settings.errorMessage != null) {
      AppToast.error(context, settings.errorMessage!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final settings = context.watch<AppSettingsViewModel>();
    final overview = context.watch<OverviewViewModel>();
    final supabase = context.read<AppDependencies>().supabase;
    final currentLevelLabel = overview.data?.level.label;
    return AppPage(
      title: 'Mi perfil',
      children: [
        _ProfileHeader(
          alias: settings.alias,
          level: currentLevelLabel ?? 'Cargando',
          progress: overview.data?.levelProgress,
          onEdit: () => showAliasDialog(context),
        ),
        const SizedBox(height: AppSpacing.md),
        LocalState(
          vm: overview,
          builder: (stats) => Row(
            children: [
              Expanded(
                child: _StatTile(
                  icon: Icons.local_fire_department_outlined,
                  value: stats.streakDays == 1
                      ? '1 día'
                      : '${stats.streakDays} días',
                  label: 'Racha de reciclaje',
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _StatTile(
                  icon: Icons.emoji_events_outlined,
                  value: '${stats.badges.length}/6',
                  label: 'Insignias logradas',
                ),
              ),
            ],
          ),
        ),
        const SectionHeader(title: 'Apariencia'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mode in ThemePreference.values)
                    ChoiceChip(
                      label: Text(switch (mode) {
                        ThemePreference.system => 'Sistema',
                        ThemePreference.light => 'Claro',
                        ThemePreference.dark => 'Oscuro',
                      }),
                      selected: settings.themePreference == mode,
                      onSelected: settings.isSaving
                          ? null
                          : (_) => _changeTheme(context, mode),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SectionHeader(title: 'Administración'),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile(
                secondary: const WebIcon(Icons.admin_panel_settings_outlined),
                title: const Text('Modo administrador'),
                value: settings.adminMode,
                onChanged: settings.isSaving
                    ? null
                    : (enabled) => _changeAdminMode(context, enabled),
              ),
              if (settings.adminMode) ...[
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const WebIcon(Icons.location_on_outlined),
                  title: const Text('Tachos'),
                  trailing: const WebIcon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.adminPoints),
                ),
                const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: const WebIcon(Icons.card_giftcard_outlined),
                  title: const Text('Recompensas'),
                  trailing: const WebIcon(Icons.chevron_right),
                  onTap: () => context.push(AppRoutes.adminRewards),
                ),
              ],
            ],
          ),
        ),
        const SectionHeader(title: 'Niveles'),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            children: [
              for (final (index, level) in levels.indexed) ...[
                if (index > 0) const Divider(indent: 16, endIndent: 16),
                ListTile(
                  leading: IconBadge(icon: level.icon, size: 40),
                  title: Text(
                    level.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: currentLevelLabel == level.name
                      ? Text(
                          'Nivel actual',
                          style: TextStyle(
                            color: palette.brand,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        )
                      : null,
                  trailing: Text(
                    '${level.points} pts',
                    style: TextStyle(
                      color: currentLevelLabel == level.name
                          ? palette.brand
                          : palette.textMuted,
                      fontWeight: currentLevelLabel == level.name
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SectionHeader(title: 'Insignias'),
        LocalState(
          vm: overview,
          builder: (stats) => LayoutBuilder(
            builder: (context, constraints) {
              final columns =
                  constraints.maxWidth >= 320 &&
                      MediaQuery.textScalerOf(context).scale(16) <= 21
                  ? 2
                  : 1;
              final width =
                  (constraints.maxWidth - 12 * (columns - 1)) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final badge in EcoBadge.values)
                    Builder(
                      builder: (context) {
                        final achieved = stats.badges.contains(badge);
                        return SizedBox(
                          width: width,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 168),
                            child: AppCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  IconBadge(
                                    icon: achieved
                                        ? Icons.verified_outlined
                                        : Icons.lock_outline,
                                    size: 40,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    badgeLabel(badge),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  StatusPill(
                                    label: achieved ? 'Lograda' : 'Pendiente',
                                    highlighted: achieved,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          ),
        ),
        const SectionHeader(title: 'Historial'),
        const RecentActivity(),
        const SectionHeader(title: 'Más'),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const WebIcon(Icons.leaderboard_outlined),
                title: const Text('Ranking'),
                trailing: const WebIcon(Icons.chevron_right),
                onTap: () => context.push(AppRoutes.ranking),
              ),
              if (supabase != null) ...[
                const Divider(indent: 16, endIndent: 16),
                SupabaseConnectionTile(
                  checkConnection: supabase.checkConnection,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.alias,
    required this.level,
    required this.progress,
    required this.onEdit,
  });

  final String alias;
  final String level;
  final double? progress;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final onCard = palette.onBrandStrong;
    return BrandSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(alias: alias, radius: 28, inverted: true),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alias,
                      style: TextStyle(
                        color: onCard,
                        fontFamily: 'Outfit',
                        fontWeight: FontWeight.w600,
                        fontSize: 24,
                      ),
                    ),
                    Text(
                      'Nivel $level',
                      style: TextStyle(color: onCard.withValues(alpha: 0.85)),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Editar alias',
                onPressed: onEdit,
                color: onCard,
                icon: const WebIcon(Icons.edit_outlined),
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress!.clamp(0, 1),
                minHeight: 6,
                color: palette.accent,
                backgroundColor: onCard.withValues(alpha: 0.2),
                semanticsLabel: 'Progreso de nivel',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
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
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: palette.textMuted, fontSize: 13)),
        ],
      ),
    );
  }
}

String badgeLabel(EcoBadge badge) => switch (badge) {
  EcoBadge.firstRecord => 'Primer registro',
  EcoBadge.fiveDayStreak => 'Cinco días consecutivos',
  EcoBadge.twentyFivePet => '25 botellas PET',
  EcoBadge.explorer => 'Tres puntos distintos',
  EcoBadge.firstRedemption => 'Primer canje activo',
  EcoBadge.thirtyDayStreak => '30 días consecutivos',
};
