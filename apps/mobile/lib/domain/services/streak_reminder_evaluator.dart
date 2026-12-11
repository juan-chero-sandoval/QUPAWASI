/// Resultado de la evaluación local de recordatorio de racha (`RF-BG-10`).
class StreakReminderDecision {
  const StreakReminderDecision({
    required this.shouldNotify,
    required this.todayKey,
    required this.streakDays,
    this.title,
    this.body,
  });

  final bool shouldNotify;
  final String todayKey;
  final int streakDays;
  final String? title;
  final String? body;
}

/// Evaluador puro de recordatorio diario de racha (`SSB-03` / `RF-BG-10`):
/// - Solo opera dentro de la franja hábil local 18:00–20:59 (nunca 21:00–07:59).
/// - Máximo 1 aviso por día calendario (`lastReminderDate != todayKey`).
/// - Solo notifica si `streakDays >= 1` y el usuario aún no recicló hoy
///   (ni en `activity` en caché ni en envíos pendientes `claim_capture` de hoy).
class StreakReminderEvaluator {
  const StreakReminderEvaluator({
    this.startHour = 18,
    this.endHourInclusive = 20,
  });

  final int startHour;
  final int endHourInclusive;

  static String dateKey(DateTime localDate) {
    final y = localDate.year.toString().padLeft(4, '0');
    final m = localDate.month.toString().padLeft(2, '0');
    final d = localDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  StreakReminderDecision evaluate({
    required bool enabled,
    int? preferredStartHour,
    int? preferredEndHour,
    required DateTime nowLocal,
    required int streakDays,
    String? lastReminderDate,
    Iterable<DateTime> recycleTimestampsLocal = const [],
    Iterable<DateTime> pendingCaptureTimestampsLocal = const [],
  }) {
    final today = dateKey(nowLocal);
    if (!enabled || streakDays < 1) {
      return StreakReminderDecision(
        shouldNotify: false,
        todayKey: today,
        streakDays: streakDays,
      );
    }

    // Franja permitida: 18:00–20:59 (prohibido horario nocturno 21:00–07:59).
    final start = preferredStartHour ?? startHour;
    final end = preferredEndHour ?? endHourInclusive;
    if (start < 8 ||
        end > 20 ||
        end < start ||
        nowLocal.hour < start ||
        nowLocal.hour > end) {
      return StreakReminderDecision(
        shouldNotify: false,
        todayKey: today,
        streakDays: streakDays,
      );
    }

    // Máximo 1 notificación por día calendario.
    if (lastReminderDate == today) {
      return StreakReminderDecision(
        shouldNotify: false,
        todayKey: today,
        streakDays: streakDays,
      );
    }

    final recycledToday =
        recycleTimestampsLocal.any((dt) => dateKey(dt.toLocal()) == today) ||
        pendingCaptureTimestampsLocal.any(
          (dt) => dateKey(dt.toLocal()) == today,
        );
    if (recycledToday) {
      return StreakReminderDecision(
        shouldNotify: false,
        todayKey: today,
        streakDays: streakDays,
      );
    }

    final daysLabel = streakDays == 1 ? '1 día' : '$streakDays días';
    return StreakReminderDecision(
      shouldNotify: true,
      todayKey: today,
      streakDays: streakDays,
      title: '¡Mantén tu racha de $daysLabel!',
      body: 'Aún estás a tiempo de registrar un reciclaje hoy en un tacho Q’UPA WASI.',
    );
  }
}
