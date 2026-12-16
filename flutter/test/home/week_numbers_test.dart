import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/ui/format.dart';
import 'package:repsilon/home/week_numbers.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

final program = Programs.of(Programs.gzclp);

Stamp at(int day, [int hour = 18]) =>
    Stamp(Day(2030, 3, day), hour * 3600, -8 * 3600);

SetLogged set(
  String id,
  String exercise,
  int weight,
  int reps, {
  int setIndex = 0,
  int? sets,
  double? bodyweightLb,
}) => SetLogged(
  sessionId: id,
  exercise: exercise,
  tier: 't1',
  stage: '5x3',
  setIndex: setIndex,
  targetReps: reps,
  actualReps: reps,
  targetWeight: weight,
  weight: weight,
  amrap: false,
  sets: sets,
  bodyweightLb: bodyweightLb,
);

SessionRecord workout(String id, int day, List<SetLogged> sets) =>
    SessionRecord(id, program, program.days.first, at(day), 3600, sets);

void main() {
  final thursday = Day(2030, 3, 14);

  test('counts this week\'s done sets, volume and days', () {
    final state = AppState(
      sessions: [
        workout('last week', 8, [set('last week', 'squat', 200, 5)]),
        workout('mon', 11, [
          set('mon', 'squat', 200, 5),
          set('mon', 'squat', 200, 0, setIndex: 1),
          set('mon', 'bench', 100, 10, sets: 3),
        ]),
        workout('wed', 13, [set('wed', 'squat', 205, 5)]),
      ],
    );
    final n = state.weekNumbers(thursday);
    expect(n.sets, 5);
    expect(n.volume, 200 * 5 + 100 * 10 * 3 + 205 * 5);
    expect(n.days, {Day(2030, 3, 11), Day(2030, 3, 13)});
  });

  test("a bodyweight set's volume is its exact load times its reps", () {
    final state = AppState(
      sessions: [
        workout('mon', 11, [set('mon', 'crunch', 0, 15, bodyweightLb: 51.0)]),
      ],
    );
    expect(state.weekNumbers(thursday).volume.round(), 230);
  });

  test('a record beats the best estimate of earlier workouts and of the '
      'sets before it in its own', () {
    final state = AppState(
      sessions: [
        workout('first', 4, [
          set('first', 'squat', 200, 5),
          set('first', 'squat', 210, 5, setIndex: 1),
        ]),
        workout('mon', 11, [
          set('mon', 'squat', 215, 5),
          set('mon', 'squat', 215, 5, setIndex: 1),
          set('mon', 'squat', 220, 5, setIndex: 2),
          set('mon', 'bench', 100, 5),
        ]),
      ],
    );
    expect(state.weekNumbers(Day(2030, 3, 4)).records, 0);
    expect(state.weekNumbers(thursday).records, 2);
  });

  test('a hold is a record when no earlier hold is as heavy and as long', () {
    SetLogged hold(String id, int seconds, int i) => SetLogged(
      sessionId: id,
      exercise: 'plank',
      tier: 'custom',
      stage: '',
      setIndex: i,
      targetReps: 0,
      actualReps: 0,
      targetWeight: 0,
      weight: 0,
      amrap: false,
      seconds: seconds,
      targetSeconds: seconds,
    );
    final state = AppState(
      sessions: [
        workout('a', 4, [hold('a', 60, 0)]),
        workout('b', 11, [hold('b', 50, 0), hold('b', 70, 1)]),
      ],
    );
    expect(state.weekNumbers(thursday).records, 1);
  });

  test('an empty log has nothing this week and no workout today', () {
    final n = AppState().weekNumbers(thursday);
    expect((n.sets, n.volume, n.records), (0, 0.0, 0));
    expect(n.days, isEmpty);
    expect(AppState().workoutsOn(thursday), isEmpty);
  });

  test('a workout started today counts as trained once it ends', () {
    final state = AppState(
      sessions: [
        workout('today', 14, [set('today', 'squat', 200, 5)]),
      ],
    );
    expect(state.workoutsOn(thursday).map((s) => s.id), ['today']);
    expect(state.workoutsOn(Day(2030, 3, 15)), isEmpty);
  });

  test('numbers keep their unit on their line', () {
    expect(thousands(1234567), '1,234,567');
    expect(thousands(-1000), '-1,000');
    expect(thousands(999), '999');
    expect(plural(1, 'set'), '1\u00a0set');
    expect(plural(1200, 'set'), '1,200\u00a0sets');
  });
}
