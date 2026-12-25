import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/format.dart';

final _thursday = Day(2030, 3, 14);

SetLogged _set(String exercise, int i) => SetLogged(
  sessionId: 's',
  exercise: exercise,
  tier: 'custom',
  stage: '3x5',
  setIndex: i,
  targetReps: 5,
  actualReps: 5,
  targetWeight: 0,
  weight: 135,
  amrap: false,
);

AppState _week(List<String> exercises) {
  final program = Programs.all.first;
  return AppState(
    sessions: [
      for (var d = 0; d < 3; d++)
        SessionRecord(
          'w$d',
          program,
          program.days.first,
          Stamp(Day(2030, 3, 11 + d), 12 * 3600, -7 * 3600),
          3600,
          [
            for (final e in exercises)
              for (var i = 1; i <= 3; i++) _set(e, i),
          ],
        ),
    ],
  );
}

void main() {
  test('Pelland 2026: three workouts of 3 x 5 bench read chest 9 sets, '
      'triceps and delts 4.5', () {
    final state = _week(['bench']);
    final rows = setsShade(state, _thursday).rows;
    expect(rows, [
      ('Chest', '9${nb}sets'),
      ('Front and side delts', '4.5${nb}sets'),
      ('Triceps', '4.5${nb}sets'),
    ]);
    final groups = weeklyMuscleGroupSets(state, _thursday);
    expect(groups[MuscleGroup.chest], 9);
    expect(groups[MuscleGroup.shoulders], 4.5);
    expect(groups[MuscleGroup.arms], 4.5);
    expect(groups[MuscleGroup.legs], 0);
  });

  test('a deadlift counts for Back and Legs, and helps Arms', () {
    final groups = weeklyMuscleGroupSets(_week(['deadlift']), _thursday);
    expect(groups[MuscleGroup.pull], 9);
    expect(groups[MuscleGroup.legs], 9);
    expect(groups[MuscleGroup.arms], 4.5);
  });

  test("each group's count in History lies between its muscles' largest "
      'count on the Muscles card and their sum', () {
    final state = _week(['bench', 'squat', 'deadlift', 'barbell_row', 'ohp']);
    final (from, to) = muscleWindow(_thursday, MuscleSpan.week);
    final work = state.muscleWork(from, to);
    final groups = weeklyMuscleGroupSets(state, _thursday);
    for (final g in MuscleGroup.values) {
      final loads = [
        for (final MapEntry(key: m, value: w) in work.entries)
          if (MuscleGroup.ofMuscle(m) == g) w.load,
      ];
      final sum = loads.fold(0.0, (a, b) => a + b);
      final most = loads.fold(0.0, (a, b) => a > b ? a : b);
      expect(groups[g], inInclusiveRange(most, sum), reason: g.label);
    }
    expect(groups[MuscleGroup.chest], work[Muscle.chest]!.load);
  });

  test('half sets are written to the half', () {
    expect(halfSets(1), '1${nb}set');
    expect(halfSets(0.5), '0.5${nb}sets');
    expect(halfSets(4.5), '4.5${nb}sets');
    expect(half(12), '12');
    expect(half(1234.5), '1,234.5');
  });
}
