import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/events.dart';

import '../stretch_ui/sweep.dart';
import 'fixtures.dart';

void main() {
  testWidgets('the Cardio part fits every width and text size', (tester) async {
    await sweep(tester, cardio(Recorder(() => now, cardioSeed)));
  });

  testWidgets('Quick start and Recent with a usual length fit every width '
      'and text size (ADR 100)', (tester) async {
    await sweep(tester, cardio(Recorder(() => now, rowed)));
    await sweep(
      tester,
      cardio(Recorder(() => now, rowed)),
      prepare: () async {
        await tester.scrollUntilVisible(find.text('Log past session'), 200);
        await tester.tap(find.text('Log past session').last);
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('the run clock and its stop sheet fit every width and text', (
    tester,
  ) async {
    final log = Recorder.timed(() => now, [
      for (final e in cardioSeed) (now, e),
      (
        now.plusSeconds(-(47 * 60 + 12)),
        const CardioStart(entryId: 'c9', activity: 'running', name: 'Running'),
      ),
    ]);
    await sweep(tester, cardio(log));
    await sweep(
      tester,
      cardio(log),
      prepare: () async {
        await tester.tap(find.text('Stop cardio'));
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('the edit sheet fits every width and text size', (tester) async {
    await sweep(
      tester,
      cardio(Recorder(() => now, cardioSeed)),
      prepare: () async {
        await tester.scrollUntilVisible(find.text('Trail ride').last, 200);
        await tester.tap(find.text('Trail ride').last);
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('the undo bar after a delete fits every width and text size', (
    tester,
  ) async {
    await sweep(
      tester,
      cardio(Recorder(() => now, cardioSeed)),
      prepare: () async {
        await tester.scrollUntilVisible(find.text('Trail ride').last, 200);
        await tester.tap(find.text('Trail ride').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.bySemanticsLabel('Delete cardio'));
        await tester.tap(find.bySemanticsLabel('Delete cardio'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Delete session'));
        await tester.pumpAndSettle();
        expect(find.text('Deleted session'), findsOneWidget);
      },
    );
  });
}
