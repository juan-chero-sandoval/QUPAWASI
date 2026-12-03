import 'package:flutter/material.dart';

import '../theme/app_palette.dart';
import '../theme/app_theme.dart';
import 'connection_status_chip.dart';

/// Estructura común de pantalla: encabezado con estado de conexión y
/// contenido con scroll dentro de SafeArea. Sin alturas fijas para texto
/// ampliado.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    required this.children,
    this.actions,
    this.showBack = false,
    this.floatingActionButton,
    this.bottomAction,
    this.simulated = true,
  });

  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  /// Muestra botón volver aunque la pantalla sea raíz de una pestaña.
  final bool showBack;
  final Widget? floatingActionButton;

  /// Acción principal fija abajo: siempre visible, sin tener que desplazarse
  /// (también en pantallas pequeñas o con texto ampliado).
  final Widget? bottomAction;
  final bool simulated;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight:
            64 * (MediaQuery.textScalerOf(context).scale(22) / 22).clamp(1, 2),
        title: Text(
          title,
          maxLines: 2,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        actions: [
          ...?actions,
          if (simulated) const ConnectionStatusChip(),
          const SizedBox(width: AppSpacing.screen - AppSpacing.xs),
        ],
        automaticallyImplyLeading: showBack,
      ),
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomAction == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: AppPalette.of(context).surface,
                border: Border(
                  top: BorderSide(color: AppPalette.of(context).border),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSpacing.contentWidth,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screen,
                        AppSpacing.sm + 4,
                        AppSpacing.screen,
                        AppSpacing.md,
                      ),
                      // Ancho completo: el botón principal no se encoge al centro.
                      child: SizedBox(
                        width: double.infinity,
                        child: bottomAction,
                      ),
                    ),
                  ),
                ),
              ),
            ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.contentWidth,
            ),
            child: ListView(
              // Clave por título: cada pantalla conserva solo su propio scroll.
              key: PageStorageKey<String>('page-$title'),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.sm,
                AppSpacing.screen,
                AppSpacing.xl,
              ),
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
