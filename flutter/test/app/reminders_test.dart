import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/reminders.dart';
import 'package:repsilon/demo/play_log.dart' show pacific;
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

final _year = [
  for (final l in logLines(
    File('test/fixtures/logs/play-log.jsonl').readAsBytesSync(),
  ))
    ?LogCodec.decode(l),
];

AppState _until(Stamp now) => AppState.fold([
  for (final e in _year)
    if (e.ts.compareTo(now) <= 0) e,
]);

int _pacific(int s) => pacific(Stamp.ofEpochSecond(s, -8 * 3600).date);

/// The water reminders as they were worked out before each day's water,
/// weight and hours were kept: all of it again for every half hour.
List<DateTime> _halfHourByHalfHour(
  AppState state,
  Prefs prefs,
  Stamp now,
  OffsetOf offsetOf,
) {
  DateTime wall(Day d, int sec) =>
      DateTime.utc(d.year, d.month, d.day).add(Duration(seconds: sec));

  List<WaterLogged> sorted() => sortedBy(state.water.values, (w) => w.at);

  ({int wakeSec, int hours})? usualHours(Day day) {
    final byDay = <Day, List<int>>{};
    for (final w in sorted()) {
      final at = Stamp.tryParse(w.at);
      if (at == null) continue;
      final d = at.toLocalDate();
      if (!d.isBefore(day) || d.isBefore(day.minusDays(14))) continue;
      (byDay[d] ??= []).add(at.secondOfDay);
    }
    final days = [
      for (final secs in byDay.values)
        if (secs.length >= 2) secs..sort(),
    ];
    if (days.length < 3) return null;
    int middle(List<int> xs) {
      final s = [...xs]..sort();
      return (s[(s.length - 1) ~/ 2] + s[s.length ~/ 2]) ~/ 2;
    }

    final first = middle([for (final s in days) s.first]);
    final last = middle([for (final s in days) s.last]);
    if (last - first < 2 * 3600) return null;
    return (wakeSec: first, hours: (last - first + 3599) ~/ 3600);
  }

  final habits = rebuildHabits(state, const [], offsetOf);
  ({int wakeSec, int hours}) pace(Day d) {
    final wake = habits.predictedWakeTime(d);
    final learned = usualHours(d);
    final from = switch (prefs.waterFromMinutes) {
      final m? => m * 60,
      null => learned?.wakeSec ?? wake.hour * 3600 + wake.minute * 60,
    };
    final until = switch ((prefs.waterUntilMinutes, learned)) {
      (final m?, _) => m * 60,
      (null, final l?) => l.wakeSec + l.hours * 3600,
      _ => from + 14 * 3600,
    };
    final span = (until - from) % (24 * 3600);
    return (wakeSec: from, hours: math.max((span + 3599) ~/ 3600, 2));
  }

  bool behind(Stamp at) {
    final (:wakeSec, :hours) = pace(at.date);
    return WaterLog.shouldRemind(
      sorted()
          .where((w) => Stamp.tryParse(w.at)?.toLocalDate() == at.date)
          .fold(0, (sum, w) => i32(sum + w.ml)),
      at.secondOfDay,
      goalMl:
          prefs.waterGoalOverrideMl ??
          WaterLog.recommendedMl(
            sevenDayAverage(state.dailyBodyWeight()).inEffect(at.date),
            state.sessions
                .where((s) => s.startedAt.toLocalDate() == at.date)
                .fold(0, (sum, s) => sum + s.durationSec),
            state.cardio.values
                .where((c) => c.startedAt.toLocalDate() == at.date)
                .fold(0, (sum, c) => sum + c.durationSec),
          ),
      wakeSec: wakeSec,
      activeHours: hours,
    );
  }

  final wallNow = wall(now.date, now.secondOfDay);
  final times = <DateTime>[];
  for (var i = 0; i < reminderDays; i++) {
    final d = now.date.plusDays(i);
    final (:wakeSec, :hours) = pace(d);
    for (var m = 30; m < hours * 60; m += 30) {
      final t = wall(d, wakeSec + m * 60);
      final local = t.millisecondsSinceEpoch ~/ 1000;
      final offset = offsetOf(local - offsetOf(local));
      if (t.isAfter(wallNow) &&
          behind(Stamp.ofEpochSecond(local - offset, offset))) {
        times.add(t);
      }
    }
  }
  return times..sort();
}

