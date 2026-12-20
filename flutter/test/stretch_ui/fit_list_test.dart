import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/stretch_ui/stretch_screen.dart';

import 'harness.dart';
import 'sweep.dart';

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

  testWidgets('a learned default fits every width and text size (ADR 100)', (
    tester,
  ) async {
    await sweep(
      tester,
      StretchScreen(
        state: state,
        today: today,
        defaultId: 'limber-11',
        usual: true,
        onStart: (_) {},
        onOpen: (_) {},
        onNewRoutine: (_) {},
      ),
    );
  });
}
