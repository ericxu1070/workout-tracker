import 'package:repsilon/log/water.dart';

import '../engine/cases.dart';

int _sec(Object? t) {
  final [h, m, s] = (t as String).split(':').map(int.parse).toList();
  return h * 3600 + m * 60 + s;
}

Object? _water(Input i) {
  if (i['fn'] == 'recommendedMl') {
    return WaterLog.recommendedMl(
      numOrNull(i['weightLb']),
      i['liftSec'] as int,
      i['cardioSec'] as int,
    );
  }
  final now = _sec(i['now']);
  final goal = i['goalMl'] as int;
  final wake = _sec(i['wake']);
  final hours = i['activeHours'] as int;
  final intake = i['intakeMl'] as int;
  final last = i['last'] == null ? null : _sec(i['last']);
  return {
    'expected': WaterLog.expectedIntakeMl(
      now,
      goalMl: goal,
      wakeSec: wake,
      activeHours: hours,
    ),
    'deficit': WaterLog.intakeDeficitMl(
      intake,
      now,
      goalMl: goal,
      wakeSec: wake,
      activeHours: hours,
    ),
    'remind': WaterLog.shouldRemind(
      intake,
      now,
      goalMl: goal,
      wakeSec: wake,
      lastReminderSec: last,
      activeHours: hours,
      deficitThresholdMl: i['thresholdMl'] as int,
      minIntervalMinutes: i['intervalMin'] as int,
    ),
    'remindDefaults': WaterLog.shouldRemind(
      intake,
      now,
      goalMl: goal,
      wakeSec: wake,
      lastReminderSec: last,
    ),
  };
}

void main() => replay('water', 0, _water);
