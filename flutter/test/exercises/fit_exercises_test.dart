import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../history/fixtures.dart';
import '../stretch_ui/sweep.dart';
import 'exercises_test.dart' show bodyWeightOf, exercisesOf, liftOf;

void main() {
  testWidgets('Exercises, searched, fits every width and text size', (
    tester,
  ) async {
    await sweep(
      tester,
      exercisesOf(recorder()),
      prepare: () async {
        await tester.enterText(find.byType(EditableText), 'press');
        await tester.pumpAndSettle();
      },
      mayCut: {'Handstand press'},
    );
  });

  for (final id in ['squat', 'push_up', 'face_pull']) {
    testWidgets('the $id page fits every width and text size', (tester) async {
      await sweep(
        tester,
        liftOf(recorder(), id),
        mayCut: {'Per body weight', 'Percentile', 'Bodyweight factor'},
      );
    });
  }

  testWidgets('Body weight fits every width and text size', (tester) async {
    await sweep(tester, bodyWeightOf(recorder()));
  });
}
