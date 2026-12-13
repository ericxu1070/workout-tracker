import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch_ui/player_screen.dart';
import 'package:repsilon/stretch_ui/routine_screen.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';

import 'harness.dart';

const scales = [1.0, 1.2, 1.4, 1.6, 1.8, 2.0];
const densities = [2.0, 3.0];

/// Lays [screen] out at every width from 320 to 440 dp at each text scale
/// and density, after [prepare], and fails on any overflow, any text cut
/// short, any word broken inside itself, or any text past the screen's
/// edges.
Future<void> sweep(
  WidgetTester tester,
  Widget screen, {
  Future<void> Function()? prepare,
}) async {
  addTearDown(tester.view.reset);
  var first = true;
  for (final density in densities) {
    for (var width = 320; width <= 440; width++) {
      for (final scale in scales) {
        final at = '$width dp, ${scale}x text, ${density}x density';
        tester.view
          ..devicePixelRatio = density
          ..physicalSize = Size(width * density, 800 * density);
        await tester.pumpWidget(
          app(screen, width: width.toDouble(), scale: scale),
        );
        if (first) {
          first = false;
          await prepare?.call();
        }
        await whole(tester);
        expect(tester.takeException(), isNull, reason: at);
        for (final e in find.byType(RichText).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          if (!p.attached || !p.hasSize) continue;
          final text = p.text.toPlainText();
          final why = '"$text" at $at';
          expect(p.didExceedMaxLines, isFalse, reason: 'cut: $why');
          expect(
            p.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(p.size.width + 0.5),
            reason: 'word broken: $why',
          );
          if (Scrollable.maybeOf(e)?.position.axis == Axis.horizontal) continue;
          final box = MatrixUtils.transformRect(
            p.getTransformTo(null),
            Offset.zero & p.size,
          );
          expect(box.left, greaterThanOrEqualTo(-0.5), reason: 'left: $why');
          expect(
            box.right,
            lessThanOrEqualTo(width + 0.5),
            reason: 'right: $why',
          );
        }
      }
    }
  }
}

Widget player(StretchRoutine routine) => StretchPlayerScreen(
  routine: routine,
  coach: FakeCoach(),
  now: () => now,
  onBack: () {},
  onFinish: (_) {},
  onLeave: (_) {},
);

void main() {
  testWidgets('the Stretching page fits every width and text size', (
    tester,
  ) async {
    await sweep(
      tester,
      StretchScreen(
        state: state,
        today: today,
        defaultId: 'athletics_dynamic',
        onStart: (_) {},
        onOpen: (_) {},
        onNewRoutine: (_) {},
      ),
    );
  });

  for (final (name, routine, editing) in [
    ('a built-in routine', StretchRoutines.athleticsDynamic(), false),
    ('a custom routine', state.customStretches['evening']!, false),
    ('a custom routine in edit mode', state.customStretches['evening']!, true),
  ]) {
    testWidgets('$name page fits every width and text size', (tester) async {
      await sweep(
        tester,
        StretchRoutineScreen(
          routine: routine,
          editing: editing,
          onBack: () {},
          onStart: () {},
          onDuplicate: () {},
          onEdit: (_) {},
        ),
      );
    });
  }

  for (final (name, editing, open) in [
    ('the hold sheet', false, '10 sec'),
    ('the Add move sheet', false, 'Add move'),
    ('the rename sheet', true, 'Name'),
    ('the delete sheet', true, 'Delete routine'),
  ]) {
    testWidgets('$name fits every width and text size', (tester) async {
      await sweep(
        tester,
        StretchRoutineScreen(
          routine: state.customStretches['evening']!,
          editing: editing,
          onBack: () {},
          onStart: () {},
          onDuplicate: () {},
          onEdit: (_) {},
        ),
        prepare: () async {
          await tester.tap(find.text(open));
          await tester.pumpAndSettle();
        },
      );
    });
  }

  testWidgets('the player fits every width and text size', (tester) async {
    await sweep(
      tester,
      player(StretchRoutines.athleticsDynamic()),
      prepare: () async {
        await tester.pump();
        await run(tester, 10600);
      },
    );
  });

  testWidgets('Routine done fits every width and text size', (tester) async {
    await sweep(
      tester,
      player(state.customStretches['evening']!),
      prepare: () async {
        await tester.pump();
        await run(tester, 9000);
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.bySemanticsLabel('Next move'));
          await tester.pump();
        }
      },
    );
  });
}
