import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/framing.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/ui/theme.dart';

import 'keep_fixtures.dart';

final _looks = [
  ('dark-blue-360', Palettes.darkBlue, 360.0, 1.0),
  ('light-graphite-360', Palettes.of(false, Tint.graphite), 360.0, 1.0),
  ('dark-blue-320-200', Palettes.darkBlue, 320.0, 2.0),
  ('light-graphite-320-200', Palettes.of(false, Tint.graphite), 320.0, 2.0),
];

Future<Shelf> _grouped() async {
  final shelf = Shelf().seeded();
  final album = shelf.album;
  final biceps = album.create('Biceps');
  await album.add(biceps.id, shelf.picked(), now);
  final selfie = album.create('Selfie');
  await album.choose(selfie.id, shelf.picked(), now);
  album.create('Legs');
  return shelf;
}

/// Phone photos, taller than a tile, one in a group.
Future<Shelf> _tall() async {
  final shelf = Shelf();
  for (final (days, waist) in [(60, 64.0), (30, 58.0), (0, 52.0)]) {
    shelf.shot(today.minusDays(days), waist, width: 90);
  }
  final album = shelf.album;
  await album.add(album.create('Legs').id, shelf.picked(width: 90), now);
  return shelf;
}

/// A landscape photo in a group, framed at 2x from the middle.
Future<Shelf> _wide() async {
  final shelf = Shelf();
  final album = shelf.album;
  await album.add(album.create('Legs').id, shelf.picked(width: 213), now);
  album.frame(album.of(1).single.file, (x: 0, y: 0, zoom: 2));
  return shelf;
}

void main() {
  for (final (look, palette, width, scale) in _looks) {
    for (final (name, make) in [
      ('photos-first', () async => Shelf()),
      ('photos-groups', _grouped),
      ('photos-tall', _tall),
    ]) {
      testWidgets('$name $look', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 1100);
        addTearDown(tester.view.reset);
        final shelf = (await tester.runAsync(make))!;
        await shelf.precache(tester);
        await tester.pumpWidget(
          host(
            ProgressScreen(
              album: shelf.album,
              source: shelf.source,
              now: () => now,
              takenAt: (_) async => null,
              onBack: () {},
            ),
            palette: palette,
            scale: scale,
          ),
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(ProgressScreen),
          matchesGoldenFile('goldens/$name-$look.png'),
        );
      });
    }
    testWidgets('photos-frame $look', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 1100);
      addTearDown(tester.view.reset);
      final shelf = (await tester.runAsync(_tall))!;
      await shelf.precache(tester);
      final album = shelf.album;
      album.frame(album.of(null).last.file, (x: 0, y: 1, zoom: 2));
      await tester.pumpWidget(
        host(
          ProgressScreen(
            album: album,
            source: shelf.source,
            now: () => now,
            takenAt: (_) async => null,
            onBack: () {},
          ),
          palette: palette,
          scale: scale,
        ),
      );
      await settle(tester);
      await tester.ensureVisible(find.byType(FramedPhoto).at(1));
      await settle(tester);
      await tester.tap(find.byType(FramedPhoto).at(1));
      await settle(tester);
      await expectLater(
        find.byType(ProgressScreen),
        matchesGoldenFile('goldens/photos-viewer-$look.png'),
      );
      await tester.tap(find.text('Frame'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(ProgressScreen),
        matchesGoldenFile('goldens/photos-frame-$look.png'),
      );
    });
    testWidgets('photos-select $look', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 1100);
      addTearDown(tester.view.reset);
      final shelf = (await tester.runAsync(_grouped))!;
      await shelf.precache(tester);
      await tester.pumpWidget(
        host(
          ProgressScreen(
            album: shelf.album,
            source: shelf.source,
            now: () => now,
            takenAt: (_) async => null,
            onBack: () {},
          ),
          palette: palette,
          scale: scale,
        ),
      );
      await settle(tester);
      await tester.scrollUntilVisible(find.text('Feb\u00a012'), 200);
      await settle(tester);
      await tester.longPress(find.text('Feb\u00a012'));
      await settle(tester);
      await tester.tap(find.text('Jan\u00a013'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(ProgressScreen),
        matchesGoldenFile('goldens/photos-select-$look.png'),
      );
    });
    testWidgets('photos-wide $look', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 1100);
      addTearDown(tester.view.reset);
      final shelf = (await tester.runAsync(_wide))!;
      await shelf.precache(tester);
      await tester.pumpWidget(
        host(
          ProgressScreen(
            album: shelf.album,
            source: shelf.source,
            now: () => now,
            takenAt: (_) async => null,
            onBack: () {},
          ),
          palette: palette,
          scale: scale,
        ),
      );
      await settle(tester);
      await expectLater(
        find.byType(ProgressScreen),
        matchesGoldenFile('goldens/photos-wide-$look.png'),
      );
      await tester.tap(find.text('Legs'));
      await settle(tester);
      await tester.tap(find.byType(FramedPhoto));
      await settle(tester);
      await tester.tap(find.text('Frame'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(ProgressScreen),
        matchesGoldenFile('goldens/photos-wide-frame-$look.png'),
      );
    });
  }
}
