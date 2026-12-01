import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calm_companion/models/habit.dart';
import 'package:calm_companion/theme/week_progress_color.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = math.max(a.computeLuminance(), b.computeLuminance());
  final l2 = math.min(a.computeLuminance(), b.computeLuminance());
  return (l1 + 0.05) / (l2 + 0.05);
}

void main() {
  group('Week strip gradient progress circles', () {
    test('n = 1: t=0 is red (#E53935), t=1 is dark green (#1B5E20)', () {
      expect(weekStripProgressColor(0 / 1), const Color(0xFFE53935));
      expect(weekStripProgressColor(1 / 1), const Color(0xFF1B5E20));
    });

    test('n = 2: 0=red, 1=yellow (#FBC02D), 2=dark green', () {
      expect(weekStripProgressColor(0 / 2), const Color(0xFFE53935));
      expect(weekStripProgressColor(1 / 2), const Color(0xFFFBC02D));
      expect(weekStripProgressColor(2 / 2), const Color(0xFF1B5E20));
    });

    test('n = 3: 0=red, 1=orange-yellow, 2=light green, 3=dark green', () {
      final c0 = weekStripProgressColor(0 / 3);
      final c1 = weekStripProgressColor(1 / 3);
      final c2 = weekStripProgressColor(2 / 3);
      final c3 = weekStripProgressColor(3 / 3);

      expect(c0, const Color(0xFFE53935));
      expect(c3, const Color(0xFF1B5E20));
      // Monotonic hue shift from red (~1) -> orange-yellow -> yellow-green -> dark green (~124)
      final h1 = HSLColor.fromColor(c1).hue;
      final h2 = HSLColor.fromColor(c2).hue;
      expect(h1, greaterThan(15));
      expect(h1, lessThan(45));
      expect(h2, greaterThan(55));
      expect(h2, lessThan(100));
    });

    test('n = 7: all 8 samples are distinct and smoothly ordered', () {
      final colors = List.generate(8, (k) => weekStripProgressColor(k / 7));
      expect(colors.toSet().length, 8);
      expect(colors.first, const Color(0xFFE53935));
      expect(colors.last, const Color(0xFF1B5E20));
    });

    test('toggling a habit changes the day completion color immediately', () {
      final today = DateTime(2026, 12, 1);
      final h1 = Habit(id: 'h1', title: 'A');
      final h2 = Habit(id: 'h2', title: 'B');

      final before = weekStripProgressColor(0 / 2);
      final h1Done = h1.toggleForDate(today);
      final completed = [h1Done, h2].where((h) => h.isCompletedOn(today)).length;
      final after = weekStripProgressColor(completed / 2);

      expect(before, const Color(0xFFE53935));
      expect(after, const Color(0xFFFBC02D));
      expect(after, isNot(before));
    });

    test('future days are always neutral (null), never red; today/past follow gradient', () {
      final today = DateTime(2026, 12, 1);
      final tomorrow = DateTime(2026, 12, 2);
      final yesterday = DateTime(2026, 11, 30);

      // Future day with scheduled habits and 0 completed -> null (neutral), never red
      expect(
        weekStripCircleColorForDay(
          date: tomorrow,
          today: today,
          scheduledCount: 3,
          completedCount: 0,
        ),
        isNull,
      );

      // Today with 0 completed -> red (#E53935)
      expect(
        weekStripCircleColorForDay(
          date: today,
          today: today,
          scheduledCount: 3,
          completedCount: 0,
        ),
        const Color(0xFFE53935),
      );

      // Today all done -> dark green (#1B5E20)
      expect(
        weekStripCircleColorForDay(
          date: today,
          today: today,
          scheduledCount: 3,
          completedCount: 3,
        ),
        const Color(0xFF1B5E20),
      );

      // Past day with 2 of 3 -> light green
      final twoOfThree = weekStripCircleColorForDay(
        date: yesterday,
        today: today,
        scheduledCount: 3,
        completedCount: 2,
      );
      expect(twoOfThree, isNotNull);
      final hue = HSLColor.fromColor(twoOfThree!).hue;
      expect(hue, greaterThan(55));
      expect(hue, lessThan(100));

      // Day with 0 scheduled habits -> neutral (null)
      expect(
        weekStripCircleColorForDay(
          date: today,
          today: today,
          scheduledCount: 0,
          completedCount: 0,
        ),
        isNull,
      );
    });

    test('day number text contrast is readable (>= 4.5:1) at every sampled color', () {
      for (final n in [1, 2, 3, 7]) {
        for (int k = 0; k <= n; k++) {
          final bg = weekStripProgressColor(k / n);
          final fg = weekStripDayTextColor(bg);
          expect(
            _contrastRatio(bg, fg),
            greaterThanOrEqualTo(4.5),
            reason: 'Contrast too low for k=$k, n=$n, bg=$bg, fg=$fg',
          );
        }
      }
    });
  });
}
