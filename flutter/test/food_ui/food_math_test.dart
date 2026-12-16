import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/exif.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food_ui/meal_sheet.dart';
import 'package:repsilon/food_ui/photos.dart';
import 'package:repsilon/food_ui/scan_sheet.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

import 'fixtures.dart';

/// A JPEG holding only an EXIF segment with [tags] in its Exif IFD, in
/// [endian] order.
Uint8List jpegWith(Map<int, String> tags, {Endian endian = Endian.big}) {
  final entries = tags.entries.toList();
  final exifIfd = 8 + 2 + 12 + 4;
  final dataAt = exifIfd + 2 + entries.length * 12 + 4;
  final data = <int>[];
  final tiff = ByteData(dataAt + 64 * entries.length)
    ..setUint16(0, endian == Endian.big ? 0x4d4d : 0x4949)
    ..setUint16(2, 42, endian)
    ..setUint32(4, 8, endian)
    ..setUint16(8, 1, endian)
    ..setUint16(10, 0x8769, endian)
    ..setUint16(12, 4, endian)
    ..setUint32(14, 1, endian)
    ..setUint32(18, exifIfd, endian)
    ..setUint16(exifIfd, entries.length, endian);
  for (final (i, MapEntry(key: tag, value: text)) in entries.indexed) {
    final e = exifIfd + 2 + i * 12;
    final bytes = [...text.codeUnits, 0];
    tiff
      ..setUint16(e, tag, endian)
      ..setUint16(e + 2, 2, endian)
      ..setUint32(e + 4, bytes.length, endian);
    if (bytes.length <= 4) {
      for (final (j, c) in bytes.indexed) {
        tiff.setUint8(e + 8 + j, c);
      }
    } else {
      tiff.setUint32(e + 8, dataAt + data.length, endian);
      data.addAll(bytes);
    }
  }
  for (final (j, c) in data.indexed) {
    tiff.setUint8(dataAt + j, c);
  }
  final body = [
    ...'Exif\x00\x00'.codeUnits,
    ...tiff.buffer.asUint8List(0, dataAt + data.length),
  ];
  return Uint8List.fromList([
    0xff,
    0xd8,
    0xff,
    0xe1,
    (body.length + 2) >> 8,
    (body.length + 2) & 0xff,
    ...body,
    0xff,
    0xd9,
  ]);
}

