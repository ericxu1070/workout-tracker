import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/reminders.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

import 'vectors.dart';

const pst = -8 * 3600;
const pdt = -7 * 3600;
final base = Day(2030, 3, 9);
final springForward =
    DateTime.utc(2030, 3, 10, 10).millisecondsSinceEpoch ~/ 1000;

void main() {
  final started = Commands.setup({
    for (final l in Lift.values) l: 135,
  }, Programs.gzclp);
  final zones = <String, int Function(int)>{
    'PST all year': (_) => pst,
    'Pacific, springing forward on day 1': (utc) =>
        utc >= springForward ? pdt : pst,
  };

  for (final MapEntry(key: zone, value: offsetOf) in zones.entries) {
    test('a fixed reminder fires when the Lean model says, $zone', () {
      final rows = (leanVectors('reminders')['fixed']! as List)
          .cast<List<Object?>>();
      expect(rows.length, greaterThan(300));
      for (final [minute as int, now as int, done as List, want as List]
          in rows) {
        final n = Stamp(base.plusDays(now ~/ 1440), now % 1440 * 60, pst);
        final events = [
          ...started,
          for (final d in done.cast<int>())
            BodyWeightLogged(
              entryId: 'w$d',
              at: Stamp(base.plusDays(d), 12 * 3600, pst).format(),
              weight: 180,
            ),
        ];
        final state = AppState.fold([
          for (final (i, e) in events.indexed) Entry(i + 1, n, e),
        ]);
        final prefs = Prefs(MemoryStore())..weighInMinutes = minute;
        final times = reminderTimes(state, const [], prefs, n, offsetOf);
        final origin = DateTime.utc(base.year, base.month, base.day);
        expect(times[HabitKind.weighIn], [
          for (final m in want.cast<int>()) origin.add(Duration(minutes: m)),
        ], reason: '$minute $now $done');
      }
    });

    test('the workout reminder skips a day with a Quick log set or cardio '
        'when the Lean model says, $zone (Eric 2026-12-18)', () {
      final rows = (leanVectors('reminders')['fixed']! as List)
          .cast<List<Object?>>();
      final setUp = AppState.fold([
        for (final (i, e) in started.indexed)
          Entry(i + 1, Stamp(base.minusDays(1), 0, pst), e),
      ]);
      final everyDay = Commands.saveProgram(
        setUp,
        Program(
          '',
          'Mine',
          [
            ProgramDay('a', 'Workout A', [
              Slot('bench', Tier.custom, Wave(3, [5, 5, 5]), WeightPlan(0, 5)),
            ]),
          ],
          null,
          const [1, 2, 3, 4, 5, 6, 7],
        ),
        use: true,
      );
      for (final [minute as int, now as int, done as List, want as List]
          in rows) {
        final n = Stamp(base.plusDays(now ~/ 1440), now % 1440 * 60, pst);
        final entries = <(Stamp, Event)>[
          for (final e in [...started, ...everyDay])
            (Stamp(base.minusDays(1), 0, pst), e),
          for (final d in done.cast<int>())
            if (Stamp(base.plusDays(d), 12 * 3600, pst) case final noon)
              d.isEven
                  ? (
                      noon,
                      OneOff(
                        id: 'o$d',
                        exercise: 'bench',
                        setIndex: 1,
                        actualReps: 10,
                        weight: 95,
                      ),
                    )
                  : (
                      noon,
                      CardioLogged(
                        entryId: 'c$d',
                        activity: 'run',
                        name: 'Run',
                        startedAt: noon.format(),
                        durationSec: 1800,
                      ),
                    ),
        ];
        final state = AppState.fold([
          for (final (i, (ts, e)) in entries.indexed) Entry(i + 1, ts, e),
        ]);
        final prefs = Prefs(MemoryStore())
          ..workoutReminder = true
          ..workoutReminderMinutes = minute;
        final times = reminderTimes(state, const [], prefs, n, offsetOf);
        final origin = DateTime.utc(base.year, base.month, base.day);
        expect(times[HabitKind.workout], [
          for (final m in want.cast<int>()) origin.add(Duration(minutes: m)),
        ], reason: '$minute $now $done');
      }
    });
  }
}
