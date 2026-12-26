import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show SemanticsRole, Tristate;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_camera.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/ui/icons.dart';
import 'package:repsilon/ui/theme.dart';

import 'keep_fixtures.dart';

Widget _page(Shelf shelf, Lens lens) => host(
  ProgressScreen(
    album: shelf.album,
    source: shelf.source,
    now: () => now,
    takenAt: (_) async => null,
    lens: lens,
    onBack: () {},
  ),
);

Future<void> _openCamera(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Add photo'));
  await settle(tester);
}

String? _ghostName(WidgetTester tester) {
  final images = find.descendant(
    of: find.byType(CameraView),
    matching: find.byType(Image),
  );
  if (images.evaluate().isEmpty) return null;
  final image = tester.widget<Image>(images.first).image as FileImage;
  return image.file.uri.pathSegments.last;
}

Opacity? _ghost(WidgetTester tester) {
  final ghost = find.ancestor(
    of: find.bySemanticsLabel('Last progress photo'),
    matching: find.byType(Opacity),
  );
  return ghost.evaluate().isEmpty ? null : tester.widget<Opacity>(ghost.first);
}

/// The round button of the open camera, which has no text.
final _shutter = find.descendant(
  of: find.byType(CameraView),
  matching: find.bySemanticsLabel('Take photo'),
);

