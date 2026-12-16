import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/reminders.dart';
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
  }
}
