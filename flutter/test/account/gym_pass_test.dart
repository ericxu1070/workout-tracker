import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/gym_pass_ui.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/settings/store.dart';

import 'keep_fixtures.dart';

/// One made-up number each format holds, and one it cannot.
const _numbers = {
  PassFormat.code128: ('NB-0420-1337-9001-ABCD-X', 'Café'),
  PassFormat.code39: ('NB 0420-1337-9001-ABCD-X', 'nb0420'),
  PassFormat.ean13: ('400638133393', '40063813339'),
  PassFormat.qr: ('https://example.com/pass/0420-1337-9001', ''),
  PassFormat.pdf417: ('NB|0420|1337|9001|2030-12-31', ''),
};

final _shots = Platform.environment['BARCODE_SHOTS'];

/// Each sample read back from its pixels: for a row of bars, its bar and
/// space widths in modules; for a block, its modules across and down and a
/// checksum of their bits. Each was decoded to its number by ZXing C++
/// before it was pinned.
const _pinned = {
  PassFormat.code128: '2114121133211311231221321131411213222212313111411221321131411221321321133111411221321131412141212221223111411221321113231311231313211123131221323311211131412331112',
  PassFormat.code39: '1211212111111121122111211211211221112111111221211111122111211122111121111221211112111121212112111121212211111121221111111112112121121111212111221121111112212111111221211121121111211211112121211112112111211211212121121111111122112112111121211211211121121121211',
  PassFormat.ean13:
      '11132111123111414113121122211111141114111411311214112221111',
  PassFormat.qr: '29x29:234037305',
  PassFormat.pdf417: '103x13:450400851',
};

/// The modules [ink] (0 black, 255 white, anything else fails) draws in a
/// [width] by [height] pixel area: every pixel pure, every run a whole
/// number of the narrowest one.
String readBack(
  int Function(int x, int y) ink,
  int width,
  int height, {
  required bool twoD,
}) {
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      expect(ink(x, y), anyOf(0, 255), reason: 'grey at $x, $y');
    }
  }
  final dark = [
    for (var y = 0; y < height; y++)
      for (var x = 0; x < width; x++)
        if (ink(x, y) == 0) (x, y),
  ];
  final x0 = dark.map((p) => p.$1).reduce(math.min);
  final x1 = dark.map((p) => p.$1).reduce(math.max) + 1;
  final y0 = dark.map((p) => p.$2).reduce(math.min);
  final y1 = dark.map((p) => p.$2).reduce(math.max) + 1;
  List<int> runs(List<bool> line) {
    final out = <int>[];
    for (final (i, b) in line.indexed) {
      if (i > 0 && b == line[i - 1]) {
        out[out.length - 1]++;
      } else {
        out.add(1);
      }
    }
    return out;
  }

  List<bool> row(int y) => [for (var x = x0; x < x1; x++) ink(x, y) == 0];
  List<bool> column(int x) => [for (var y = y0; y < y1; y++) ink(x, y) == 0];
  final across = [for (var y = y0; y < y1; y++) ...runs(row(y))];
  final k = across.reduce(math.min);
  expect(across.every((r) => r % k == 0), isTrue, reason: 'module $k px');
  if (!twoD) {
    return runs(row((y0 + y1) ~/ 2)).map((r) => r ~/ k).join();
  }
  final down = [for (var x = x0; x < x1; x++) ...runs(column(x))];
  final kd = down.reduce(math.min);
  expect(down.every((r) => r % kd == 0), isTrue, reason: 'row $kd px');
  final cols = (x1 - x0) ~/ k;
  final rows = (y1 - y0) ~/ kd;
  var sum = 0;
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      final bit = ink(x0 + c * k + k ~/ 2, y0 + r * kd + kd ~/ 2) == 0 ? 1 : 0;
      sum = (sum * 31 + bit) % 1000000007;
    }
  }
  return '${cols}x$rows:$sum';
}

