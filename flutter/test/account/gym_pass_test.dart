import 'dart:io';
import 'dart:ui' as ui;

import 'package:barcode/barcode.dart';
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
  PassFormat.code128: ('NB-0420-1337', 'Café'),
  PassFormat.code39: ('NB 0420-1337', 'nb0420'),
  PassFormat.ean13: ('400638133393', '40063813339'),
  PassFormat.qr: ('https://example.com/pass/0420', ''),
  PassFormat.pdf417: ('NB|0420|1337|2030-12-31', ''),
};

final _shots = Platform.environment['BARCODE_SHOTS'];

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

  for (final f in PassFormat.values) {
    testWidgets(
      '${f.label} draws on whole pixels, pure black on white, and reads back as its modules',
      (tester) async {
        tester.view
          ..devicePixelRatio = 3
          ..physicalSize = const Size(360 * 3, 900 * 3);
        addTearDown(tester.view.reset);
        final pass = (gym: 'Northside', number: _numbers[f]!.$1, format: f);
        final boundary = GlobalKey();
        await tester.pumpWidget(
          host(
            Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 360,
                child: RepaintBoundary(key: boundary, child: BarcodeView(pass)),
              ),
            ),
          ),
        );
        final bars = find.descendant(
          of: find.byType(BarcodeView),
          matching: find.byType(CustomPaint),
        );
        final size = tester.getSize(bars);
        final origin =
            tester.getTopLeft(bars) - tester.getTopLeft(find.byKey(boundary));
        final boundaryBox = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(boundary),
        );
        final (rgba, width) = (await tester.runAsync(() async {
          final image = await boundaryBox.toImage(pixelRatio: 3);
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          if (_shots != null) {
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$_shots/${f.name}.png')
              ..createSync(recursive: true)
              ..writeAsBytesSync(png!.buffer.asUint8List());
          }
          final w = image.width;
          image.dispose();
          return (data!, w);
        }))!;
        int px(double x, double y) {
          final at =
              (((origin.dy + y) * 3).floor() * width +
                  ((origin.dx + x) * 3).floor()) *
              4;
          return rgba.getUint8(at);
        }

        for (var y = 0.0; y < size.height; y += 1 / 3) {
          for (var x = 0.0; x < size.width; x += 1 / 3) {
            expect(px(x, y), anyOf(0, 255), reason: 'grey at $x, $y');
          }
        }
        final elements = f.barcode.make(
          pass.number,
          width: size.width,
          height: size.height,
        );
        var read = 0;
        for (final e in elements) {
          if (e is! BarcodeBar || e.width * 3 < 2 || e.height * 3 < 2) {
            continue;
          }
          expect(
            px(e.left + e.width / 2, e.top + e.height / 2),
            e.black ? 0 : 255,
          );
          read++;
        }
        expect(read, greaterThan(10));
      },
    );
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
          ),
        ),
      );
      expect(bright, [true]);
      expect(find.text('Northside Barbell Club'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Code 128 barcode, 0420 1337 9001'),
        findsOneWidget,
      );
      await tester.pumpWidget(host(const SizedBox()));
      expect(bright, [true, false]);
    },
  );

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
