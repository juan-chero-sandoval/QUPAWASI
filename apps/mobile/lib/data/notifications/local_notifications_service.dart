import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Contrato de notificaciones locales para servicios en segundo plano (`RF-BG-05`, `RF-BG-10`, `RF-BG-11`).
abstract class LocalNotificationSink {
  const LocalNotificationSink();

  Future<void> initialize({void Function(int targetTab)? onSelectTab});
  Future<int?> initialTargetTab();
  Future<bool> requestPermission();
  Future<void> showSyncSuccess({
    required int syncedCount,
    String? confirmedRewardTitle,
  });
  Future<void> showSyncReviewNeeded({required int failedCount});
  Future<void> showStreakReminder({
    required String title,
    required String body,
  });
  Future<void> cancelAll();

  /// Extrae `targetTab` (0..4) de un payload JSON estructurado de notificación.
  static int? parseTargetTab(String? payload) {
    if (payload == null || payload.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        final tab = decoded['targetTab'];
        if (tab is int && tab >= 0 && tab <= 4) return tab;
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// Implementación inerte usada en pruebas unitarias y modo local sin red.
class NoopLocalNotificationSink extends LocalNotificationSink {
  const NoopLocalNotificationSink();

  @override
  Future<void> initialize({void Function(int targetTab)? onSelectTab}) async {}

  @override
  Future<int?> initialTargetTab() async => null;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> showSyncSuccess({
    required int syncedCount,
    String? confirmedRewardTitle,
  }) async {}

  @override
  Future<void> showSyncReviewNeeded({required int failedCount}) async {}

  @override
  Future<void> showStreakReminder({
    required String title,
    required String body,
  }) async {}

  @override
  Future<void> cancelAll() async {}
}

/// Adaptador nativo basado en `flutter_local_notifications` con canales Android
/// dedicados y degradación elegante si se deniega `POST_NOTIFICATIONS` (`RNF-BG-08`).
class FlutterLocalNotificationsService extends LocalNotificationSink {
  FlutterLocalNotificationsService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const syncChannelId = 'qupawasi_sync';
  static const syncChannelName = 'Sincronización Q’UPA WASI';
  static const syncChannelDescription =
      'Avisos cuando tus reciclajes o canjes pendientes se sincronizan.';

  static const streakChannelId = 'qupawasi_streak';
  static const streakChannelName = 'Recordatorio de racha';
  static const streakChannelDescription =
      'Recordatorio diario opcional para mantener tu racha de reciclaje.';

  static const _syncSuccessNotificationId = 1001;
  static const _syncReviewNotificationId = 1002;
  static const _streakReminderNotificationId = 1003;

  @override
  Future<void> initialize({void Function(int targetTab)? onSelectTab}) async {
    if (_initialized) return;
    try {
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const settings = InitializationSettings(android: androidSettings);
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          final tab = LocalNotificationSink.parseTargetTab(response.payload);
          if (tab != null && onSelectTab != null) {
            onSelectTab(tab);
          }
        },
      );
      _initialized = true;
    } catch (_) {
      // Degradación elegante (`RNF-BG-08`): nunca bloquear sincronización.
    }
  }

  @override
  Future<int?> initialTargetTab() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        return LocalNotificationSink.parseTargetTab(
          details?.notificationResponse?.payload,
        );
      }
    } catch (_) {
      // Ignorar en plataformas/tests sin soporte nativo.
    }
    return null;
  }

  @override
  Future<bool> requestPermission() async {
    await initialize();
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return true;
      final granted = await android.requestNotificationsPermission();
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> showSyncSuccess({
    required int syncedCount,
    String? confirmedRewardTitle,
  }) async {
    await initialize();
    try {
      final isRewardOnly = syncedCount == 0 && confirmedRewardTitle != null;
      final title = isRewardOnly
          ? 'Canje confirmado'
          : 'Reciclajes sincronizados';
      final body = isRewardOnly
          ? 'Tu recompensa «$confirmedRewardTitle» ya está disponible en Mis canjes.'
          : confirmedRewardTitle != null
          ? 'Se sincronizaron $syncedCount movimiento(s) y se confirmó tu canje «$confirmedRewardTitle».'
          : syncedCount == 1
          ? 'Se acreditó 1 movimiento en tu cuenta Q’UPA WASI.'
          : 'Se acreditaron $syncedCount movimientos en tu cuenta Q’UPA WASI.';
      final targetTab = isRewardOnly ? 3 : 1;

      await _plugin.show(
        id: _syncSuccessNotificationId,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            syncChannelId,
            syncChannelName,
            channelDescription: syncChannelDescription,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        payload: jsonEncode({'targetTab': targetTab}),
      );
    } catch (_) {
      // No interrumpir el worker si fallan notificaciones (`RNF-BG-08`).
    }
  }

  @override
  Future<void> showSyncReviewNeeded({required int failedCount}) async {
    await initialize();
    try {
      final body = failedCount == 1
          ? '1 envío pendiente no pudo procesarse. Toca para revisarlo.'
          : '$failedCount envíos pendientes requieren revisión. Toca para ver detalles.';
      await _plugin.show(
        id: _syncReviewNotificationId,
        title: 'Envíos pendientes por revisar',
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            syncChannelId,
            syncChannelName,
            channelDescription: syncChannelDescription,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        payload: jsonEncode({'targetTab': 1}),
      );
    } catch (_) {
      // Degradación elegante (`RNF-BG-08`).
    }
  }

  @override
  Future<void> showStreakReminder({
    required String title,
    required String body,
  }) async {
    await initialize();
    try {
      await _plugin.show(
        id: _streakReminderNotificationId,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            streakChannelId,
            streakChannelName,
            channelDescription: streakChannelDescription,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        payload: jsonEncode({'targetTab': 1}),
      );
    } catch (_) {
      // Degradación elegante (`RNF-BG-08`).
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } catch (_) {
      // Ignorar si no hay soporte en plataforma.
    }
  }
}