void main() {
  test(
    'the pass round-trips through its store as three plain strings',
    () async {
      final store = MemoryStore();
      final passes = PassStore(store);
      var told = 0;
      passes.addListener(() => told++);
      expect(passes.pass, isNull);
      for (final f in PassFormat.values) {
        final p = (
          gym: 'Northside Barbell Club',
          number: _numbers[f]!.$1,
          format: f,
        );
        await passes.save(p);
        expect(PassStore(store).pass, p);
        expect(
          {for (final k in store.keys) k: store[k]},
          {
            'gym': 'Northside Barbell Club',
            'number': _numbers[f]!.$1,
            'format': f.name,
          },
        );
      }
      await passes.save(null);
      expect(PassStore(store).pass, isNull);
      expect(store.keys, isEmpty);
      expect(told, PassFormat.values.length + 1);
    },
  );

  test('a stored format this build does not know reads as no pass', () async {
    final store = MemoryStore();
    await store.put('gym', 'Northside');
    await store.put('number', '1');
    await store.put('format', 'aztec');
    expect(PassStore(store).pass, isNull);
  });

  test('each format takes the numbers it can draw, and refuses the rest', () {
    for (final MapEntry(key: f, value: (good, bad)) in _numbers.entries) {
      expect(f.fits(good), isTrue, reason: '${f.label} $good');
      expect(f.fits(bad), isFalse, reason: '${f.label} "$bad"');
    }
    expect(PassFormat.ean13.fits('4006381333931'), isTrue);
    expect(PassFormat.ean13.fits('4006381333932'), isFalse);
  });

  for (final dpr in [2.0, 3.0]) {
    for (final f in PassFormat.values) {
      testWidgets(
        '${f.label} at ${dpr}x on the narrowest card draws whole-pixel '
        'modules, pure black on white, that read back as its pinned pattern',
        (tester) async {
          tester.view
            ..devicePixelRatio = dpr
            ..physicalSize = Size(320 * dpr, 900 * dpr);
          addTearDown(tester.view.reset);
          final number = _numbers[f]!.$1;
          final boundary = GlobalKey();
          await tester.pumpWidget(
            host(
              Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 256,
                  child: RepaintBoundary(
                    key: boundary,
                    child: BarcodeView((
                      gym: 'Northside',
                      number: number,
                      format: f,
                    ), maxSquare: 200),
                  ),
                ),
              ),
            ),
          );
          final bars = find.descendant(
            of: find.byType(BarcodeView),
            matching: find.byType(CustomPaint),
          );
          final at =
              (tester.getTopLeft(bars) -
                  tester.getTopLeft(find.byKey(boundary))) *
              dpr;
          final size = tester.getSize(bars) * dpr;
          final box = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(boundary),
          );
          final (rgba, stride) = (await tester.runAsync(() async {
            final image = await box.toImage(pixelRatio: dpr);
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            if (_shots != null) {
              final png = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              File('$_shots/${f.name}-$dpr.png')
                ..createSync(recursive: true)
                ..writeAsBytesSync(png!.buffer.asUint8List());
            }
            final w = image.width;
            image.dispose();
            return (data!, w);
          }))!;
          final read = readBack(
            (x, y) => rgba.getUint8(
              ((at.dy.round() + y) * stride + at.dx.round() + x) * 4,
            ),
            size.width.round(),
            size.height.round(),
            twoD: f.twoD,
          );
          expect(read, _pinned[f]);
        },
      );
    }
  }

  for (final f in PassFormat.values) {
    test('${f.label}\'s module grid for the home-screen widget reads back as '
        'its pinned pattern', () {
      final m = f.modules(_numbers[f]!.$1);
      expect(m.bits.length, m.cols * m.rows);
      expect(m.cell, f.twoD ? greaterThan(0) : 0);
      final high = f.twoD ? m.cell : 4;
      final read = readBack(
        (x, y) => m.bits[(y ~/ high).clamp(0, m.rows - 1) * m.cols + x] == '1'
            ? 0
            : 255,
        m.cols,
        m.rows * high,
        twoD: f.twoD,
      );
      expect(read, _pinned[f]);
    });
  }

  testWidgets(
    'the card shows the gym and its barcode, opens full screen and leads to Edit',
    (tester) async {
      await screen(tester);
      final taps = <String>[];
      await tester.pumpWidget(
        host(
          ListView(
            children: [
              PassCard(
                pass,
                onOpen: () => taps.add('open'),
                onEdit: () => taps.add('edit'),
              ),
            ],
          ),
        ),
      );
      expect(find.text('Northside Barbell Club'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp(
            '^Show Northside Barbell Club pass full screen.*'
            'Code 128 barcode, 0420 1337 9001',
            dotAll: true,
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Northside Barbell Club'));
      await tester.tap(find.text('Edit gym pass'));
      expect(taps, ['open', 'edit']);
    },
  );

  testWidgets(
    'full screen sets the brightness to full while it shows and gives it back on close',
    (tester) async {
      await screen(tester);
      final bright = <bool>[];
      await tester.pumpWidget(
        host(
          PassScreen(
            pass,
            brighten: (on) async => bright.add(on),
            onBack: () {},
            onEdit: () => bright.add(false),
          ),
        ),
      );
      expect(bright, [true]);
      await tester.tap(find.text('Edit'));
      expect(bright, [true, false]);
      bright.removeLast();
      expect(find.text('Northside Barbell Club'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Code 128 barcode, 0420 1337 9001'),
        findsOneWidget,
      );
      await tester.pumpWidget(host(const SizedBox()));
      expect(bright, [true, false]);
    },
  );

  testWidgets('no barcode kind sits alone on a row under fuller ones, at any '
      'width or text size', (tester) async {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (var width = 320.0; width <= 440; width += 4) {
        await screen(tester, width: width);
        await tester.pumpWidget(
          host(
            PassEditScreen(
              pass: null,
              scan: null,
              onSave: (_) {},
              onRemove: () {},
              onBack: () {},
            ),
            scale: scale,
          ),
        );
        final rows = <double, int>{};
        for (final f in PassFormat.values) {
          final top = tester.getTopLeft(find.text(f.label)).dy;
          rows[top] = (rows[top] ?? 0) + 1;
        }
        final at = '$width dp at ${scale * 100}%: $rows';
        expect(
          rows.values.every((c) => c == 1) || !rows.values.contains(1),
          isTrue,
          reason: at,
        );
      }
    }
  });

  testWidgets(
    'a pass is saved once it has a name and a number its format draws',
    (tester) async {
      await screen(tester);
      final saved = <GymPass>[];
      await tester.pumpWidget(
        host(
          PassEditScreen(
            pass: null,
            scan: null,
            onSave: saved.add,
            onRemove: () {},
            onBack: () {},
          ),
        ),
      );
      expect(find.text('Scan barcode'), findsNothing);
      expect(find.text('Remove gym pass'), findsNothing);
      final fields = find.byType(EditableText);
      await tester.enterText(fields.first, 'Northside Barbell Club');
      await tester.tap(find.text('EAN-13'));
      await tester.enterText(fields.last, '12AB');
      await tester.pump();
      expect(
        find.text('EAN-13 cannot hold this number. 12 or 13 digits.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Save pass'));
      expect(saved, isEmpty);
      await tester.enterText(fields.last, '400638133393');
      await tester.pump();
      expect(
        find.bySemanticsLabel('EAN-13 barcode, 400638133393'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Save pass'));
      await tester.tap(find.text('Save pass'));
      expect(saved, [
        (
          gym: 'Northside Barbell Club',
          number: '400638133393',
          format: PassFormat.ean13,
        ),
      ]);
    },
  );

  testWidgets(
    'a scan fills the number and its format, and a scanner that cannot start says to type it',
    (tester) async {
      await screen(tester);
      final scans = <ScanResult>[
        const ScanCode('NB|0420|1337', 'pdf417'),
        const ScanCannotStart(),
      ];
      var removed = 0;
      await tester.pumpWidget(
        host(
          PassEditScreen(
            pass: pass,
            scan: () async => scans.removeAt(0),
            onSave: (_) {},
            onRemove: () => removed++,
            onBack: () {},
          ),
        ),
      );
      await tester.tap(find.text('Scan barcode'));
      await tester.pump();
      expect(find.text('NB|0420|1337'), findsWidgets);
      expect(
        find.bySemanticsLabel('PDF417 barcode, NB|0420|1337'),
        findsOneWidget,
      );
      await tester.tap(find.text('Scan barcode'));
      await tester.pump();
      expect(
        find.textContaining('could not start on this phone'),
        findsOneWidget,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pump();
      await tester.tap(find.text('Remove gym pass'));
      expect(removed, 1);
    },
  );
}
