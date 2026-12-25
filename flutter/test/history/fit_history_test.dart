import 'package:flutter_test/flutter_test.dart';

import '../stretch_ui/sweep.dart';
import 'fixtures.dart';
import 'history_test.dart' show historyOf, sessionOf;

Future<void> Function() view(WidgetTester tester, String label) => () async {
  await tester.tapAt(tester.getCenter(find.text(label).first));
  await tester.pumpAndSettle();
};

void main() {
  testWidgets('History Week fits every width and text size', (tester) async {
    await sweep(tester, historyOf(recorder(), FakePick(null)));
  });

  testWidgets('History Month fits every width and text size', (tester) async {
    await sweep(
      tester,
      historyOf(recorder(), FakePick(null)),
      prepare: view(tester, 'Month'),
    );
  });

  testWidgets('History All fits every width and text size', (tester) async {
    await sweep(
      tester,
      historyOf(recorder(), FakePick(null)),
      prepare: view(tester, 'All'),
      mayCut: {'Search workouts'},
    );
  });

  testWidgets('a workout page fits every width and text size', (tester) async {
    await sweep(tester, sessionOf(recorder(), 'run1', FakePick(null)));
  });

  testWidgets('a top-sets workout fits every width and text size', (
    tester,
  ) async {
    await sweep(tester, sessionOf(recorder(), 'top1', FakePick(null)));
  });
}
