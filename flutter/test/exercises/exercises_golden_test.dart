import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/library.dart' show FilterPills;
import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/history/charts.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/muscles.dart';

import '../history/fixtures.dart';
import '../history/shots.dart';
import 'exercises_test.dart'
    show bodyWeightOf, exercisesOf, liftOf, tapSegment, unweighed;
import 'muscle_rows_test.dart' show mapOf, spot;

Future<void> tapMuscle(WidgetTester tester, Muscle m, {bool rear = false}) {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
  return tester.tapAt(spot(tester, mapOf('Muscles worked'), m, rear: rear));
}

/// Scrolls the filter row to its end, which shows All types, and taps it.
Future<void> pickType(WidgetTester tester) async {
  await tester.drag(
    find.descendant(
      of: find.byType(FilterPills),
      matching: find.byType(Scrollable),
    ),
    const Offset(-1000, 0),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('All types'));
}

void main() {
  setUp(() {
    ExercisesFind.query = '';
    ExercisesFind.filter = const LibraryFilter();
  });

  golden('exercises', () => exercisesOf(recorder()), grow: false);
  golden(
    'exercises-type-sheet',
    () => exercisesOf(recorder()),
    grow: false,
    prepare: (tester) => pickType(tester),
  );
  golden(
    'exercises-isometric',
    () => exercisesOf(recorder()),
    grow: false,
    prepare: (tester) async {
      await pickType(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Isometric').last);
    },
  );
  golden('exercises-empty', () => exercisesOf(empty()), grow: false);
  golden(
    'exercises-muscle-tap',
    () => exercisesOf(recorder()),
    grow: false,
    prepare: (tester) => tapMuscle(tester, Muscle.hamstrings, rear: true),
  );
  golden('lift-squat', () => liftOf(recorder(), 'squat'));
  golden(
    'lift-squat-percentile',
    () => liftOf(recorder(), 'squat'),
    prepare: (tester) =>
        tester.tapAt(tester.getCenter(find.text('Percentile').first)),
  );
  golden(
    'lift-squat-muscle-tap',
    () => liftOf(recorder(), 'squat'),
    prepare: (tester) => tapMuscle(tester, Muscle.adductors),
  );
  golden(
    'lift-squat-3d',
    () => liftOf(recorder(), 'squat'),
    prepare: (tester) => tester.tap(find.bySemanticsLabel('Show Squat in 3D')),
    grow: false,
  );
  golden(
    'lift-squat-unweighed-relative',
    () => liftOf(unweighed(), 'squat'),
    prepare: (tester) => tapSegment(tester, 'Per body weight'),
  );
  golden(
    'lift-squat-unweighed-percentile',
    () => liftOf(unweighed(), 'squat'),
    prepare: (tester) => tapSegment(tester, 'Percentile'),
  );
  golden('lift-push-up', () => liftOf(recorder(), 'push_up'));
  golden('lift-dumbbell-row', () => liftOf(recorder(), 'dumbbell_row'));
  golden('lift-unlogged', () => liftOf(recorder(), 'face_pull'));
  golden('lift-added', () => liftOf(recorder(), 'trap_bar_deadlift'));
  golden('lift-assisted-pull-up', () => liftOf(recorder(), 'assisted_pull_up'));
  golden('body-weight', () => bodyWeightOf(recorder()));
  golden(
    'body-weight-picked',
    () => bodyWeightOf(recorder()),
    prepare: (tester) {
      final chart = find.byType(ChartPick).first;
      final pick = tester.widget<ChartPick>(chart);
      final box = tester.getRect(chart);
      return tester.tapAt(
        Offset(box.left + pick.xAt(pick.count ~/ 2, box.width), box.center.dy),
      );
    },
  );
  golden('body-weight-empty', () => bodyWeightOf(empty()));
  golden(
    'weigh-in-sheet',
    () => bodyWeightOf(recorder()),
    prepare: (tester) => tester.tap(
      find.byKey(ValueKey('weighIn/${recorder().state.weighIns().last.id}')),
    ),
  );
}
