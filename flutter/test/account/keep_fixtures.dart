import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/progress_camera.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/theme.dart';

import '../food_ui/fixtures.dart' show FakePhotos, SyncWriter;

export '../food_ui/fixtures.dart' show FakePhotos;

final today = Day(2030, 3, 14);
final now = Stamp(today, 15 * 3600 + 7 * 60, -7 * 3600);

Stamp day(Day d) => Stamp(d, 8 * 3600, -7 * 3600);

/// A made-up pass: no real gym, no real member number.
const pass = (
  id: firstPass,
  gym: 'Northside Barbell Club',
  number: '0420 1337 9001',
  format: PassFormat.code128,
);

/// Two more made-up passes, a QR and an EAN-13.
const climbing = (
  id: 'k2',
  gym: 'Granite Climbing Hall',
  number: 'https://example.com/climb/7731',
  format: PassFormat.qr,
);
const pool = (
  id: 'k3',
  gym: 'Harbor Pool',
  number: '400638133393',
  format: PassFormat.ean13,
);

/// A 24-bit BMP of a plain mannequin outline on a backdrop, [waist] its
/// width at the middle, drawn by hand: a synthetic progress photo with no
/// person in it.
Uint8List silhouette(
  int backdrop,
  int body,
  double waist, {
  int width = 120,
  int height = 160,
}) {
  final row = (width * 3 + 3) & ~3;
  final b = ByteData(54 + row * height)
    ..setUint16(0, 0x424d)
    ..setUint32(2, 54 + row * height, Endian.little)
    ..setUint32(10, 54, Endian.little)
    ..setUint32(14, 40, Endian.little)
    ..setInt32(18, width, Endian.little)
    ..setInt32(22, height, Endian.little)
    ..setUint16(26, 1, Endian.little)
    ..setUint16(28, 24, Endian.little)
    ..setUint32(34, row * height, Endian.little);
  for (var y = 0; y < height; y++) {
    final up = height - 1 - y;
    for (var x = 0; x < width; x++) {
      final dx = (x - width / 2).abs();
      final head = (x - width / 2) * (x - width / 2) + (up - 28) * (up - 28);
      final torso =
          up > 46 && up < 150 && dx < waist / 2 + (up - 98).abs() * 0.18;
      final c = head < 16 * 16 || torso ? body : backdrop;
      final at = 54 + y * row + x * 3;
      b
        ..setUint8(at, c & 0xff)
        ..setUint8(at + 1, c >> 8 & 0xff)
        ..setUint8(at + 2, c >> 16 & 0xff);
    }
  }
  return b.buffer.asUint8List();
}

/// A folder of progress photos in the app, as on a phone without a
/// gallery, and the camera and picker.
final class Shelf {
  Shelf() : dir = Directory.systemTemp.createTempSync('progress') {
    photos = FoodLog(DirShelf(folder), const SyncWriter());
    addTearDown(() => dir.deleteSync(recursive: true));
  }

  final Directory dir;
  late final FoodLog photos;
  final source = FakePhotos();
  var _n = 0;

  Directory get folder => Directory('${dir.path}/$progressFolder');

  /// The album over [photos], read afresh and synced, as its page does.
  PhotoAlbum get album =>
      PhotoAlbum(photos, File('${folder.path}/$categoriesFile'))..sync();

  /// A photo already on the shelf, taken on [d], in no folder, as every
  /// photo was before categories.
  File shot(Day d, double waist, {int width = 120}) {
    folder.createSync(recursive: true);
    return File('${folder.path}/${FoodLog.name(day(d))}')
      ..writeAsBytesSync(silhouette(0x2f3b4c, 0xc8b8a6, waist, width: width));
  }

  /// Three photos a month apart, the waist narrowing, in no group or in
  /// [group].
  Shelf seeded([String? group]) {
    for (final (back, waist) in [(60, 64.0), (30, 58.0), (0, 52.0)]) {
      final photo = shot(today.minusDays(back), waist);
      if (group == null) continue;
      final dir = Directory('${folder.path}/$group')..createSync();
      photo.renameSync('${dir.path}/${photo.uri.pathSegments.last}');
    }
    return this;
  }

