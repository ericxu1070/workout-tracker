import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:repsilon/engine/ladders.dart';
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
    );
  });

  testWidgets('Exercises with the muscle map open fits every width and text '
      'size', (tester) async {
    await sweep(
      tester,
      exercisesOf(recorder(), mapOpen: true),
      prepare: () async {
        await tester.scrollUntilVisible(
          find.text('Body weight'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      },
      mayCut: const {'Search exercises'},
    );
  });

  testWidgets('every exercise name shows whole in its row at 320 dp and '
      '200% text', (tester) async {
    surface(tester, 320, 800, density: 3);
    await tester.pumpWidget(app(exercisesOf(recorder()), width: 320, scale: 2));
    await tester.pumpAndSettle();
    final list = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .firstWhere((s) => s.position.axis == Axis.vertical)
        .position;
    final seen = <String>{};
    while (true) {
      seen.addAll(
        expectWhole(
          '${list.pixels} dp down',
          320,
          mayCut: {'Search exercises'},
        ),
      );
      if (list.pixels >= list.maxScrollExtent) break;
      list.jumpTo(math.min(list.pixels + 400, list.maxScrollExtent));
      await tester.pump();
    }
    expect({for (final m in Catalog.all) m.name}.difference(seen), isEmpty);
  });

  testWidgets('every lift page shows whole at 320 dp and 200% text', (
    tester,
  ) async {
    surface(tester, 320, 800, density: 3);
    final names = {for (final m in Catalog.all) m.name};
    for (final m in Catalog.all) {
      await tester.pumpWidget(
        app(liftOf(recorder(), m.id), width: 320, scale: 2),
      );
      await tester.pump();
      await whole(tester);
      final shown = expectWhole(
        m.id,
        320,
        mayCut: {
          for (final e in find.byType(RichText).evaluate())
            (e.widget as RichText).text.toPlainText(),
        }.difference(names),
      );
      expect(shown, contains(m.name));
    }
  });

  testWidgets('every ladder step number shows on one line at 320 dp, at 100% '
      'and 200% text', (tester) async {
    surface(tester, 320, 800, density: 3);
    for (final ladder in Ladders.all) {
      for (final scale in [1.0, 2.0]) {
        await tester.pumpWidget(
          app(liftOf(recorder(), ladder.first), width: 320, scale: scale),
        );
        await tester.pump();
        await whole(tester);
        final steps = find
            .ancestor(
              of: find.text('Learn in this order'),
              matching: find.byType(Column),
            )
            .first;
        for (var i = 1; i <= ladder.length; i++) {
          final p = tester.renderObject<RenderParagraph>(
            find.descendant(of: steps, matching: find.text('$i')),
          );
          final lines = {
            for (final b in p.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: '$i'.length),
            ))
              b.top,
          };
          expect(
            lines,
            hasLength(1),
            reason: '$i in ${ladder.first} at $scale',
          );
        }
      }
    }
  });

  for (final id in ['squat', 'push_up', 'face_pull']) {
    testWidgets('the $id page fits every width and text size', (tester) async {
      await sweep(tester, liftOf(recorder(), id));
    });
  }

  testWidgets('Body weight fits every width and text size', (tester) async {
    await sweep(tester, bodyWeightOf(recorder()));
  });
}
