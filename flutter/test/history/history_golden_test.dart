import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';
import 'history_test.dart' show historyOf, sessionOf;
import 'shots.dart';

Future<void> Function(WidgetTester) view(String label) =>
    (tester) => tester.tapAt(tester.getCenter(find.text(label).first));

void main() {
  golden('history-week', () => historyOf(recorder(), FakePick(null)));
  golden(
    'history-month',
    () => historyOf(recorder(), FakePick(null)),
    prepare: view('Month'),
  );
  golden(
    'history-all',
    () => historyOf(recorder(), FakePick(null)),
    prepare: view('All'),
  );
  golden(
    'history-all-empty',
    () => historyOf(empty(), FakePick(null)),
    prepare: view('All'),
  );
  golden('history-week-empty', () => historyOf(empty(), FakePick(null)));
  golden('session', () => sessionOf(recorder(), 'run1', FakePick(null)));
  golden(
    'session-open',
    () => sessionOf(recorder(), 'run1', FakePick(null)),
    prepare: (tester) => tester.tap(find.text('2 × 3 at 95 lb')),
  );
  golden('session-top', () => sessionOf(recorder(), 'top1', FakePick(null)));
  golden(
    'session-time-sheet',
    () => sessionOf(recorder(), 'run1', FakePick(null)),
    prepare: (tester) => tester.tap(find.text('Duration')),
  );
}
