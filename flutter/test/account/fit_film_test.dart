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
    saveVideo: (_) async {},
    makeVideo: (_) async => shelf.picked(),
    send: (_, {made = false}) async {},
  ),
);

const _arms = 'Arms, 3 photos';

void main() {
  final empty = Shelf.new;
  Shelf photos() => Shelf().seeded('Arms');
  Shelf loose() => Shelf().seeded();
  for (final (name, shelf, way, shown) in [
    ('Progress photos, empty', empty, <String>[], <String>[]),
    ('Progress photos', photos, <String>[], ['Edit']),
    ('No group', loose, ['No group, 3 photos'], ['Edit', 'Move']),
    ('A group', photos, [_arms], ['Share', 'Edit', 'Add photo']),
    (
      'The progress camera',
      photos,
      [_arms, 'Add photo'],
      ['Library', 'Take photo'],
    ),
    ('All photos', photos, [_arms, 'Edit', 'All photos'], <String>[]),
    ('Share', photos, [_arms, 'Share'], ['Save video', 'Send']),
  ]) {
    Future<void> open(WidgetTester tester) async {
      await settle(tester);
      for (final label in way) {
        await tester.tap(find.bySemanticsLabel(label).last);
        await settle(tester);
      }
      for (final label in shown) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }
    }

    testWidgets('$name fits every width and text size', (tester) async {
      await sweep(tester, _film(shelf()), prepare: () => open(tester));
    });

    testWidgets('$name fits a phone on its side, its buttons in reach', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 2;
      final film = _film(shelf());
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
          for (final label in [if (name != 'Share') 'Back', ...shown]) {
            // A sheet taller than the screen scrolls to its buttons.
            if (name == 'Share') {
              await tester.ensureVisible(find.bySemanticsLabel(label));
              await tester.pump();
            }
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

  for (final (name, shelf, way) in [
    ('No group', loose, 'No group, 3 photos'),
    ('A group', photos, _arms),
  ]) {
    testWidgets('$name sets Compare and Play in one size, both whole', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 2;
      final film = _film(shelf());
      var first = true;
      for (var width = 320; width <= 440; width += 4) {
        for (final scale in scales) {
          final at = '$width dp, ${scale}x text';
          tester.view.physicalSize = Size(width * 2, 1600);
          await tester.pumpWidget(
            app(film, width: width.toDouble(), scale: scale),
          );
          if (first) {
            await settle(tester);
            await tester.tap(find.bySemanticsLabel(way).last);
            await settle(tester);
          }
          first = false;
          await tester.pump();
          await tester.pump();
          double size(String text) =>
              tester.widget<Text>(find.text(text)).style!.fontSize!;
          expect(size('Compare'), size('Play'), reason: at);
          expectWhole(at, width.toDouble());
        }
      }
    });
  }
}
