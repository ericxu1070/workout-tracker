import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_camera.dart';
import 'package:repsilon/account/progress_photos.dart';

import 'keep_fixtures.dart';

Widget _page(Shelf shelf, Lens lens) => host(
  ProgressScreen(
    photos: shelf.photos,
    source: shelf.source,
    now: () => now,
    takenAt: (_) async => null,
    lens: lens,
    onBack: () {},
  ),
);

Future<void> _openCamera(WidgetTester tester) async {
  await tester.tap(find.text('Add photo'));
  await settle(tester);
  await tester.tap(find.text('Take photo'));
  await settle(tester);
}

Opacity? _ghost(WidgetTester tester) {
  final ghost = find.ancestor(
    of: find.bySemanticsLabel('Last progress photo'),
    matching: find.byType(Opacity),
  );
  return ghost.evaluate().isEmpty ? null : tester.widget<Opacity>(ghost.first);
}

void main() {
  testWidgets('the camera shows the last photo faintly over its view as a '
      'guide', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final lens = FakeLens(shelf);
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await _openCamera(tester);
    expect(lens.opened, [false]);
    final image = tester.widget<Image>(
      find.descendant(
        of: find.byType(CameraView),
        matching: find.byType(Image),
      ),
    );
    expect(
      (image.image as FileImage).file.path,
      endsWith('20300314T080000-0700.jpg'),
    );
    expect(_ghost(tester)?.opacity, 0.3);
    expect(find.bySemanticsLabel('Body outline'), findsNothing);
  });

  testWidgets('with no photo yet the camera shows a plain standing outline', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf();
    await tester.pumpWidget(_page(shelf, FakeLens(shelf)));
    await settle(tester);
    await _openCamera(tester);
    expect(find.bySemanticsLabel('Body outline'), findsOneWidget);
    expect(_ghost(tester), isNull);
  });

  testWidgets('the shutter keeps the shot in the private folder and the '
      'camera flips between back and front', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    final lens = FakeLens(shelf);
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await _openCamera(tester);
    await tester.tap(find.bySemanticsLabel('Use the front camera'));
    await settle(tester);
    expect(lens.opened, [false, true]);
    expect(find.bySemanticsLabel('Use the back camera'), findsOneWidget);
    await tester.tap(find.text('Take photo'));
    await settle(tester);
    expect(lens.shots, 1);
    expect(shelf.files, ['20300314T150700-0700.jpg']);
    expect(find.text('Mar 14'), findsOneWidget);
    expect(lens.closed, greaterThan(0));
  });

  testWidgets('the self-timer waits 3 or 10 seconds, counting down, and '
      'can be stopped', (tester) async {
    await screen(tester);
    final shelf = Shelf();
    final lens = FakeLens(shelf);
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await _openCamera(tester);
    await tester.tap(find.text('3 s timer'));
    await tester.pump();
    await tester.tap(find.text('Take photo'));
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(lens.shots, 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(lens.shots, 1);
    await settle(tester);
    expect(shelf.files, hasLength(1));

    await _openCamera(tester);
    await tester.tap(find.text('10 s timer'));
    await tester.pump();
    await tester.tap(find.text('Take photo'));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('6'), findsOneWidget);
    await tester.tap(find.text('Stop timer'));
    await tester.pump(const Duration(seconds: 10));
    expect(lens.shots, 1);
    expect(find.text('Take photo'), findsOneWidget);
  });

  testWidgets('a camera that cannot start says so and Back still leaves', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf();
    final lens = FakeLens(shelf)..fail = true;
    await tester.pumpWidget(_page(shelf, lens));
    await settle(tester);
    await _openCamera(tester);
    expect(find.textContaining('The camera could not start'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back').last);
    await settle(tester);
    expect(find.text('Progress photos'), findsOneWidget);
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

  test('the standing outline is a figure inside its box, the same on both '
      'sides', () {
    const size = Size(300, 400);
    final path = bodyOutline(size);
    final b = path.getBounds();
    expect(b.left, greaterThan(0));
    expect(b.right, lessThan(size.width));
    expect(b.top, greaterThan(0));
    expect(b.bottom, lessThan(size.height));
    expect(b.center.dx, closeTo(size.width / 2, 0.5));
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
