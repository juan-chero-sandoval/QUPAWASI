import '../../core/widgets/web_icon.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_palette.dart';

/// Barra inferior con cinco destinos; cada pestaña conserva su propia pila.
///
/// Back de Android: primero vuelve dentro de la pestaña; en la raíz de una
/// pestaña distinta de Inicio regresa a Inicio; en Inicio cierra la app.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const List<NavigationDestination> destinations = [
    NavigationDestination(
      icon: WebIcon(Icons.home_outlined),
      selectedIcon: WebIcon(Icons.home),
      label: 'Inicio',
    ),
    NavigationDestination(
      icon: WebIcon(Icons.recycling_outlined),
      selectedIcon: WebIcon(Icons.recycling),
      label: 'Reciclar',
    ),
    NavigationDestination(
      icon: WebIcon(Icons.place_outlined),
      selectedIcon: WebIcon(Icons.place),
      label: 'Mapa',
    ),
    NavigationDestination(
      icon: WebIcon(Icons.card_giftcard_outlined),
      selectedIcon: WebIcon(Icons.card_giftcard),
      label: 'Premios',
    ),
    NavigationDestination(
      icon: WebIcon(Icons.person_outline),
      selectedIcon: WebIcon(Icons.person),
      label: 'Perfil',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: AppPalette.of(context).surface,
            border: Border(
              top: BorderSide(color: AppPalette.of(context).border),
            ),
          ),
          child: NavigationBar(
            selectedIndex: shell.currentIndex,
            destinations: destinations,
            // Tocar la pestaña activa vuelve a su pantalla raíz.
            onDestinationSelected: (index) => shell.goBranch(
              index,
              initialLocation: index == shell.currentIndex,
            ),
          ),
        ),
      ),
    );
  }
}