  /// A photo in the picker's cache, as the camera or picker hands it over.
  File picked({int width = 120}) =>
      File('${dir.path}/pick${++_n}.jpg')
        ..writeAsBytesSync(silhouette(0x3d4b5c, 0xb5a690, 60, width: width));

  List<File> get _jpegs => [
    if (folder.existsSync())
      for (final f in folder.listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.jpg')) f,
  ];

  /// Every photo's file name, in any folder.
  List<String> get files =>
      [for (final f in _jpegs) f.uri.pathSegments.last]..sort();

  /// Decodes every photo into the image cache, so they show in the first
  /// frame.
  Future<void> precache(WidgetTester tester) => tester.runAsync(() async {
    for (final f in _jpegs) {
      final done = Completer<void>();
      final stream = FileImage(f).resolve(ImageConfiguration.empty);
      late final ImageStreamListener l;
      l = ImageStreamListener((_, _) {
        stream.removeListener(l);
        done.complete();
      }, onError: (e, _) => done.completeError(e));
      stream.addListener(l);
      await done.future;
    }
  });
}

/// [child] in [palette] on a [width] dp screen at [scale] text.
Widget host(Widget child, {Palette? palette, double scale = 1}) {
  final p = palette ?? Palettes.of(true, Tint.iris);
  return WidgetsApp(
    color: p.accent,
    debugShowCheckedModeBanner: false,
    builder: (context, _) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: RepsilonTheme(
        palette: p,
        child: DefaultTextStyle(
          style: TextStyles.body.copyWith(color: p.fg),
          child: Overlay.wrap(child: child),
        ),
      ),
    ),
  );
}

Future<void> screen(WidgetTester tester, {double width = 360}) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = Size(width * 2, 1600);
  addTearDown(tester.view.reset);
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

/// Goes back to the groups, the first page of the progress photos.
Future<void> openGroups(WidgetTester tester) async {
  for (var i = 0; find.text('Progress photos').evaluate().isEmpty; i++) {
    expect(i, lessThan(5), reason: 'Back leads to the groups');
    await tester.tap(find.bySemanticsLabel('Back').last);
    await settle(tester);
  }
}

/// Opens [name] from the groups; unnamed, the photos in no group.
Future<void> openGroup(WidgetTester tester, [String name = 'No group']) async {
  await openGroups(tester);
  if (find.text(name).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(name),
      200,
      scrollable: find.byType(Scrollable).last,
    );
  }
  await tester.ensureVisible(find.text(name).last);
  await settle(tester);
  await tester.tap(find.text(name).last);
  await settle(tester);
}

/// Pumps until every picture under [parent] has decoded.
Future<List<RawImage>> decoded(WidgetTester tester, Finder parent) async {
  final raw = find.descendant(of: parent, matching: find.byType(RawImage));
  for (var i = 0; i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
    final images = tester.widgetList<RawImage>(raw).toList();
    if (images.length >= parent.evaluate().length &&
        images.every((r) => r.image != null)) {
      return images;
    }
  }
  fail('Not every picture decoded.');
}

/// A camera that shows a plain color and hands over a made-up photo: no
/// real camera opens in a test.
final class FakeLens implements Lens {
  FakeLens(this.shelf);

  final Shelf shelf;
  final opened = <bool>[];
  var shots = 0;
  var closed = 0;
  var fail = false;
  var flips = true;

  @override
  var hasFlash = true;

  @override
  var lit = false;

  /// Holds a flash change back until it completes.
  Completer<void>? flashStall;

  @override
  Future<void> flash(bool on) async {
    final camera = opened.length;
    await flashStall?.future;
    if (camera == opened.length) lit = on;
  }

  /// Holds the shot back until it completes.
  Completer<void>? stall;

  @override
  Future<bool> open({required bool front}) async {
    if (fail) throw StateError('No camera');
    opened.add(front);
    lit = false;
    return true;
  }

  @override
  Future<bool> canFlip() async => flips;

  @override
  double get aspect => 3 / 4;

  @override
  Widget preview() => const ColoredBox(color: Color(0xFF203040));

  @override
  Future<File> shoot() async {
    shots++;
    await stall?.future;
    return shelf.picked();
  }

  @override
  Future<void> close() async => closed++;
}
