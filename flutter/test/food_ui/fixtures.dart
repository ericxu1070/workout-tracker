import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_camera.dart';
import 'package:repsilon/ui/pick_time.dart';
import 'package:repsilon/food/classifier.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/food/nutrition.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/food_ui/photos.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/water/water_screen.dart';

import '../water/fixtures.dart';
import '../water/recorder.dart';

export '../water/fixtures.dart';
export '../water/recorder.dart';

/// A 24-bit BMP of a plate of [food] on a [table], drawn by hand so a test
/// needs no image encoder.
Uint8List plate(int table, int food, {int width = 160, int height = 120}) {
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
  final r = height * 0.42;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final dx = x - width / 2;
      final dy = y - height / 2;
      final d = dx * dx + dy * dy;
      final c = d < r * r * 0.45
          ? food
          : d < r * r
          ? 0xf2efe8
          : table;
      final at = 54 + y * row + x * 3;
      b
        ..setUint8(at, c & 0xff)
        ..setUint8(at + 1, c >> 8 & 0xff)
        ..setUint8(at + 2, c >> 16 & 0xff);
    }
  }
  return b.buffer.asUint8List();
}

/// Copies the source photo, sync, so a save needs no real I/O to finish.
final class SyncWriter implements MealPhotoWriter {
  const SyncWriter({this.fail = false});

  final bool fail;

  @override
  Future<void> write(File source, File out, Stamp at) async {
    if (fail) throw const FileSystemException('Disk full');
    source.copySync(out.path);
  }
}

/// The camera and the picker, handing out the photos queued in them.
final class FakePhotos implements PhotoSource {
  final shots = <File>[];
  final picks = <List<File>>[];
  Object? fail;
  var opened = 0;
  VoidCallback? onCamera;

  /// What the camera waits for before it hands back its shot.
  Completer<void>? stall;

  @override
  Future<File?> camera() async {
    opened++;
    onCamera?.call();
    await stall?.future;
    if (fail case final e?) throw e;
    return shots.isEmpty ? null : shots.removeAt(0);
  }

  @override
  Future<List<File>> gallery() async {
    opened++;
    if (fail case final e?) throw e;
    return picks.isEmpty ? const [] : picks.removeAt(0);
  }
}

/// An in-app camera that shows a plain color and hands over the photos
/// [next] makes: no real camera opens in a test.
final class FakeCamera implements Lens {
  FakeCamera(this.next);

  final File Function() next;
  final shots = <File>[];
  var opened = 0;
  var closed = 0;
  var fail = false;

  @override
  bool get hasFlash => true;

  @override
  bool get lit => false;

  @override
  Future<void> flash(bool on) async {}

  @override
  Future<bool> open({required bool front}) async {
    if (fail) throw StateError('No camera');
    opened++;
    return true;
  }

  @override
  Future<bool> canFlip() async => false;

  @override
  double get aspect => 3 / 4;

  @override
  Widget preview() => const ColoredBox(color: Color(0xFF203040));

  @override
  Future<File> shoot() async {
    final f = next();
    shots.add(f);
    return f;
  }

  @override
  Future<void> close() async => closed++;
}

final oatmeal = at(today, 8, 12);
final lunch = at(today, 12, 40);
final dinner = at(today.minusDays(1), 19, 5);
final yogurtAt = at(today, 10, 15);

const yogurt = Product(
  '0001234567890',
  'Greek yogurt',
  'Hillside Dairy',
  150,
  '1 cup (170 g)',
);

/// Synthetic food: confirmed oatmeal, a two-photo lunch with one confirmed,
/// and a scanned yogurt, over the water fixtures.
final foodSeed = <Event>[
  ...waterSeed,
  FoodEstimate(
    meal: FoodLog.name(oatmeal),
    label: 'Oatmeal',
    kcalLow: 300,
    kcalHigh: 420,
    confirmed: true,
  ),
  FoodEstimate(
    meal: FoodLog.name(lunch),
    label: 'Chicken salad',
    kcalLow: 450,
    kcalHigh: 620,
    confirmed: true,
  ),
  FoodEstimate(
    meal: FoodLog.scanName(yogurtAt),
    label: yogurt.name,
    kcalLow: 150,
    kcalHigh: 150,
    confirmed: true,
    barcode: yogurt.barcode,
    brand: yogurt.brand,
    servings: 1,
  ),
];

final guesses = [
  Prediction('Oatmeal', 0.41, KcalRange(300, 420), why: 'Logged 3 times'),
  Prediction('Granola', 0.33, KcalRange(350, 520)),
  Prediction('Pancakes', 0.29, KcalRange(400, 650)),
];