void main() {
  testWidgets('the camera shows the last photo faintly over its view as a '
      'guide', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded('Face');
    final lens = FakeLens(shelf);
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await openGroup(tester, 'Face');
    await _openCamera(tester);
    expect(lens.opened, [false]);
    final image = tester.widget<Image>(
      find.ancestor(
        of: find.bySemanticsLabel('Last progress photo'),
        matching: find.byType(Image),
      ),
    );
    expect(
      (image.image as FileImage).file.path,
      endsWith('20300314T080000-0700.jpg'),
    );
    expect(_ghost(tester)?.opacity, ghostOpacity);
    expect(ghostOpacity, lessThan(0.3));
    expect(outlineOpacity, lessThan(0.8));
  });

  testWidgets('a group\'s first photo has no guide, and each next one '
      'shows the previous photo of the same group', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    shelf.album.create('Arms');
    final lens = FakeLens(shelf);
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await openGroup(tester, 'Arms');
    expect(find.text('No Arms photos yet'), findsOneWidget);

    await _openCamera(tester);
    expect(_ghostName(tester), isNull);
    expect(find.bySemanticsLabel('Last progress photo'), findsNothing);
    await tester.tap(_shutter);
    await settle(tester);
    expect(find.text('Mar 14'), findsOneWidget);

    await _openCamera(tester);
    expect(_ghostName(tester), '20300314T150700-0700.jpg');
  });

  testWidgets('the shutter keeps the shot in the private folder and the '
      'camera flips between back and front', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    final lens = FakeLens(shelf);
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await openGroup(tester, 'Face');
    await _openCamera(tester);
    expect(
      find.byWidgetPredicate(
        (w) => w is GlyphIcon && w.glyph == Glyph.switchCamera,
      ),
      findsOneWidget,
    );
    await tester.tap(find.bySemanticsLabel('Use the front camera'));
    await settle(tester);
    expect(lens.opened, [false, true]);
    expect(find.bySemanticsLabel('Use the back camera'), findsOneWidget);
    await tester.tap(_shutter);
    await settle(tester);
    expect(lens.shots, 1);
    expect(shelf.files, ['20300314T150700-0700.jpg']);
    expect(find.text('Mar 14'), findsOneWidget);
    expect(lens.closed, greaterThan(0));
  });

  testWidgets('the flash is off until it is turned on, off again on the other '
      'camera, and not offered by a camera without one', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    final lens = FakeLens(shelf);
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await openGroup(tester, 'Face');
    await _openCamera(tester);
    expect(lens.lit, isFalse);
    await tester.tap(find.text('Flash off'));
    await settle(tester);
    expect(lens.lit, isTrue);
    expect(find.text('Flash on'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Use the front camera'));
    await settle(tester);
    expect(lens.lit, isFalse);
    expect(find.text('Flash off'), findsOneWidget);
    lens.hasFlash = false;
    await tester.tap(find.bySemanticsLabel('Use the back camera'));
    await settle(tester);
    expect(find.textContaining('Flash'), findsNothing);
    expect(_shutter, findsOneWidget);
  });

  testWidgets('a flash change that ends after a flip does not light the chip', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf();
    final stall = Completer<void>();
    final lens = FakeLens(shelf)..flashStall = stall;
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await openGroup(tester, 'Face');
    await _openCamera(tester);
    await tester.tap(find.text('Flash off'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Use the front camera'));
    await settle(tester);
    stall.complete();
    await settle(tester);
    expect(lens.lit, isFalse);
    expect(find.text('Flash off'), findsOneWidget);
  });

  testWidgets('a phone without a front and a back camera shows no flip', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf();
    final lens = FakeLens(shelf)..flips = false;
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await openGroup(tester, 'Face');
    await _openCamera(tester);
    expect(_shutter, findsOneWidget);
    expect(find.bySemanticsLabel('Use the front camera'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is GlyphIcon && w.glyph == Glyph.switchCamera,
      ),
      findsNothing,
    );
  });

  testWidgets('the camera shows 3 by 4 as wide as the page, with every '
      'control under it', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    await tester.pumpWidget(_page(shelf, FakeLens(shelf)));
    await settle(tester);
    await openGroup(tester, 'Face');
    await _openCamera(tester);
    final view = tester.getRect(
      find.descendant(
        of: find.byType(CameraView),
        matching: find.byType(AspectRatio),
      ),
    );
    expect(view.width, 360 - 2 * Space.lg);
    expect(view.height, moreOrLessEquals(view.width * 4 / 3));
    for (final control in [
      find.text('Timer off'),
      find.descendant(
        of: find.byType(CameraView),
        matching: find.text('Library'),
      ),
      _shutter,
      find.bySemanticsLabel('Use the front camera'),
    ]) {
      expect(tester.getRect(control).top, greaterThanOrEqualTo(view.bottom));
    }
  });

  Future<void> pickTimer(WidgetTester tester, String from, String to) async {
    await tester.tap(find.text(from));
    await settle(tester);
    final chip = tester.getRect(find.text(from));
    for (final t in ['Off', '3 s', '5 s', '10 s']) {
      expect(tester.getRect(find.text(t)).bottom, lessThan(chip.top));
    }
    await tester.tap(find.text(to));
    await settle(tester);
    expect(find.text('Off'), findsNothing);
  }

  testWidgets('the self-timer is a menu opened over its chip, Off, 3, 5 '
      'and 10 seconds; it counts down and can be stopped', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    final lens = FakeLens(shelf);
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await openGroup(tester, 'Face');
    await _openCamera(tester);
    expect(find.bySemanticsLabel('Self-timer: Off'), findsOneWidget);
    await tester.tap(find.text('Timer off'));
    await settle(tester);
    final menu = tester.getSemantics(find.bySemanticsLabel('Self-timer'));
    expect(menu.getSemanticsData().role, SemanticsRole.menu);
    final off = tester.getSemantics(find.bySemanticsLabel('Off'));
    expect(off.getSemanticsData().role, SemanticsRole.menuItem);
    expect(off.flagsCollection.isSelected, Tristate.isTrue);
    expect(
      find.byWidgetPredicate((w) => w is GlyphIcon && w.glyph == Glyph.check),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(180, 400));
    await settle(tester);
    expect(find.text('5 s'), findsNothing);
    expect(lens.shots, 0);
    expect(_shutter, findsOneWidget);
    await pickTimer(tester, 'Timer off', '5 s');
    expect(find.text('5 s timer'), findsOneWidget);
    expect(find.bySemanticsLabel('Self-timer: 5 s'), findsOneWidget);
    await tester.tap(_shutter);
    await tester.pump();
    expect(find.text('5'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('4'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3900));
    expect(lens.shots, 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(lens.shots, 1);
    await settle(tester);
    expect(shelf.files, hasLength(1));

    await _openCamera(tester);
    await pickTimer(tester, 'Timer off', '10 s');
    await tester.tap(_shutter);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('6'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Stop timer'));
    await tester.pump(const Duration(seconds: 10));
    expect(lens.shots, 1);
    expect(_shutter, findsOneWidget);
  });

  testWidgets('a camera that cannot start says so and Back still leaves', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf();
    final lens = FakeLens(shelf)..fail = true;
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await openGroup(tester, 'Face');
    await _openCamera(tester);
    expect(find.textContaining('The camera could not start'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back').last);
    await settle(tester);
    expect(find.text('No Face photos yet'), findsOneWidget);
    expect(find.textContaining('The camera could not start'), findsNothing);
  });

  test('the outline keeps a figure\'s edges and nothing of its flat '
      'insides or backdrop', () {
    const w = 40;
    const h = 40;
    final rgba = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final inside = x >= 10 && x < 30 && y >= 10 && y < 30;
        rgba.fillRange((y * w + x) * 4, (y * w + x) * 4 + 3, inside ? 220 : 30);
        rgba[(y * w + x) * 4 + 3] = 255;
      }
    }
    final edges = outlineOf(rgba, w, h);
    bool on(int x, int y) => edges[(y * w + x) * 4 + 3] == 255;
    expect(on(10, 20), isTrue);
    expect(on(29, 20), isTrue);
    expect(on(20, 9), isTrue);
    expect(on(20, 20), isFalse);
    expect(on(2, 2), isFalse);
    expect(on(35, 35), isFalse);
  });

  testWidgets('the last photo\'s outline is drawn from its pixels', (
    tester,
  ) async {
    final shelf = Shelf().seeded();
    final photo = shelf.photos.meals().last.file;
    final image = await tester.runAsync(() => outlineImage(photo, width: 60));
    expect(image, isNotNull);
    expect((image!.width, image.height), (60, 80));
    final data = await tester.runAsync(image.toByteData);
    final px = data!.buffer.asUint8List();
    final on = [for (var i = 3; i < px.length; i += 4) px[i] == 255];
    expect(on.where((b) => b).length, inInclusiveRange(60, 60 * 80 ~/ 4));
    image.dispose();
  });
}
