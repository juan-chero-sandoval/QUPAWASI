import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_page.dart';
import '../../data/background/workmanager_scheduler.dart';
import '../../data/local/app_database.dart';
import '../../data/local/connected_offline_store.dart';
import '../../data/notifications/local_notifications_service.dart';
import '../../data/preferences/background_preferences_store.dart';
import '../../data/preferences/shared_preferences_repository.dart';
import '../../data/remote/supabase_account_repository.dart';
import '../../data/remote/supabase_catalog_repository.dart';
import '../../domain/entities/remote_catalog.dart';
import '../../domain/policies/institutional_account_policy.dart';
import '../../domain/services/background_work_scheduler.dart';
import '../common/connection_view_model.dart';
import '../settings/app_settings_view_model.dart';
import 'background_sync_view_model.dart';
import 'connected_account_view_model.dart';
import 'connected_pages.dart';
import 'connected_sign_in.dart';
import 'google_account_auth.dart';
import 'institutional_account_gate.dart';

class ConnectedApp extends StatefulWidget {
  const ConnectedApp._({
    required this.client,
    required this.settings,
    required this.offlineStore,
    required this.scheduler,
    required this.notifications,
    required this.backgroundPreferences,
    required this.tabRequests,
    required this.initialTab,
  });

  final SupabaseClient client;
  final AppSettingsViewModel settings;
  final ConnectedSyncStore? offlineStore;
  final BackgroundWorkScheduler scheduler;
  final LocalNotificationSink notifications;
  final BackgroundPreferencesStore backgroundPreferences;
  final StreamController<int> tabRequests;
  final int initialTab;

  static Future<Widget> configured() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        !key.startsWith('sb_publishable_')) {
      return const _ConfigurationError(
        'Faltan los datos de conexión con Supabase.',
      );
    }

    try {
      final supabase = await Supabase.initialize(
        url: url,
        publishableKey: key,
        debug: false,
        authOptions: FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          detectSessionInUriPredicate: GoogleAccountAuth.isCallback,
          localStorage: _SecureSession('qupawasi.auth.${uri.host}'),
          pkceAsyncStorage: _SecurePkce('qupawasi.pkce.${uri.host}'),
        ),
      );
      final sharedPrefs = SharedPreferencesAsync();
      final settings = AppSettingsViewModel(
        SharedPreferencesRepository(sharedPrefs),
      );
      await settings.load();
      ConnectedSyncStore? offlineStore;
      try {
        offlineStore = SqliteConnectedSyncStore(await AppDatabase.open());
      } catch (_) {
        // Si SQLite falla al abrir, la app sigue operando en línea.
      }
      final scheduler = WorkmanagerScheduler();
      await scheduler.initialize();
      final tabRequests = StreamController<int>.broadcast();
      final notifications = FlutterLocalNotificationsService();
      await notifications.initialize(
        onSelectTab: (tab) {
          if (!tabRequests.isClosed) tabRequests.add(tab);
        },
      );
      final initialTab = (await notifications.initialTargetTab()) ?? 0;
      final backgroundPreferences = BackgroundPreferencesStore(sharedPrefs);
      return ConnectedApp._(
        client: supabase.client,
        settings: settings,
        offlineStore: offlineStore,
        scheduler: scheduler,
        notifications: notifications,
        backgroundPreferences: backgroundPreferences,
        tabRequests: tabRequests,
        initialTab: initialTab,
      );
    } catch (_) {
      return const _ConfigurationError(
        'No se pudo iniciar la cuenta. Vuelve a abrir la app.',
      );
    }
  }

  @override
  State<ConnectedApp> createState() => _ConnectedAppState();
}

