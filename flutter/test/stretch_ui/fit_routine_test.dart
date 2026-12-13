import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:repsilon/stretch_ui/routine_screen.dart';

import 'harness.dart';
import 'sweep.dart';

void main() {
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
}
