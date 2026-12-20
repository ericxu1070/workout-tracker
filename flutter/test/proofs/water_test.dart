import 'package:repsilon/log/water.dart';
import 'package:test/test.dart';

import 'vectors.dart';

void main() {
  final v = leanVectors('water');
  List<List<Object?>> rows(String name) =>
      (v[name]! as List).cast<List<Object?>>();

  test('the water goal is what the Lean model says', () {
    for (final [w, lift as int, cardio as int, want] in rows('goal')) {
      final lb = switch (w) {
        [final int n, final int d] => n / d,
        _ => null,
      };
      expect(
        WaterLog.recommendedMl(lb, lift, cardio),
        want,
        reason: '$w $lift $cardio',
      );
    }
  });

  test('the water expected by now is what the Lean model says', () {
    final r = rows('expected');
    expect(r.length, greaterThan(5000));
    for (final [now as int, wake as int, goal as int, want] in r) {
      expect(
        WaterLog.expectedIntakeMl(now, goalMl: goal, wakeSec: wake),
        want,
        reason: '$now $wake $goal',
      );
    }
  });

  test('a water reminder fires when the Lean model says', () {
    for (final [intake as int, now as int, wake as int, last as int?, want]
        in rows('remind')) {
      expect(
        WaterLog.shouldRemind(
          intake,
          now,
          goalMl: 2500,
          wakeSec: wake,
          lastReminderSec: last,
        ),
        want,
        reason: '$intake $now $wake $last',
      );
    }
  });

  test('the water expected by now over the learned hours is what the Lean '
      'model says', () {
    final r = rows('expectedOver');
    expect(r.length, greaterThan(3000));
    for (final [now as int, wake as int, goal as int, hours as int, want]
        in r) {
      expect(
        WaterLog.expectedIntakeMl(
          now,
          goalMl: goal,
          wakeSec: wake,
          activeHours: hours,
        ),
        want,
        reason: '$now $wake $goal $hours',
      );
    }
  });

  test('a water reminder over the learned hours fires when the Lean model '
      'says', () {
    final r = rows('remindOver');
    expect(r.length, greaterThan(5000));
    for (final [
          intake as int,
          now as int,
          wake as int,
          hours as int,
          last as int?,
          want,
        ]
        in r) {
      expect(
        WaterLog.shouldRemind(
          intake,
          now,
          goalMl: 2500,
          wakeSec: wake,
          lastReminderSec: last,
          activeHours: hours,
        ),
        want,
        reason: '$intake $now $wake $hours $last',
      );
    }
  });

  test('the water expected by now is the share of the goal to the nearest ml, '
      'half up, at every minute and every goal', () {
    for (var goal = 500; goal <= 8000; goal += 100) {
      for (var m = 0; m <= 14 * 60; m++) {
        expect(
          WaterLog.expectedIntakeMl(25200 + m * 60, goalMl: goal),
          (2 * m * goal + 14 * 60) ~/ (2 * 14 * 60),
          reason: '$m minutes after waking, goal $goal',
        );
      }
    }
  });
}