class _ConnectedAppState extends State<ConnectedApp> {
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    _authSub = widget.client.auth.onAuthStateChange.listen((authState) {
      if (authState.event == AuthChangeEvent.signedOut) {
        unawaited(_clearBackgroundState());
      }
    });
  }

  @override
  void dispose() {
    unawaited(_authSub?.cancel());
    unawaited(widget.tabRequests.close());
    super.dispose();
  }

  Future<void> _clearBackgroundState() async {
    try {
      await widget.scheduler.cancelAll();
    } catch (_) {}
    try {
      await widget.notifications.cancelAll();
    } catch (_) {}
    try {
      await widget.backgroundPreferences.clearSessionStatus();
    } catch (_) {}
  }

  Future<void> _signOut() async {
    await _clearBackgroundState();
    await GoogleAccountAuth.signOutNative();
    await widget.client.auth.signOut(scope: SignOutScope.local);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
    stream: widget.client.auth.onAuthStateChange,
    builder: (context, snapshot) {
      final id = widget.client.auth.currentUser?.id;
      return ListenableBuilder(
        listenable: widget.settings,
        builder: (context, _) => MaterialApp(
          key: ValueKey(id),
          title: 'Q’UPA WASI',
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: widget.settings.themeMode,
          locale: const Locale('es'),
          supportedLocales: const [Locale('es'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          home: id == null
              ? ConnectedSignIn(
                  googleSignIn: () =>
                      GoogleAccountAuth.signIn(widget.client.auth),
                  authError: snapshot.hasError
                      ? InstitutionalAccountPolicy.signInError
                      : null,
                )
              : InstitutionalAccountGate(
                  email: widget.client.auth.currentUser?.email,
                  onSignOut: _signOut,
                  builder: (context) => MultiProvider(
                    providers: [
                      Provider<RemoteCatalogRepository>(
                        create: (_) =>
                            SupabaseCatalogRepository(widget.client, id),
                      ),
                      ChangeNotifierProvider(
                        create: (_) {
                          final internet = InternetConnection();
                          return ConnectionViewModel(
                            changes: internet.onStatusChange.map(
                              (status) => status == InternetStatus.connected,
                            ),
                            check: () => internet.hasInternetAccess,
                          );
                        },
                      ),
                      ChangeNotifierProvider(
                        create: (_) {
                          final viewModel = ConnectedAccountViewModel(
                            SupabaseAccountRepository(widget.client, id),
                            offlineStore: widget.offlineStore,
                            scheduler: widget.scheduler,
                          );
                          unawaited(viewModel.refresh());
                          return viewModel;
                        },
                      ),
                      ChangeNotifierProvider(
                        create: (_) {
                          final viewModel = BackgroundSyncViewModel(
                            preferencesStore: widget.backgroundPreferences,
                            scheduler: widget.scheduler,
                            notifications: widget.notifications,
                          );
                          unawaited(viewModel.load());
                          return viewModel;
                        },
                      ),
                    ],
                    child: ConnectedPages(
                      settings: widget.settings,
                      onSignOut: _signOut,
                      initialTab: widget.initialTab,
                      tabRequests: widget.tabRequests.stream,
                    ),
                  ),
                ),
        ),
      );
    },
  );
}

class _SecureSession extends LocalStorage {
  const _SecureSession(this.key);

  final String key;
  static const _storage = FlutterSecureStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> accessToken() => _storage.read(key: key);

  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: key);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: key, value: persistSessionString);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: key);
}

class _SecurePkce extends GotrueAsyncStorage {
  const _SecurePkce(this.prefix);
  final String prefix;
  static const _storage = FlutterSecureStorage();
  @override
  Future<String?> getItem({required String key}) =>
      _storage.read(key: '$prefix.$key');
  @override
  Future<void> setItem({required String key, required String value}) =>
      _storage.write(key: '$prefix.$key', value: value);
  @override
  Future<void> removeItem({required String key}) =>
      _storage.delete(key: '$prefix.$key');
}

class _ConfigurationError extends StatelessWidget {
  const _ConfigurationError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: AppTheme.light(),
    debugShowCheckedModeBanner: false,
    home: AppPage(
      title: 'Q’UPA WASI',
      simulated: false,
      children: [Text(message)],
    ),
  );
}
