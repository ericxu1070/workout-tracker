import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/form_view.dart';

import '../form_ui/figure_ready.dart';
import '../history/fixtures.dart';
import 'exercises_test.dart' show exercisesOf;

/// Opens Exercises, tall enough that rows show under the muscle map, and
/// waits, in real time, for each figure on screen to be ready; expects them
/// ready in the order they sit, top row first.
Future<void> fillsTopDown(WidgetTester tester) async {
  surface(tester, 360, 1600);
  await tester.pumpWidget(app(exercisesOf(recorder())));
  final rows = [
    for (final view in tester.widgetList<FormView>(find.byType(FormView)))
      view.id,
  ];
  final filled = <String>[];
  final clock = Stopwatch()..start();
  await tester.runAsync(() async {
    while (filled.length < rows.length && clock.elapsed.inSeconds < 60) {
      filled.addAll(
        rows.where((id) => !filled.contains(id) && Motions.ready(id) != null),
      );
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  });
  expect(rows.length, greaterThan(2));
  expect(filled, rows);
}

void main() {
  solvedApart();
  tearDown(() => Figure.shape = 'male');

  testWidgets('the figures on screen fill from the top row down', fillsTopDown);

  testWidgets('the figures fill from the top row down once a body not yet '
      'read is read', (tester) async {
    Figure.shape = 'female';
    await fillsTopDown(tester);
  });
}
