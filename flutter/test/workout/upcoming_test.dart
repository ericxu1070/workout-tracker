import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/workout/upcoming.dart';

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
  test('upcoming.likely-days: two days apart with fewer than two days', () {
    expect(likelyDays(lifted([]), today, 3), [
      today,
      today.plusDays(2),
      today.plusDays(4),
    ]);
    expect(likelyDays(lifted(back([1])), today, 2), [
      today.plusDays(1),
      today.plusDays(3),
    ]);
  });

  test('upcoming.likely-days: the median gap of the last nine days, counted '
      'on from the last one', () {
    final s = lifted(back([10, 7, 4, 1]));
    expect(likelyDays(s, today, 2), [today.plusDays(2), today.plusDays(5)]);
    final old = lifted(back([60, 50, 40, 24, 21, 18, 15, 12, 9, 6, 3]));
    expect(likelyDays(old, today, 1), [today]);
    final ten = lifted(back([23, 21, 19, 17, 15, 13, 10, 7, 4, 1]));
    expect(likelyDays(ten, today, 2), [today.plusDays(2), today.plusDays(5)]);
  });

  test('upcoming.likely-days: never before today, and today while a workout '
      'runs', () {
    expect(likelyDays(lifted(back([20, 18])), today, 1), [today]);
    expect(likelyDays(lifted(back([6, 3, 0]), open: true), today, 2), [
      today,
      today.plusDays(3),
    ]);
  });

  test('upcoming.likely-days: a program of your own spaces its workouts by '
      'its workouts a week, not every other day', () {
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
    expect(likelyDays(own(2, [1, 3, 5, 6]), today, 3), [
      today,
      today.plusDays(2),
      today.plusDays(4),
    ]);
  });
}
