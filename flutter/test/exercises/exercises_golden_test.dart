import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/history/charts.dart';

import '../history/fixtures.dart';
import '../history/shots.dart';
import 'exercises_test.dart' show bodyWeightOf, exercisesOf, liftOf;

void main() {
  golden('exercises', () => exercisesOf(recorder()), grow: false);
  golden('exercises-empty', () => exercisesOf(empty()), grow: false);
  golden('lift-squat', () => liftOf(recorder(), 'squat'));
  golden(
    'lift-squat-percentile',
    () => liftOf(recorder(), 'squat'),
    prepare: (tester) =>
        tester.tapAt(tester.getCenter(find.text('Percentile').first)),
  );
  golden(
    'lift-squat-3d',
    () => liftOf(recorder(), 'squat'),
    prepare: (tester) => tester.tap(find.bySemanticsLabel('Show Squat in 3D')),
    grow: false,
  );
  golden('lift-push-up', () => liftOf(recorder(), 'push_up'));
  golden('lift-unlogged', () => liftOf(recorder(), 'face_pull'));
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
    prepare: (tester) => tester.tap(find.text('Log weight')),
  );
}
