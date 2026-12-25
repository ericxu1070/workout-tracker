import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';

final d0 = Day(2030, 3, 11);
Stamp at(int m) => Stamp(d0, 8 * 3600 + m * 60, -8 * 3600);
Store begin() =>
    Store()..dispatch(at(0), (s) => Commands.startProgram(s, const {}));
Store reopen(Store s) => Store([...s.bytes]);
int? tested(AppState s, String id) =>
    switch (s.exerciseLogs().where((l) => l.id == id).firstOrNull) {
      null => null,
      final l => testedMax(l)?.lb,
    };
List<String> lines(Store s, String type) => const LineSplitter()
    .convert(utf8.decode(s.bytes))
    .where((l) => l.contains('"type":"$type"'))
    .toList();

void main() {
  Store record(
    String name,
    int reps, {
    int sets = 1,
    int? right,
    bool max = true,
    int w = 300,
  }) => begin()
    ..dispatch(
      at(5),
      (s) => Commands.quickLog(
        s,
        name,
        sets,
        reps,
        w,
        at(5),
        right: right,
        maxAttempt: max,
      ),
    );

  test('Record a max counts, also after a reopen and a restore', () {
    final s = record('Squat', 1);
    expect(
      lines(s, 'one_off').single,
      endsWith('"actual_reps":1,"weight":300,"max_attempt":true}'),
    );
    expect(tested(s.state, 'squat'), 300);
    expect(tested(reopen(s).state, 'squat'), 300);
  });
  test(
    'not for more reps, an ordinary quick log, a hold, or 1 left and 3 right',
    () {
      expect(
        lines(record('Squat', 2), 'one_off').single,
        isNot(contains('max_attempt')),
      );
      final plain = record('Squat', 1, max: false);
      expect(
        lines(plain, 'one_off').single,
        endsWith('"actual_reps":1,"weight":300}'),
      );
      expect(tested(plain.state, 'squat'), isNull);
      final side = begin().state.moves.values.firstWhere(
        (m) =>
            begin().state.builtins.oneSided(m.id) &&
            !begin().state.builtins.hold(m.id),
      );
      expect(
        lines(record(side.name, 1, right: 3), 'one_off').single,
        isNot(contains('max_attempt')),
      );
      expect(tested(record(side.name, 1, right: 1).state, side.id), 300);
      final hold = record('Plank', 1);
      expect(tested(hold.state, 'plank'), isNull);
    },
  );
  test('Undo clears it, delete clears only it', () {
    final s = record('Squat', 1);
    s.dispatch(
      at(9),
      (x) => Commands.quickLog(x, 'Squat', 1, 1, 310, at(9), maxAttempt: true),
    );
    final ids = s.state.oneOffs.keys.toList();
    s.dispatch(at(10), (x) => Commands.delete(x, WorkoutDeletion(ids[1])));
    expect(tested(s.state, 'squat'), 300);
    s.dispatch(
      at(11),
      (x) =>
          Commands.delete(x, ExerciseDeletion(ids[0], 'squat', Tier.custom.id)),
    );
    expect(tested(s.state, 'squat'), isNull);
    expect(tested(reopen(s).state, 'squat'), isNull);
  });
  test('merging an exercise into another keeps the mark', () {
    final s = record('Squat', 1);
    s.dispatch(
      at(20),
      (_) => [ExerciseRemap(from: 'squat', to: 'front_squat')],
    );
    expect(tested(s.state, 'front_squat'), 300);
    expect(lines(s, 'one_off').single, contains('"max_attempt":true'));
  });
}
