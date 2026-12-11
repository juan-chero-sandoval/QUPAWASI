import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qupa_wasi/core/widgets/web_icon.dart';
import 'package:qupa_wasi/data/preferences/background_preferences_store.dart';
import 'package:qupa_wasi/domain/entities/background_sync_status.dart';
import 'package:qupa_wasi/domain/services/streak_reminder_evaluator.dart';
import 'package:qupa_wasi/presentation/account/widgets/reward_category_icon.dart';
import 'package:qupa_wasi/presentation/account/widgets/reward_icon_options.dart';

import '../helpers/test_app.dart';

void main() {
  test('el horario elegido cambia el aviso sin perder quiet hours ni deduplicación', () {
    const evaluator = StreakReminderEvaluator();
    bool notify(int hour, {String? last, List<DateTime> recycled = const []}) =>
        evaluator
            .evaluate(
              enabled: true,
              nowLocal: DateTime(2026, 12, 10, hour),
              streakDays: 2,
              preferredStartHour: 9,
              preferredEndHour: 11,
              lastReminderDate: last,
              recycleTimestampsLocal: recycled,
            )
            .shouldNotify;
    expect(notify(8), isFalse);
    expect(notify(9), isTrue);
    expect(notify(11), isTrue);
    expect(notify(12), isFalse);
    expect(notify(18), isFalse);
    expect(notify(21), isFalse);
    expect(notify(9, last: '2026-12-10'), isFalse);
    expect(notify(10, recycled: [DateTime(2026, 12, 10, 8)]), isFalse);
  });

  test(
    'preferencias antiguas conservan horario y valores corruptos son seguros',
    () async {
      resetPreferencesStore();
      var prefs = await BackgroundPreferencesStore().loadPreferences();
      expect(prefs.streakStartHour, 18);
      expect(prefs.streakEndHour, 20);
      resetPreferencesStore({
        BackgroundPreferencesStore.streakStartHourKey: 23,
        BackgroundPreferencesStore.streakEndHourKey: 6,
      });
      prefs = await BackgroundPreferencesStore().loadPreferences();
      expect(prefs.streakStartHour, 18);
      await expectLater(
        BackgroundPreferencesStore().savePreferences(
          const BackgroundPreferences(streakStartHour: 20, streakEndHour: 9),
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'iconos explícitos prevalecen, los heredados mantienen su categoría',
    () {
      expect(
        rewardIconFor({'title': 'Fotocopias', 'icon': 'leaf'}),
        Icons.eco_outlined,
      );
      expect(
        rewardIconFor({'title': 'Fotocopias', 'icon': 'gift'}),
        Icons.description_outlined,
      );
      expect(
        rewardIconFor({'title': 'Fotocopias', 'icon': 'unknown'}),
        Icons.description_outlined,
      );
      for (final entry in rewardIconOptions.entries) {
        expect(WebIcon.assets[entry.value.icon], isNotNull);
      }
    },
  );
}
