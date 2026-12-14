import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch/stretch_writes.dart';
import 'package:repsilon/stretch_ui/routine_screen.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';

final edits = <StretchEdit>[];
final taps = <String>[];

Future<void> show(
  WidgetTester tester,
  StretchRoutine routine, {
  bool editing = false,
}) async {
  edits.clear();
  taps.clear();
  surface(tester, 360, 2000);
  await tester.pumpWidget(
    app(
      StretchRoutineScreen(
        routine: routine,
        editing: editing,
        onBack: () => taps.add('Back'),
        onStart: () => taps.add('Start'),
        onDuplicate: () => taps.add('Duplicate'),
        onEdit: edits.add,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

StretchRoutine get evening => state.customStretches['evening']!;

void main() {
  testWidgets('a built-in routine shows what it is for and duplicates', (
    tester,
  ) async {
    await show(tester, StretchRoutines.of('desk-reset', null, today));
    expect(find.text('Desk reset'), findsOneWidget);
    expect(find.text('Goal'), findsOneWidget);
    expect(find.text('When'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    await tester.tap(find.text('Duplicate routine'));
    await tester.tap(find.text('Start routine'));
    await tester.tap(find.bySemanticsLabel('Back'));
    expect(taps, ['Duplicate', 'Start', 'Back']);
  });

  testWidgets('R15: a move name never touches its hold, at every width from '
      '320 to 440 dp and 100% and 200% text', (tester) async {
    final desk = StretchRoutines.of('desk-reset', null, today);
    for (final scale in [1.0, 2.0]) {
      for (var width = 320.0; width <= 440; width += 4) {
        surface(tester, width, 3000);
        await tester.pumpWidget(
          app(
            StretchRoutineScreen(
              routine: desk,
              onBack: () {},
              onStart: () {},
              onDuplicate: () {},
              onEdit: (_) {},
            ),
            width: width,
            scale: scale,
          ),
        );
        await tester.pump();
        for (final m in desk.moves) {
          final name = tester.getRect(find.text(m.name).last);
          final hold = tester.getRect(find.text('${m.holdSec} sec').last);
          if (hold.top < name.bottom && hold.bottom > name.top) {
            expect(
              hold.left - name.right,
              greaterThanOrEqualTo(Space.sm),
              reason: '${m.name} at $width dp, $scale',
            );
          }
        }
      }
    }
  });

  testWidgets('a custom move row sets its hold in 5 s steps', (tester) async {
    await show(tester, evening);
    await tester.tap(find.text('10 sec'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Increase hold time'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Increase hold time'));
    await tester.pump();
    await tester.tap(find.text('Save hold'));
    await tester.pumpAndSettle();
    expect(edits.single, isA<SetHold>());
    final hold = edits.single as SetHold;
    expect((hold.index, hold.sec), (0, 20));
  });

  testWidgets('Add move adds the move tapped', (tester) async {
    await show(tester, evening);
    await tester.tap(find.text('Add move'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Butterfly stretch'));
    await tester.pumpAndSettle();
    expect((edits.single as AddMove).move, 'hips_butterfly');
  });

  testWidgets('Edit renames, removes, moves and deletes', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, evening);
    await tester.tap(find.text('Edit'));
    await tester.pump();
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Start routine'), findsNothing);

    await tester.tap(find.text('Name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Night');
    await tester.pump();
    await tester.tap(find.text('Save name'));
    await tester.pumpAndSettle();
    expect((edits.last as RenameRoutine).name, 'Night');

    await tester.tap(find.bySemanticsLabel('Remove Doorway chest stretch'));
    await tester.pump();
    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect((edits.last as RemoveMove).index, 1);

    final grip = tester.semantics.find(
      find.bySemanticsLabel('Reorder Doorway chest stretch'),
    );
    grip.owner!.performAction(
      grip.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: 'Move down'),
      ),
    );
    final moved = edits.last as MoveMove;
    expect((moved.from, moved.to), (1, 2));

    await tester.drag(
      find.bySemanticsLabel('Reorder Pigeon pose').first,
      const Offset(0, 80),
    );
    await tester.pump();
    final dragged = edits.last as MoveMove;
    expect(dragged.from, 0);
    expect(dragged.to, greaterThan(0));

    await tester.tap(find.text('Delete routine'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Evening?'), findsOneWidget);
    await tester.tap(find.text('Delete routine').last);
    await tester.pumpAndSettle();
    expect(edits.last, isA<DeleteRoutine>());
    handle.dispose();
  });
}
