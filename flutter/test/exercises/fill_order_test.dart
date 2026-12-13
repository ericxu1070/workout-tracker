import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/form_view.dart';

import '../form_ui/figure_ready.dart';
import '../history/fixtures.dart';
import 'exercises_test.dart' show exercisesOf;

void main() {
  solvedApart();

  testWidgets('the figures on screen fill from the top row down', (
    tester,
  ) async {
    surface(tester, 360, 800);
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
  });
}
