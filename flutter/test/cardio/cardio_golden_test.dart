import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/cardio/cardio_screen.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/theme.dart';

import '../stretch_ui/harness.dart' show app, surface, whole;
import 'fixtures.dart';
import 'picks_test.dart' show rowed;

void main() {
  final shots = [
    ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
    ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
    ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
    ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
  ];
  for (final (name, palette, width, scale) in shots) {
    Future<void> show(WidgetTester tester, Recorder log) async {
      surface(tester, width, 800);
      await tester.pumpWidget(
        app(cardio(log), palette: palette, width: width, scale: scale),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('cardio $name', (tester) async {
      await show(tester, Recorder(() => now, cardioSeed));
      await whole(tester);
      await expectLater(
        find.byType(CardioScreen),
        matchesGoldenFile('goldens/cardio-$name.png'),
      );
    });

    testWidgets('cardio edit sheet $name', (tester) async {
      await show(tester, Recorder(() => now, cardioSeed));
      await tester.ensureVisible(find.text('Trail ride').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trail ride').last);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CardioScreen),
        matchesGoldenFile('goldens/cardio-edit-$name.png'),
      );
    });

    testWidgets('cardio picks $name', (tester) async {
      await show(tester, Recorder(() => now, rowed));
      await expectLater(
        find.byType(CardioScreen),
        matchesGoldenFile('goldens/cardio-picks-$name.png'),
      );
      await tester.scrollUntilVisible(
        find.text('Log past session'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log past session').last);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CardioScreen),
        matchesGoldenFile('goldens/cardio-picks-recent-$name.png'),
      );
      await tester.tap(find.text('Rowing machine').at(1));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CardioScreen),
        matchesGoldenFile('goldens/cardio-picks-past-$name.png'),
      );
    });

    testWidgets('cardio run $name', (tester) async {
      final start = now.plusSeconds(-(47 * 60 + 12));
      final log = Recorder.timed(() => now, [
        for (final e in cardioSeed) (now, e),
        (
          start,
          const CardioStart(
            entryId: 'c9',
            activity: 'running',
            name: 'Running',
          ),
        ),
      ]);
      await show(tester, log);
      await expectLater(
        find.byType(CardioScreen),
        matchesGoldenFile('goldens/cardio-run-$name.png'),
      );
      await tester.tap(find.text('Stop cardio'));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(CardioScreen),
        matchesGoldenFile('goldens/cardio-stop-$name.png'),
      );
    });
  }
}