/// A folder of meal photos, or with a [gallery] the gallery's Meals, or the
/// shelf a test makes, and the fakes the Food tab talks to.
final class Kit {
  Kit({
    bool failWrites = false,
    this.gallery,
    PhotoShelf Function(Directory dir)? shelf,
  }) : dir = Directory.systemTemp.createTempSync('food_ui') {
    food = FoodLog(switch (gallery) {
      _ when shelf != null => shelf(dir),
      final g? => GalleryShelf(
        g,
        mealsFolder,
        Directory('${dir.path}/scratch'),
      ),
      null => DirShelf(Directory('${dir.path}/food')),
    }, SyncWriter(fail: failWrites));
    addTearDown(() => dir.deleteSync(recursive: true));
  }

  final Directory dir;
  final Gallery? gallery;
  late final FoodLog food;
  final photos = FakePhotos();
  FakeCamera? camera;
  final learned = <(String, String)>[];
  final forgotten = <String>[];
  final meals = <List<Meal>>[];
  final times = <String, Stamp?>{};
  final scans = <ScanResult>[];
  var scanned = 0;
  var noticeSeen = 0;
  var clock = now;
  Lookup Function(String)? answer;
  final pending = <String, Future<Lookup>>{};
  var _n = 0;

  /// The seeded meals: oatmeal, the two-photo lunch, yesterday's dinner.
  Kit seeded() {
    meal(oatmeal, 0xc9b79c);
    meal(lunch, 0x6aa84f);
    meal(lunch, 0xe69138, 2);
    meal(dinner, 0xcc4125);
    return this;
  }

  File meal(Stamp at, int color, [int index = 1]) {
    Directory('${dir.path}/food').createSync(recursive: true);
    return File('${dir.path}/food/${FoodLog.name(at, index)}')
      ..writeAsBytesSync(plate(0x3d4b5c, color));
  }

  /// This kit with the in-app camera, each shot a plate of the next color.
  Kit withCamera() {
    const colors = [0x6aa84f, 0xe69138, 0xcc4125, 0xc9b79c];
    var i = 0;
    camera = FakeCamera(() => photo(colors[i++ % colors.length]));
    return this;
  }

  /// A picked or shot photo, taken at [taken] by its EXIF.
  File photo(int color, [Stamp? taken]) {
    final f = File('${dir.path}/pick${++_n}.jpg')
      ..writeAsBytesSync(plate(0x5b4636, color));
    times[f.path] = taken;
    return f;
  }

  Future<Lookup> lookup(String barcode) =>
      pending[barcode] ??
      Future.value(answer?.call(barcode) ?? const NotFound());

  FoodScreen screen(
    Recorder log, {
    PickTime? pickTime,
    bool noticeSeen = true,
    int cupMl = 250,
    bool cupUsual = false,
  }) => FoodScreen(
    state: log.state,
    now: () => clock,
    apply: log.apply,
    food: food,
    gallery: gallery,
    photos: photos,
    guesses: (f) async => guesses,
    pickTime: pickTime ?? (t) async => null,
    lookup: lookup,
    water: (day, onBack) => WaterScreen(
      state: log.state,
      day: day,
      today: clock.date,
      now: () => clock,
      apply: log.apply,
      goalMl: WaterLog.goalMl(log.state, day, null),
      cupMl: cupMl,
      cupUsual: cupUsual,
      pace: false,
      onBack: onBack,
    ),
    lens: camera,
    learn: (f, e) => learned.add((f.uri.pathSegments.last, e.label)),
    forget: forgotten.addAll,
    photoTime: (f) async => times[f.path],
    scan: () async {
      scanned++;
      return scans.isEmpty ? const ScanCancelled() : scans.removeAt(0);
    },
    scanNoticeSeen: noticeSeen,
    onScanNoticeSeen: () => this.noticeSeen++,
    cupMl: cupMl,
  );

  /// Decodes every photo in the folder into the image cache, so they show
  /// in the first frame; call it before the screen asks for them.
  Future<void> precache(WidgetTester tester) => tester.runAsync(() async {
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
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

/// The Food tab live on [log].
Widget food(
  Kit kit,
  Recorder log, {
  PickTime? pickTime,
  bool noticeSeen = true,
  int cupMl = 250,
  bool cupUsual = false,
}) => Live(
  log,
  (_) => kit.screen(
    log,
    pickTime: pickTime,
    noticeSeen: noticeSeen,
    cupMl: cupMl,
    cupUsual: cupUsual,
  ),
);
