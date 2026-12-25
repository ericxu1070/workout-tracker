import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Where a screen reader finds [label], in dp on the screen.
Offset heardAt(WidgetTester tester, String label) {
  SemanticsNode? node = tester.getSemantics(find.bySemanticsLabel(label));
  var rect = node.rect;
  for (; node != null; node = node.parent) {
    if (node.transform case final t?) rect = MatrixUtils.transformRect(t, rect);
  }
  return rect.topLeft / tester.view.devicePixelRatio;
}

void main() {
  testWidgets('a screen reader finds a set\'s numbers where they are, before '
      'and after its log', (tester) async {
    final semantics = tester.ensureSemantics();
    final h = gzclp();
    await open(tester, h, start: true);
    await tester.pump(const Duration(seconds: 1));
    void same() {
      for (final label in [
        for (final set in [1, 2]) ...[
          'Squat set $set weight',
          'Squat set $set reps',
        ],
      ]) {
        final heard = heardAt(tester, label);
        final seen = tester.getTopLeft(field(label));
        expect((heard - seen).distance, lessThan(1), reason: '$label $heard');
      }
    }

    same();
    await guard(tester);
    await tester.tap(find.bySemanticsLabel('Log Squat set 1').first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await answerEffort(tester);
    await tester.pump(const Duration(seconds: 1));
    same();
    semantics.dispose();
    await close(tester);
  });
}
