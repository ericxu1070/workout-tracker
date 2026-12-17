import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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

void main() {
  for (final (look, palette, width, scale) in _looks) {
    for (final (name, make) in [
      ('photos-first', () async => Shelf()),
      ('photos-groups', _grouped),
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
  }
}