void main() {
  group('photo times', () {
    test('exifTimes reads DateTimeOriginal and its offset, either order', () {
      for (final endian in [Endian.big, Endian.little]) {
        final jpeg = jpegWith({
          0x9003: '2030:03:14 12:30:05',
          0x9011: '-07:00',
        }, endian: endian);
        expect(exifTimes(jpeg), (
          original: '2030:03:14 12:30:05',
          offset: '-07:00',
        ));
        expect(exifOrientation(jpeg), 1);
      }
    });

    test('exifTimes is empty for no EXIF, a broken one, or not a JPEG', () {
      const none = (original: null, offset: null);
      expect(exifTimes(Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9])), none);
      expect(exifTimes(plate(0, 0)), none);
      final cut = jpegWith({0x9003: '2030:03:14 12:30:05'});
      expect(exifTimes(Uint8List.sublistView(cut, 0, 30)), none);
      expect(exifOrientation(Uint8List.sublistView(cut, 0, 30)), 1);
    });

    test('takenFrom uses the stated offset, else the phone one then', () {
      int phone(DateTime _) => -8 * 3600;
      expect(
        takenFrom('2030:03:14 12:30:05', '+05:30', phone),
        Stamp(today, 12 * 3600 + 30 * 60 + 5, 5 * 3600 + 30 * 60),
      );
      expect(
        takenFrom('2030:03:14 12:30:05', null, phone),
        Stamp(today, 12 * 3600 + 30 * 60 + 5, -8 * 3600),
      );
      for (final bad in [
        null,
        '',
        '2030:02:30 12:00:00',
        '2030:03:14 24:00:00',
        '2030-03-14 12:00:00',
      ]) {
        expect(takenFrom(bad, null, phone), isNull, reason: '$bad');
      }
    });

    test('takenAt reads a file and is null for an unreadable one', () async {
      final dir = Directory.systemTemp.createTempSync('taken');
      addTearDown(() => dir.deleteSync(recursive: true));
      final f = File('${dir.path}/a.jpg')
        ..writeAsBytesSync(
          jpegWith({0x9003: '2030:03:14 08:00:00', 0x9011: '-07:00'}),
        );
      expect(await takenAt(f), at(today, 8, 0));
      expect(await takenAt(File('${dir.path}/none.jpg')), isNull);
    });

    test('shotTime keeps a usable time, else now and why', () {
      final old = now.plusSeconds(-8 * 86400);
      final later = now.plusSeconds(60);
      expect(shotTime(at(today, 9, 0), now), (at(today, 9, 0), null));
      expect(shotTime(null, now), (
        now,
        'This photo does not say when it was taken. Set when you ate it.',
      ));
      expect(shotTime(later, now), (
        now,
        "This photo's time is in the future. Set when you ate it.",
      ));
      expect(shotTime(old, now), (
        now,
        'This photo was taken Wed, Mar 6, over a week ago. Set when you ate it.',
      ));
      expect(feasible(now.plusSeconds(-maxPhotoAgeSec), now), isTrue);
    });

    test(
      'CopyPhotoWriter keeps the bytes and refuses an empty photo',
      () async {
        final dir = Directory.systemTemp.createTempSync('writer');
        addTearDown(() => dir.deleteSync(recursive: true));
        final src = File('${dir.path}/s.jpg')..writeAsBytesSync([1, 2, 3]);
        final out = File('${dir.path}/o.jpg');
        await const CopyPhotoWriter().write(src, out, now);
        expect(out.readAsBytesSync(), [1, 2, 3]);
        final empty = File('${dir.path}/e.jpg')..writeAsBytesSync(const []);
        expect(
          () => const CopyPhotoWriter().write(empty, out, now),
          throwsFormatException,
        );
      },
    );
  });

  test('ShrinkPhotoWriter asks the phone to shrink the photo into out, '
      'with the photo\'s time for its EXIF', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('test/files');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return (call.arguments as Map)['out'];
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    await const ShrinkPhotoWriter(channel)
        .write(File('/cache/shot.jpg'), File('/food/meal.jpg.tmp'), now);
    expect(calls.single.method, 'shrinkPhoto');
    expect(calls.single.arguments, {
      'source': '/cache/shot.jpg',
      'out': '/food/meal.jpg.tmp',
      'taken': '2030:03:14 15:07:00',
      'offset': '-07:00',
    });
  });

  group('estimates', () {
    test('editedRange keeps low at 0 or more and high above it', () {
      expect(editedRange(-20, 100).low, 0);
      expect(editedRange(300, 200).high, 301);
      expect(editedRange(300, 450).high, 450);
    });

    test('mealKcal sums the confirmed estimates of the photos', () {
      final dir = Directory('/food');
      final a = File('${dir.path}/${FoodLog.name(lunch)}');
      final b = File('${dir.path}/${FoodLog.name(lunch, 2)}');
      final meal = Meal(a, lunch, [a, b]);
      final all = confirmedEstimates(
        AppState.fold([
          for (final (i, e) in foodSeed.indexed) Entry(i + 1, now, e),
        ]).foodEstimates,
      );
      expect(mealKcal(meal, all), (450, 620));
      expect(mealKcal(Meal(b, lunch), all), isNull);
    });

    test('unconfirmed keeps everything but the confirmation', () {
      final e = foodSeed.whereType<FoodEstimate>().last;
      final u = unconfirmed(e);
      expect(u.confirmed, isFalse);
      expect(
        [
          u.meal,
          u.label,
          u.kcalLow,
          u.kcalHigh,
          u.barcode,
          u.brand,
          u.servings,
        ],
        [
          e.meal,
          e.label,
          e.kcalLow,
          e.kcalHigh,
          e.barcode,
          e.brand,
          e.servings,
        ],
      );
    });
  });

  group('scans', () {
    test('servingsText shows whole numbers bare, else one decimal', () {
      expect(servingsText(1), '1');
      expect(servingsText(2.5), '2.5');
      expect(servingsText(20), '20');
    });

    test('scannedEstimate rounds calories and steps past a taken second', () {
      final state = AppState.fold([
        for (final (i, e) in foodSeed.indexed) Entry(i + 1, now, e),
      ]);
      const p = Product('42', 'Bar', null, 133, '1 serving');
      final e = scannedEstimate(state, p, 1.5, yogurtAt);
      expect(e.meal, FoodLog.scanName(yogurtAt.plusSeconds(1)));
      expect(
        [e.kcalLow, e.kcalHigh, e.confirmed, e.servings],
        [200, 200, true, 1.5],
      );
      expect(scannedEstimate(state, p, 1, now).meal, FoodLog.scanName(now));
    });

    test('every lookup has its stage', () {
      expect(ScanStage.of(const Found(yogurt)), isA<ScanFound>());
      expect(
        [
          for (final l in const [NotFound(), NoCalories(), Offline(), Failed()])
            (ScanStage.of(l) as ScanProblem).title,
        ],
        [
          'Product not found',
          'No calories listed',
          'No connection',
          'Lookup failed',
        ],
      );
    });
  });
}