/// Counts how often everything in the map is read.
final class _Counted<V> extends MapView<String, V> {
  _Counted(super.map);

  var reads = 0;

  @override
  Iterable<V> get values {
    reads++;
    return super.values;
  }
}

void main() {
  void same(String why, AppState state, Stamp now, OffsetOf offsetOf) {
    for (final (name, set) in <(String, void Function(Prefs))>[
      ('learned', (_) {}),
      (
        'from 10 to 13',
        (p) {
          p.waterFromMinutes = 10 * 60;
          p.waterUntilMinutes = 13 * 60;
        },
      ),
      (
        'over midnight',
        (p) {
          p.waterFromMinutes = 20 * 60;
          p.waterUntilMinutes = 2 * 60;
        },
      ),
      ('a goal by hand', (p) => p.waterGoalOverrideMl = 3300),
    ]) {
      final prefs = Prefs(MemoryStore())..waterReminder = true;
      set(prefs);
      final times = reminderTimes(state, const [], prefs, now, offsetOf);
      final old = _halfHourByHalfHour(state, prefs, now, offsetOf);
      expect(times[HabitKind.water], old, reason: '$why, $name, $now');
      expect(old, isNotEmpty, reason: '$why, $name');
    }
  }

  group('water reminders come at the times the slow way gives', () {
    test('all through a made-up year, and at each side of a new day', () {
      final last = _year.last.ts.date;
      for (var back = 0; back < 360; back += 110) {
        final d = last.minusDays(back);
        for (final sec in [0, 4 * 3600 - 1, 4 * 3600, 13 * 3600, 86399]) {
          final now = Stamp(d, sec, pacific(d));
          same('day -$back', _until(now), now, _pacific);
        }
      }
    });

    test('with no water, no weight, and nothing at all', () {
      final now = _year.last.ts;
      final state = _until(now);
      same('no water', state.copyWith(water: const {}), now, _pacific);
      same('no weight', state.copyWith(bodyWeights: const {}), now, _pacific);
      same('nothing', AppState.fold(const []), now, _pacific);
    });

    test('over both clock changes', () {
      for (final d in [
        const Day(2026, 3, 1),
        const Day(2026, 3, 8),
        const Day(2026, 10, 25),
        const Day(2026, 11, 1),
      ]) {
        for (final hour in [0, 3]) {
          final now = Stamp(d, hour * 3600 + 1800, pacific(d));
          same('clock change', _until(now), now, _pacific);
        }
      }
    });

    test('after a flight, with water logged in both zones', () {
      const tokyo = 9 * 3600;
      final landed = _year.last.ts;
      final flown = {
        for (final (i, w) in _until(landed).water.values.indexed)
          w.id: i.isEven
              ? w
              : WaterLogged(
                  id: w.id,
                  at: Stamp.ofEpochSecond(
                    Stamp.parse(w.at).epochSecond,
                    tokyo,
                  ).format(),
                  ml: w.ml,
                ),
      };
      final state = _until(landed).copyWith(water: flown);
      final now = Stamp.ofEpochSecond(landed.epochSecond, tokyo);
      same('flown', state, now, (_) => tokyo);
      same('not reached yet', state, landed, (_) => tokyo);
      same('home', state, landed, _pacific);
    });

    test('with water whose time cannot be read, or shares a second', () {
      final now = _year.last.ts;
      final state = _until(now);
      final at = now.format();
      same(
        'odd water',
        state.copyWith(
          water: {
            for (final (i, t) in ['', 'today', at, at, '2026-13-40'].indexed)
              'odd$i': WaterLogged(id: 'odd$i', at: t, ml: 100),
            ...state.water,
          },
        ),
        now,
        _pacific,
      );
    });
  });

  test('a save reads all water once and all weights twice, however many '
      'half hours it checks', () {
    final now = _year.last.ts;
    final state = _until(now);
    final water = _Counted(state.water);
    final weights = _Counted(state.bodyWeights);
    final prefs = Prefs(MemoryStore())
      ..waterReminder = true
      ..weighInReminder = false;
    final times = reminderTimes(
      state.copyWith(water: water, bodyWeights: weights),
      const [],
      prefs,
      now,
      _pacific,
    )[HabitKind.water]!;
    expect(times.length, greaterThan(100));
    expect(water.reads, 1);
    expect(weights.reads, 2);
  });
}
