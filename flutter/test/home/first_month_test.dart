import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/home/first_month.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/settings/prefs.dart' hide Mode, Tint, Theme;
import 'package:repsilon/settings/store.dart';

import '../onboarding/harness.dart';

/// A light start with one workout of one set on each of [days] after
/// [from].
Store trained(Day from, List<int> days) {
  final s = Store()..dispatch(now.minusDays(3), Commands.setupLight);
  for (final d in days) {
    final at = Stamp(from.plusDays(d), 8 * 3600, now.offset);
    s.dispatch(at, (st) => Commands.start(st, at));
    s.dispatch(at.plusSeconds(60), (st) {
      final ex = st.sessionExercises().first;
      return Commands.logSet(st, ex, 1, 5, ex.weight!, at, const {});
    });
    s.dispatch(at.plusSeconds(600), (st) => Commands.end(st, at, null));
  }
  return s;
}

void main() {
  test('home.first-month: days 1 to 30 from the setup, weeks of 7 days '
      'with the fourth holding days 22 to 30, and each week counts only its '
      'own workouts', () {
    final from = now.date;
    final state = trained(from, [0, 6, 7, 20, 21, 29, 30]).state;
    for (var d = -1; d <= 31; d++) {
      final at = firstMonth(state, from, from.plusDays(d));
      if (d < 0 || d >= 30) {
        expect(at, isNull, reason: 'day offset $d');
        continue;
      }
      final week = d < 21 ? d ~/ 7 + 1 : 4;
      final done = switch (week) {
        1 => 2,
        2 => 1,
        3 => 1,
        _ => 2,
      };
      expect(at, (day: d + 1, week: week, done: done), reason: 'offset $d');
    }
  });

  testWidgets('home.first-month: Later shows "First 30 days" on Home with '
      'this week\'s workouts of the plan\'s, and Not now puts it away for '
      'good (Eric 2026-12-17)', (tester) async {
    final store = MemoryStore();
    Prefs(store)
      ..onboarding = 'Program'
      ..profileClosed = true;
    final rig = Rig(prefStore: store);
    await launch(tester, rig);
    await tapText(tester, 'Later');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(rig.prefs.firstMonth, now.date.toString());
    final perWeek = rig.model.state.program.workoutsAWeek;
    expect(find.text('First 30 days'), findsOneWidget);
    expect(find.text('Week 1: 0 of $perWeek workouts'), findsOneWidget);
    expect(find.text('Day 1 of 30'), findsOneWidget);

    await tapText(tester, 'Not now');
    expect(find.text('First 30 days'), findsNothing);
    expect(rig.prefs.firstMonth, isNull);
    expect(rig.prefs.onboarding, Onboarding.done);
  });

  testWidgets('home.first-month: the card is gone 30 days after the setup '
      'and absent where no setup ended here', (tester) async {
    final store = MemoryStore();
    Prefs(store).firstMonth = now.date.minusDays(30).toString();
    await launch(tester, Rig(log: started(), prefStore: store));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('First 30 days'), findsNothing);

    await launch(tester, Rig(log: started()));
    expect(find.text('First 30 days'), findsNothing);
  });
}
