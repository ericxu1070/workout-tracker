import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/align.dart';
import 'package:repsilon/account/film.dart';
import 'package:repsilon/account/framing.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/food/food_log.dart';

import '../food_ui/fixtures.dart' show SyncWriter;
import 'keep_fixtures.dart';

/// The photos of [_from], then the same ones under other paths, as when they
/// go into Photos on an iPhone.
class _Moving implements PhotoShelf {
  _Moving(this._from, this._to);

  final DirShelf _from;
  final DirShelf _to;
  var moved = false;

  @override
  List<Shelved> get items => (moved ? _to : _from).items;

  @override
  List<({String name, String folder})> get unseen => const [];

  @override
  Future<void> refresh() async {}

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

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
    await openGroup(tester);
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
      await openGroup(tester);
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
    await openGroup(tester);
    final frames = find.byWidgetPredicate(
      (w) => w is Image && w.image is TileImage,
    );
    expect(frames.evaluate().length, lessThan(_count));
    for (final r in await decoded(tester, frames)) {
      expect(r.image!.height, lessThan(200));
      expect(r.image!.height, greaterThanOrEqualTo(48 * 2));
    }
  });

  testWidgets('Share decodes This photo as large as its tile', (tester) async {
    await screen(tester);
    final shelf = _many();
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: shelf.album,
          source: shelf.source,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
          makeVideo: (_) async => shelf.picked(),
          send: (_, {made = false}) async {},
        ),
      ),
    );
    await settle(tester);
    await openGroup(tester);
    await tester.tap(find.bySemanticsLabel('Share'));
    await settle(tester);
    final tile = find.descendant(
      of: find.byType(ShareChoices),
      matching: find.byWidgetPredicate(
        (w) => w is Image && w.image is TileImage,
      ),
    );
    final image = (await decoded(tester, tile)).single.image!;
    final wide = tester.getSize(tile).width * 2;
    expect(image.width, inInclusiveRange(wide.floor(), wide.ceil() + 1));
  });

  testWidgets('First and last puts the first photo left, the last right', (
    tester,
  ) async {
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final shots = album.photos.meals()
      ..sort((a, b) => a.file.path.compareTo(b.file.path));
    await tester.runAsync(() async {
      Future<(ui.Image, List<int>)> read(File f) async {
        final codec = await ui.instantiateImageCodec(f.readAsBytesSync());
        final image = (await codec.getNextFrame()).image;
        final raw = await image.toByteData();
        return (image, raw!.buffer.asUint8List());
      }

      final file = await firstAndLast(album, shots, width: 60);
      final (both, all) = await read(file);
      file.deleteSync();
      expect((both.width, both.height), (120, 80));
      final twice = await firstAndLast(album, [
        shots.first,
        shots.first,
      ], width: 60);
      final (_, same) = await read(twice);
      twice.deleteSync();
      List<int> half(List<int> px, int side) => [
        for (var y = 0; y < 80; y++)
          ...px.sublist(
            (y * 120 + side * 60) * 4,
            (y * 120 + side * 60 + 60) * 4,
          ),
      ];
      expect(half(all, 0), half(same, 0));
      expect(half(all, 1), isNot(half(same, 1)));
    });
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

  testWidgets('photos that go into Photos keep their pictures and a press', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf();
    for (var i = 0; i < 9; i++) {
      shelf.shot(today.minusDays(i), 60, width: 300);
    }
    final to = Directory('${shelf.dir.path}/moved')..createSync();
    for (final f in shelf.folder.listSync().whereType<File>()) {
      f.copySync('${to.path}/${f.uri.pathSegments.last}');
    }
    final moving = _Moving(DirShelf(shelf.folder), DirShelf(to));
    final log = FoodLog(moving, const SyncWriter());
    await tester.pumpWidget(
      host(
        ProgressScreen(
          album: PhotoAlbum(log, File('${shelf.dir.path}/groups.json'))..sync(),
          source: shelf.source,
          now: () => now,
          takenAt: (_) async => null,
          onBack: () {},
        ),
      ),
    );
    await settle(tester);
    await openGroup(tester);
    await tester.tap(find.bySemanticsLabel('Edit'));
    await settle(tester);
    await tester.tap(find.text('All photos'));
    await settle(tester);
    final tiles = find.byType(FramedPhoto);
    expect(await decoded(tester, tiles), hasLength(9));

    final press = await tester.startGesture(tester.getCenter(tiles.at(4)));
    await tester.pump(const Duration(milliseconds: 120));
    moving.moved = true;
    await tester.runAsync(log.load);
    await tester.pump(const Duration(milliseconds: 1));
    expect(
      tester.widgetList<FramedPhoto>(tiles).map((t) => t.file.parent.path),
      everyElement(to.path),
    );
    expect(
      find.descendant(of: tiles, matching: find.byType(RawImage)),
      findsNWidgets(9),
    );
    await press.up();
    await settle(tester);
    expect(find.text('5 of 9'), findsOneWidget);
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
