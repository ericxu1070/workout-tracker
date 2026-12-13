import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/stretch/stretch_routine.dart';

import 'harness.dart';
import 'sweep.dart';

void main() {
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
