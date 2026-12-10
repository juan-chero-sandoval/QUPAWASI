import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import '../../domain/entities/background_sync_status.dart';
import '../../domain/policies/institutional_account_policy.dart';
import '../../domain/services/background_work_scheduler.dart';
import '../local/app_database.dart';
import '../local/connected_offline_store.dart';
import '../notifications/local_notifications_service.dart';
import '../preferences/background_preferences_store.dart';
import '../remote/supabase_account_repository.dart';
import 'background_runners.dart';

/// Entrypoint headless invocado por Android `WorkManager` (`RNF-BG-04`, `RNF-BG-09`).
/// No recibe credenciales por `inputData` ni monta widgets Flutter.
@pragma('vm:entry-point')
void qupawasiBackgroundDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    return executeQupawasiBackgroundTask(taskName);
  });
}

/// Orquesta la ejecución de un trabajo identificado por [taskName].
/// Retorna `true` cuando el ciclo finalizó o no debe reintentarse, y `false`
/// para que `WorkManager` aplique backoff exponencial ante fallos transitorios.
Future<bool> executeQupawasiBackgroundTask(String taskName) async {
  // En la compilación académica local offline no se ejecutan tareas conectadas (`RF-BG-15`).
  if (!const bool.fromEnvironment('SUPABASE_TRANSACTIONS')) {
    return true;
  }

  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  final uri = Uri.tryParse(url);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      !key.startsWith('sb_publishable_')) {
    return true;
  }

  final prefsStore = BackgroundPreferencesStore();
  final prefs = await prefsStore.loadPreferences();
  final notifications = FlutterLocalNotificationsService();

  // Respetar preferencia opt-out del estudiante (`RF-BG-09`).
  if (!prefs.bgSyncEnabled &&
      (taskName == BackgroundWorkScheduler.outboxSyncTask ||
          taskName == BackgroundWorkScheduler.expeditedSyncTask ||
          taskName == BackgroundWorkScheduler.catalogRefreshTask)) {
    return true;
  }

  AppDatabase? db;
  SupabaseClient? client;
  try {
    db = await AppDatabase.open();
    final store = SqliteConnectedSyncStore(db);
    final storageKey = 'qupawasi.auth.${uri.host}';
    const secureStorage = FlutterSecureStorage();
    final rawSession = await secureStorage.read(key: storageKey);

    if (taskName == BackgroundWorkScheduler.localMaintenanceTask) {
      final activeUserId = _extractUserIdFromSessionJson(rawSession);
      await LocalMaintenanceRunner(
        store: store,
        activeUserId: activeUserId,
      ).run();
      return true;
    }

    if (rawSession == null || rawSession.isEmpty) {
      return true;
    }

    // `SSB-03` evalúa racha puramente desde caché local sin abrir sockets de red.
    if (taskName == BackgroundWorkScheduler.streakReminderTask) {
      final userId = _extractUserIdFromSessionJson(rawSession);
      if (userId == null) return true;
      await StreakReminderRunner(
        userId: userId,
        store: store,
        preferencesStore: prefsStore,
        notifications: notifications,
      ).run();
      return true;
    }

    // `SSB-01`, `SSB-02`, `SSB-05`: restaurar y revalidar sesión institucional (`RF-BG-14`).
    client = SupabaseClient(
      url,
      key,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    try {
      final recovered = await client.auth.recoverSession(rawSession);
      final session = recovered.session ?? client.auth.currentSession;
      if (session != null) {
        await secureStorage.write(
          key: storageKey,
          value: jsonEncode(session.toJson()),
        );
      }
    } on AuthException {
      await prefsStore.recordRun(
        runAtUtc: DateTime.now().toUtc(),
        outcome: BackgroundRunOutcome.reauthRequired,
        syncedCount: 0,
        needsReauth: true,
      );
      return true;
    }

    final user = client.auth.currentUser;
    if (user == null || !InstitutionalAccountPolicy.allows(user.email)) {
      await prefsStore.recordRun(
        runAtUtc: DateTime.now().toUtc(),
        outcome: BackgroundRunOutcome.reauthRequired,
        syncedCount: 0,
        needsReauth: true,
      );
      return true;
    }

    final repository = SupabaseAccountRepository(client, user.id);

    switch (taskName) {
      case BackgroundWorkScheduler.outboxSyncTask:
      case BackgroundWorkScheduler.expeditedSyncTask:
        final summary = await OutboxSyncRunner(
          repository: repository,
          store: store,
          preferencesStore: prefsStore,
          notifications: notifications,
          accountEmail: user.email,
        ).run(notifyOnResult: true);
        return !summary.shouldRetry;

      case BackgroundWorkScheduler.catalogRefreshTask:
        final summary = await CatalogRefreshRunner(
          repository: repository,
          store: store,
          preferencesStore: prefsStore,
          notifications: notifications,
          accountEmail: user.email,
        ).run();
        return !summary.shouldRetry;

      default:
        return true;
    }
  } catch (_) {
    // Error transitorio o de plataforma: permitir reintento con backoff exponencial.
    return false;
  } finally {
    if (client != null) {
      try {
        await client.dispose();
      } catch (_) {}
    }
    if (db != null) {
      try {
        await db.close();
      } catch (_) {}
    }
  }
}

String? _extractUserIdFromSessionJson(String? rawSession) {
  if (rawSession == null || rawSession.isEmpty) return null;
  try {
    final decoded = jsonDecode(rawSession);
    if (decoded is Map) {
      final user = decoded['user'];
      if (user is Map && user['id'] is String) {
        final id = (user['id'] as String).trim();
        if (id.isNotEmpty) return id;
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}
