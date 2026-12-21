import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/predict.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/workout/format.dart';

import 'harness.dart';

List<Exercise> _day(Host h) => [
  for (final ex in h.state.sessionExercises()) h.prefs.plates.prescribe(ex),
];

Guess _guess(Host h, Exercise ex, int i) => predictSet(h.state, ex, i);

/// Logs set [i] of [ex] at [weight] (its guess when null) and [reps].
void _log(Host h, Exercise ex, int i, int reps, [int? weight]) {
  h.wait(60);
  h.seed(
    Commands.logSet(
      h.state,
      ex,
      i,
      reps,
      weight ?? _guess(h, ex, i).weight!,
      h.clock,
      h.restTargets,
    ),
  );
}

/// A whole workout of the next day, each set as [done] gives it (weight
/// null for its guess), else its guess; then a day passes.
void _workout(Host h, [(int?, int)? Function(Exercise, int)? done]) {
  h.seed(Commands.start(h.state, h.clock));
  for (final ex in _day(h)) {
    for (var i = 1; i <= ex.scheme.sets; i++) {
      final (w, r) = done?.call(ex, i) ?? (null, _guess(h, ex, i).reps);
      _log(h, ex, i, r, w);
    }
  }
  h.seed(Commands.end(h.state, h.clock, null));
  h.wait(86400);
}

String _typed(WidgetTester tester, String label) => tester
    .widget<NumberField>(
      find.byWidgetPredicate((w) => w is NumberField && w.label == label),
    )
    .value;

void main() {
  test('a set guesses the program weight and the target reps', () {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final t2 = _day(h).firstWhere((e) => e.tier == Tier.t2);
    for (var i = 1; i <= t2.scheme.sets; i++) {
      expect(_guess(h, t2, i), (weight: t2.weight, reps: t2.scheme.reps));
    }
  });

  test('after a short set, the next guesses its reps at its weight', () {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final t2 = _day(h).firstWhere((e) => e.tier == Tier.t2);
    _log(h, t2, 1, 8);
    expect(_guess(h, t2, 2), (weight: t2.weight, reps: 8));
    _log(h, t2, 2, 7, t2.weight! - 10);
    expect(_guess(h, t2, 3), (weight: t2.weight! - 10, reps: 7));
  });

  test('after a single, the next guesses the target, not another single', () {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final t2 = _day(h).firstWhere((e) => e.tier == Tier.t2);
    _log(h, t2, 1, 1);
    expect(_guess(h, t2, 2), (weight: t2.weight, reps: t2.scheme.reps));
  });

  test('a weight done in place of the same program weight comes back', () {
    final h = gzclp();
    Exercise t3(Host h) => h.state
        .exercisesOf(h.state.nextDay)
        .firstWhere((e) => e.tier == Tier.t3);
    final first = t3(h);
    final lighter = first.weight! - 10;
    _workout(
      h,
      (ex, i) => ex.id == first.id ? (lighter, ex.scheme.reps) : null,
    );
    _workout(h);
    h.seed(Commands.start(h.state, h.clock));
    final again = _day(h).firstWhere((e) => e.tier == Tier.t3);
    expect(again.id, first.id);
    expect(again.weight, first.weight);
    expect(_guess(h, again, 1).weight, lighter);
    _log(h, again, 1, again.scheme.reps, again.weight);
    expect(_guess(h, again, 2).weight, again.weight);
  });

  test('the AMRAP set guesses the target, even after a short set', () {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final t1 = _day(h).firstWhere((e) => e.tier == Tier.t1);
    final last = t1.scheme.sets;
    expect(_guess(h, t1, last).reps, t1.scheme.reps);
    for (var i = 1; i < last; i++) {
      _log(h, t1, i, t1.scheme.reps - 1);
    }
    expect(_guess(h, t1, last).reps, t1.scheme.reps);
  });

  test('an exercise with no weight guesses none', () {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final ex = _day(h).first;
    final none = Exercise(ex.id, ex.name, ex.tier, ex.scheme, null);
    expect(predictSet(h.state, none, 1).weight, isNull);
  });

  testWidgets('an unlogged set shows its guess in gray, one tap logs it, and '
      'a number typed over it needs no clearing', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await open(tester, h);
    final t2 = _day(h).firstWhere((e) => e.tier == Tier.t2);
    final name = t2.name;
    expect(_typed(tester, '$name set 1 weight'), '');
    expect(shownNumber(tester, '$name set 1 weight'), '${t2.weight}');
    expect(shownNumber(tester, '$name set 1 reps'), '${t2.scheme.reps}');
    h.wait(60);
    final want = lines(
      Commands.logSet(
        h.state,
        t2,
        1,
        t2.scheme.reps,
        t2.weight!,
        h.clock,
        h.restTargets,
      ),
    );
    await tapWrite(tester, 'Log $name set 1');
    expect(h.batches.last, want);
    await tapText(tester, 'Good');
    await type(tester, '$name set 2 reps', '8');
    h.wait(60);
    await tapWrite(tester, 'Log $name set 2');
    expect(h.state.active!.at(t2, 2)!.event.count, 8);
    expect(shownNumber(tester, '$name set 3 reps'), '8');
    await close(tester);
  });

  testWidgets('the current set steps its weight by the plate step and its '
      'reps by one', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await open(tester, h);
    final t1 = _day(h).firstWhere((e) => e.tier == Tier.t1);
    final step = h.state.step(t1.id);
    final name = '${t1.name} set 1';
    await tapLabel(tester, 'Add $step lb to $name');
    await tapLabel(tester, 'Add $step lb to $name');
    await tapLabel(tester, 'Take $step lb off $name');
    await tapLabel(tester, 'One rep fewer, $name');
    expect(_typed(tester, '$name weight'), '${t1.weight! + step}');
    expect(_typed(tester, '$name reps'), '${t1.scheme.reps - 1}');
    expect(shownNumber(tester, '${t1.name} set 2 weight'), '${t1.weight}');
    h.wait(60);
    await tapWrite(tester, 'Log $name');
    final set = h.state.active!.sets.values.single.event;
    expect((set.weight, set.count), (t1.weight! + step, t1.scheme.reps - 1));
    expect(find.bySemanticsLabel('Add $step lb to $name'), findsNothing);
    expect(
      find.bySemanticsLabel('Add $step lb to ${t1.name} set 2'),
      findsOneWidget,
    );
    await close(tester);
  });
}
