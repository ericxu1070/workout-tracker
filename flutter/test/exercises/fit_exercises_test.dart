import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/log/muscles.dart';

import '../history/fixtures.dart';
import '../stretch_ui/sweep.dart';
import 'exercises_test.dart' show bodyWeightOf, exercisesOf, liftOf;

void main() {
  setUp(() {
    ExercisesFind.query = '';
    ExercisesFind.filter = const LibraryFilter();
  });

  testWidgets('Exercises with every filter set, and the Type sheet, fit '
      'every width and text size', (tester) async {
    ExercisesFind.filter = const LibraryFilter(
      muscle: Muscle.abs,
      equipment: Equipment.bodyweight,
      type: MoveType.hold,
    );
    const placeholder = {'Search exercises'};
    await sweep(tester, exercisesOf(recorder()), mayCut: placeholder);
    await sweep(
      tester,
      exercisesOf(recorder()),
      prepare: () async {
        await tester.tap(find.text('Isometric'));
        await tester.pumpAndSettle();
      },
      mayCut: placeholder,
    );
    expect(find.text('Dynamic'), findsOneWidget);
  });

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
