import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/rhythm.dart';

final today = Day(2030, 3, 14);
final _day = Programs.of(Programs.gzclp).days.first.id;

AppState lifted(List<Day> days, {bool open = false}) {
  final entries = <(Stamp, Event)>[];
  for (final (i, d) in days.indexed) {
    final start = Stamp(d, 18 * 3600, -8 * 3600);
    entries.add((
      start,
      SessionStart(sessionId: 's$i', program: Programs.gzclp, day: _day),
    ));
    entries.add((
      Stamp(d, 18 * 3600 + 600, -8 * 3600),
      SetLogged(
        sessionId: 's$i',
        exercise: 'squat',
        tier: 't1',
        stage: '5x3',
        setIndex: 1,
        targetReps: 3,
        actualReps: 3,
        targetWeight: 225,
        weight: 225,
        amrap: false,
      ),
    ));
    if (open && i == days.length - 1) continue;
    entries.add((
      Stamp(d, 19 * 3600, -8 * 3600),
      SessionEnd(
        sessionId: 's$i',
        program: Programs.gzclp,
        day: _day,
        startedAt: start.format(),
        durationSec: 3600,
      ),
    ));
  }
  return AppState.fold([
    for (final (i, (ts, e)) in entries.indexed) Entry(i + 1, ts, e),
  ]);
}

List<Day> back(List<int> ago) => [for (final n in ago) today.minusDays(n)];

void main() {
  test('upcoming.likely-days: GZCLP plans 3 workouts a week, as on Monday, '
      'Wednesday and Friday, and spaces them by that from the last lifting '
      'day', () {
    expect(likelyDays(lifted([]), today, 5), [
      today,
      today.plusDays(2),
      today.plusDays(5),
      today.plusDays(7),
      today.plusDays(9),
    ]);
    expect(likelyDays(lifted(back([9, 6, 4, 1])), today, 5), [
      today.plusDays(1),
      today.plusDays(3),
      today.plusDays(6),
      today.plusDays(8),
      today.plusDays(10),
    ]);
  });

  test('upcoming.likely-days: the weekdays lifted on in two of the last four '
      'weeks win when they hold most of them (Eric 2026-12-18)', () {
    expect(likelyDays(lifted(back([12, 10, 8, 5, 3, 1])), today, 5), [
      today.plusDays(2),
      today.plusDays(4),
      today.plusDays(6),
      today.plusDays(9),
      today.plusDays(11),
    ]);
    expect(likelyDays(lifted(back([7, 3, 0])), today, 2), [
      today.plusDays(2),
      today.plusDays(4),
    ]);
    expect(likelyDays(lifted(back([14, 7, 0]), open: true), today, 2), [
      today,
      today.plusDays(7),
    ]);
  });

  test('upcoming.likely-days: never before today, and today while a workout '
      'runs', () {
    expect(likelyDays(lifted(back([20, 18])), today, 1), [today]);
    expect(likelyDays(lifted(back([6, 3, 0]), open: true), today, 2), [
      today,
      today.plusDays(2),
    ]);
  });

  test('upcoming.likely-days: a program of your own spaces its workouts by '
      'its workouts a week, not every other day, and one with weekdays falls '
      'on them (Eric 2026-12-18)', () {
    AppState own(int workouts, [List<int>? weekdays]) {
      var state = AppState();
      final events = Commands.saveProgram(
        state,
        Program(
          '',
          'Mine',
          [
            for (var i = 0; i < workouts; i++)
              ProgramDay('d$i', 'Day $i', [
                Commands.suggestedSlot(state, 'bench'),
              ]),
          ],
          null,
          weekdays,
        ),
        use: true,
      );
      for (final (i, e) in events.indexed) {
        state = state.apply(Entry(i + 1, Stamp(today, 0, 0), e));
      }
      return state;
    }

    expect(likelyDays(own(3), today, 4), [
      today,
      today.plusDays(2),
      today.plusDays(5),
      today.plusDays(7),
    ]);
    expect(likelyDays(own(1), today, 2), [today, today.plusDays(7)]);
    expect(likelyDays(own(9), today, 2), [today, today.plusDays(1)]);
    expect(likelyDays(own(2, [1, 3, 5, 6]), today, 3), [
      today.plusDays(1),
      today.plusDays(2),
      today.plusDays(4),
    ]);
  });
}
