import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_photos.dart';

import '../stretch_ui/harness.dart' show app;
import '../stretch_ui/sweep.dart';
import 'keep_fixtures.dart';

Widget _film(Shelf shelf) => Overlay.wrap(
  child: ProgressScreen(
    album: shelf.album,
    source: shelf.source,
    now: () => now,
    takenAt: (_) async => null,
    onBack: () {},
    lens: FakeLens(shelf),
  ),
);

void main() {
  for (final (name, camera) in [
    ('Progress photos', false),
    ('The progress camera', true),
  ]) {
    Future<void> open(WidgetTester tester) async {
      await settle(tester);
      if (!camera) return;
      await tester.tap(find.bySemanticsLabel('Add photo'));
      await settle(tester);
      expect(find.text('Library'), findsOneWidget);
    }

    testWidgets('$name fits every width and text size', (tester) async {
      await sweep(tester, _film(Shelf().seeded()), prepare: () => open(tester));
    });

    testWidgets('$name fits a phone on its side, its buttons in reach', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 2;
      final film = _film(Shelf().seeded());
      var first = true;
      for (var height = 320; height <= 440; height += 8) {
        for (final scale in scales) {
          final width = height * 2.0;
          final at = '$width x $height dp, ${scale}x text';
          tester.view.physicalSize = Size(width * 2, height * 2);
          await tester.pumpWidget(app(film, width: width, scale: scale));
          if (first) await open(tester);
          first = false;
          await tester.pump();
          await tester.pump();
          expect(tester.takeException(), isNull, reason: at);
          expectWhole(at, width);
          for (final label in [
            'Back',
            if (camera) ...[
              'Library',
              'Take photo',
            ] else ...[
              'Edit',
              'Add photo',
            ],
          ]) {
            expect(
              find.bySemanticsLabel(label).hitTestable(),
              findsOneWidget,
              reason: '$label at $at',
            );
          }
        }
      }
    });
  }
}
