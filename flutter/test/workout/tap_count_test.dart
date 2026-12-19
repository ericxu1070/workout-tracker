import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/workout/format.dart';

import 'harness.dart';

/// What the lifter does at each set: weight and reps by exercise id and set.
typedef Done = (int, int) Function(Exercise ex, int set);

/// A 5-exercise day of 3 sets each: the full-body split's four and a lat
/// pulldown, each at a starting weight.
Host fiveByThree() {
  final h = gzclp();
  h.seed(Commands.copySplit(h.state, 'full_body', 'Five'));
  final id = h.state.customPrograms.keys.single;
  h.seed(Commands.chooseProgram(h.state, id));
  h.seed(Commands.addSplitExercise(h.state, id, 'a', 'Lat pulldown'));
  const start = {
    'squat': 135,
    'bench': 95,
    'barbell_row': 95,
    'face_pull': 40,
    'lat_pulldown': 100,
  };
  for (final d in h.state.program.days) {
    for (final ex in h.state.exercisesOf(d)) {
      if (ex.weight == null) {
        h.seed(Commands.startingWeight(h.state, ex, start[ex.id] ?? 50));
      }
    }
  }
  return h;
}

/// The lifter's habits: rows 10 lb over the program, bench one rep short
/// and face pulls two short from set 2 on, the pulldown dropped 10 lb after
/// set 1. Everything else as the program says.
(int, int) habits(Exercise ex, int i) {
  final w = ex.weight!, r = ex.scheme.reps;
  return switch (ex.id) {
    'barbell_row' => (w + 10, r),
    'bench' when i == 3 => (w, r - 1),
    'face_pull' when i >= 2 => (w, r - 2),
    'lat_pulldown' when i >= 2 => (w - 10, r),
    _ => (w, r),
  };
}

List<Exercise> day(Host h) => [
  for (final ex in h.state.sessionExercises()) h.prefs.plates.prescribe(ex),
];

void seedWorkout(Host h, Done done) {
  h.seed(Commands.start(h.state, h.clock));
  for (final ex in day(h)) {
    for (var i = 1; i <= ex.scheme.sets; i++) {
      final (w, r) = done(ex, i);
      h.wait(60);
      h.seed(Commands.logSet(h.state, ex, i, r, w, h.clock, h.restTargets));
    }
  }
  h.seed(Commands.end(h.state, h.clock, null));
  h.wait(7 * 86400);
}

/// Logs [ex]'s set [i] at [weight] × [reps] the way a lifter taps: a field
/// that already shows the number is left alone; else the cheaper of the
/// current set's step chips (one tap each) and typing (a tap on the field,
/// a delete per character of text in it, a key per digit; placeholder text
/// needs no delete). Then the check. Returns the taps.
Future<int> logLikeALifter(
  WidgetTester tester,
  Host h,
  Exercise ex,
  int i,
  int weight,
  int reps,
) async {
  var taps = 0;
  final name = '${ex.name} set $i';
  for (final (field, want, unit) in [
    ('weight', weight, h.state.step(ex.id).abs()),
    ('reps', reps, 1),
  ]) {
    final f = tester.widget<NumberField>(
      find.byWidgetPredicate(
        (w) => w is NumberField && w.label == '$name $field',
      ),
    );
    final shown = f.value.isEmpty ? f.placeholder : f.value;
    if (shown == '$want') continue;
    final typing = 1 + f.value.length + '$want'.length;
    final have = int.tryParse(shown);
    final delta = have == null ? 0 : want - have;
    final up = field == 'weight'
        ? 'Add $unit lb to $name'
        : 'One rep more, $name';
    final down = field == 'weight'
        ? 'Take $unit lb off $name'
        : 'One rep fewer, $name';
    final chip = delta > 0 ? up : down;
    final steps = delta.abs() ~/ unit;
    if (have != null &&
        delta % unit == 0 &&
        steps < typing &&
        find.bySemanticsLabel(chip).evaluate().isNotEmpty) {
      for (var k = 0; k < steps; k++) {
        await tapLabel(tester, chip);
      }
      taps += steps;
    } else {
      await type(tester, '$name $field', '$want');
      taps += typing;
    }
  }
  h.wait(300);
  await tester.pump(const Duration(seconds: 1));
  await tapWrite(tester, 'Log $name');
  return taps + 1;
}

void main() {
  testWidgets('a 5-exercise, 3-set workout: taps to log every set and end', (
    tester,
  ) async {
    final h = fiveByThree();
    final first = h.state.nextDay.id;
    seedWorkout(h, habits);
    while (h.state.nextDay.id != first) {
      seedWorkout(h, (ex, i) => (ex.weight!, ex.scheme.reps));
    }
    h.seed(Commands.start(h.state, h.clock));
    await open(tester, h);
    final per = <String, int>{};
    for (final ex in day(h)) {
      for (var i = 1; i <= ex.scheme.sets; i++) {
        final (w, r) = habits(ex, i);
        per[ex.id] =
            (per[ex.id] ?? 0) + await logLikeALifter(tester, h, ex, i, w, r);
        final logged = h.state.active!.sets.values.last.event;
        expect((logged.weight, logged.actualReps), (w, r), reason: '$ex $i');
      }
    }
    h.wait(300);
    await tester.pump(const Duration(seconds: 1));
    await tapText(tester, 'End workout');
    final taps = per.values.reduce((a, b) => a + b) + 1;
    expect(h.state.active, isNull);
    expect(per, {
      'squat': 3,
      'bench': 4,
      'barbell_row': 5,
      'face_pull': 5,
      'lat_pulldown': 5,
    });
    expect(taps, 23);
    await close(tester);
  });
}
