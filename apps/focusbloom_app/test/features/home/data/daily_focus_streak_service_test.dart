import 'package:flutter_test/flutter_test.dart';
import 'package:focusbloom/features/home/data/daily_focus_streak_service.dart';

void main() {
  group('calculateDailyFocusStreak', () {
    final now = DateTime(2026, 7, 3, 12);

    test('returns zero when no focus sessions were completed', () {
      expect(calculateDailyFocusStreak(const <DateTime>[], now: now), 0);
    });

    test('counts a focus session completed today', () {
      final streak = calculateDailyFocusStreak(<DateTime>[
        DateTime(2026, 7, 3, 8, 30),
      ], now: now);

      expect(streak, 1);
    });

    test('counts consecutive completed focus-session days', () {
      final streak = calculateDailyFocusStreak(<DateTime>[
        DateTime(2026, 7, 3, 8),
        DateTime(2026, 7, 2, 22),
        DateTime(2026, 7, 1, 9),
      ], now: now);

      expect(streak, 3);
    });

    test('does not count past a missed day', () {
      final streak = calculateDailyFocusStreak(<DateTime>[
        DateTime(2026, 7, 3, 8),
        DateTime(2026, 7, 1, 9),
        DateTime(2026, 6, 30, 9),
      ], now: now);

      expect(streak, 1);
    });

    test('does not double count multiple sessions on the same day', () {
      final streak = calculateDailyFocusStreak(<DateTime>[
        DateTime(2026, 7, 3, 8),
        DateTime(2026, 7, 3, 17),
        DateTime(2026, 7, 2, 9),
      ], now: now);

      expect(streak, 2);
    });

    test(
      'carries an active streak from yesterday until today is completed',
      () {
        final streak = calculateDailyFocusStreak(<DateTime>[
          DateTime(2026, 7, 2, 9),
          DateTime(2026, 7, 1, 9),
        ], now: now);

        expect(streak, 2);
      },
    );

    test('returns zero when neither today nor yesterday has a completion', () {
      final streak = calculateDailyFocusStreak(<DateTime>[
        DateTime(2026, 7, 1, 9),
        DateTime(2026, 6, 30, 9),
      ], now: now);

      expect(streak, 0);
    });
  });
}
