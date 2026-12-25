import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/align.dart';
import 'package:repsilon/account/framing.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/food/food_log.dart';

import 'keep_fixtures.dart';

/// 16 by 8 pixels, with the tag that turns it upright to 8 by 16.
final turned = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/4QAiRXhpZgAATU0AKgAAAAgAAQESAAMAAAABAAYA'
  'AAAAAAD/2wBDACgcHiMeGSgjISMtKygwPGRBPDc3PHtYXUlkkYCZlo+AjIqgtObDoKra'
  'rYqMyP/L2u71////m8H////6/+b9//j/2wBDASstLTw1PHZBQXb4pYyl+Pj4+Pj4+Pj4'
  '+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj/wAARCAAIABAD'
  'ASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAT/xAAUEAEAAAAAAAAAAAAAAAAA'
  'AAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAAAwT/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oA'
  'DAMBAAIRAxEAPwCYBQF//9k=',
);

const _count = 45;

/// [_count] photos of 300 by 400 in one group.
Shelf _many() {
  final shelf = Shelf();
  shelf.folder.createSync(recursive: true);
  for (var i = 0; i < _count; i++) {
    File('${shelf.folder.path}/${FoodLog.name(day(today.minusDays(i)))}')
        .writeAsBytesSync(
          silhouette(0x2f3b4c, 0xc8b8a6, 120, width: 300, height: 400),
        );
  }
  return shelf;
}

Widget _page(Shelf shelf, {double scale = 1}) => host(
  ProgressScreen(
    album: shelf.album,
    source: shelf.source,
    now: () => now,
    takenAt: (_) async => null,
    onBack: () {},
  ),
  scale: scale,
);

void main() {
  final cache = PaintingBinding.instance.imageCache;
  setUp(() {
    cache
      ..clear()
      ..clearLiveImages();
  });

  testWidgets('All photos decodes only the photos in view, as large as their '
      'tiles', (tester) async {
    await screen(tester);
    await tester.pumpWidget(_page(_many()));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Edit'));
    await settle(tester);
    await tester.tap(find.text('All photos'));
    await settle(tester);
    final tiles = find.byType(FramedPhoto);
    final images = await decoded(tester, tiles);
    expect(images.length, inInclusiveRange(9, 27));
    final wide = tester.getSize(tiles.first).width * 2;
    for (final r in images) {
      expect(r.image!.width, inInclusiveRange(wide.floor(), wide.ceil() + 1));
    }
    expect(cache.liveImageCount, lessThan(_count));

    await tester.scrollUntilVisible(
      find.bySemanticsLabel(RegExp('^Progress photo, Jan.29')),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    await decoded(tester, tiles);
    expect(tiles.evaluate().length, lessThanOrEqualTo(27));
  });

  for (final (what, scale) in [
    ('selected', 1.0),
    ('selected', 1.5),
    ('note', 1.0),
  ]) {
    testWidgets('scrolled down, a line above the photos ($what, ${scale}x '
        'text) moves them by its own height at most', (tester) async {
      await screen(tester);
      final shelf = _many();
      shelf.album.create('Legs');
      File('${shelf.folder.path}/Legs').writeAsStringSync('');
      await tester.pumpWidget(_page(shelf, scale: scale));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Edit'));
      await settle(tester);
      await tester.tap(find.text('All photos'));
      await settle(tester);
      final tile = find.bySemanticsLabel(RegExp('^Progress photo, Feb.21'));
      Future<void> scroll() async {
        await tester.scrollUntilVisible(
          tile,
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await settle(tester);
      }

      await scroll();
      if (what == 'note') {
        await tester.longPress(tile);
        await settle(tester);
        await tester.tap(find.text('Move to group'));
        await settle(tester);
      }
      final before = tester.getTopLeft(tile).dy;
      if (what == 'note') {
        await tester.tap(find.text('Legs').last);
      } else {
        await tester.longPress(tile);
      }
      await settle(tester);
      final moved = tester.getTopLeft(tile).dy - before;
      expect(moved.abs(), lessThan(60));
      if (what == 'selected') {
        expect(find.text('Move to group'), findsOneWidget);
        return;
      }
      final note = find.text('Photo not moved.');
      await tester.scrollUntilVisible(
        note,
        -200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(note, findsOneWidget);
    });
  }

  testWidgets('the strip decodes its frames as large as they are drawn', (
    tester,
  ) async {
    await screen(tester);
    await tester.pumpWidget(_page(_many()));
    await settle(tester);
    final frames = find.byWidgetPredicate(
      (w) => w is Image && w.image is TileImage,
    );
    expect(frames.evaluate().length, lessThan(_count));
    for (final r in await decoded(tester, frames)) {
      expect(r.image!.height, lessThan(200));
      expect(r.image!.height, greaterThanOrEqualTo(48 * 2));
    }
  });

  testWidgets('a zoomed photo decodes as much larger as it is drawn, never '
      'past its own size', (tester) async {
    final file = Shelf().shot(today, 60);
    Future<ui.Image> at(double zoom, double width) async {
      await tester.pumpWidget(
        host(
          Center(
            child: SizedBox(
              width: width,
              height: width * 4 / 3,
              child: FramedPhoto(file, framing: (x: 0, y: 0, zoom: zoom)),
            ),
          ),
        ),
      );
      await tester.pump();
      cache.clear();
      return (await decoded(tester, find.byType(FramedPhoto))).single.image!;
    }

    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    expect((await at(1, 30)).width, 30);
    await tester.pumpWidget(const SizedBox());
    expect((await at(2, 30)).width, 60);
    await tester.pumpWidget(const SizedBox());
    expect((await at(4, 90)).width, 120);
  });

  test('a photo saved over another under the same name is read again', () {
    final file = Shelf().shot(today, 60)..setLastModifiedSync(DateTime(2030));
    const box = Size(30, 40);
    final before = TileImage(file, box);
    expect(TileImage(file, box), before);
    file.setLastModifiedSync(DateTime(2031));
    expect(TileImage(file, box), isNot(before));
  });

  testWidgets('a photo turned by its tag has the size it shows at', (
    tester,
  ) async {
    final file = File('${Shelf().dir.path}/turned.jpg')
      ..writeAsBytesSync(turned);
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(turned);
      final shown = (await codec.getNextFrame()).image;
      expect((shown.width, shown.height), (8, 16));
      expect(await photoSize(file), const Size(8, 16));
      shown.dispose();
      codec.dispose();
    });
  });
}
