import 'package:flutter/widgets.dart';

import 'app/app.dart';
import 'app/dependencies.dart';
import 'app/app_startup.dart';
import 'presentation/settings/app_settings_view_model.dart';
import 'presentation/account/connected_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AppStartup(load: _loadApp));
}

Future<Widget> _loadApp() async {
  if (const bool.fromEnvironment('SUPABASE_TRANSACTIONS')) {
    return ConnectedApp.configured();
  }
  final dependencies = await AppDependencies.create();
  // Se leen las preferencias antes del primer frame (con límite de tiempo)
  // para abrir directamente bienvenida o inicio.
  final settings = AppSettingsViewModel(dependencies.preferencesRepository);
  await settings.load();
  return QupaWasiApp(dependencies: dependencies, settings: settings);
}
