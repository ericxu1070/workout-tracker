import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/film.dart';
import 'package:repsilon/ui/components.dart' show PillButton;
import 'package:repsilon/account/align.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/account/timelapse.dart';
import 'package:repsilon/ui/theme.dart';

import 'keep_fixtures.dart';

Matcher _near(Offset o) => isA<Offset>()
    .having((p) => p.dx, 'dx', closeTo(o.dx, 1e-9))
    .having((p) => p.dy, 'dy', closeTo(o.dy, 1e-9));

Widget _page(
  Shelf shelf,
  List<TimelapseVideo> saved, {
  Palette? palette,
  double scale = 1,
}) => host(
  ProgressScreen(
    album: shelf.album,
    source: shelf.source,
    now: () => now,
    takenAt: (_) async => null,
    saveVideo: (v) async => saved.add(v),
    makeVideo: (_) => throw UnimplementedError(),
    send: (_, {made = false}) async {},
    onBack: () {},
  ),
  palette: palette,
  scale: scale,
);

Future<void> _sizes(WidgetTester tester, Shelf shelf) =>
    tester.runAsync(() async {
      for (final s in shelf.album.of(null)) {
        await photoSize(s.file);
      }
    });

Future<void> _openAlign(
  WidgetTester tester,
  Shelf shelf, {
  Palette? palette,
  double scale = 1,
}) async {
  await shelf.precache(tester);
  await _sizes(tester, shelf);
  await tester.pumpWidget(_page(shelf, [], palette: palette, scale: scale));
  await settle(tester);
  await openGroup(tester);
  await tester.tap(find.text('Align'));
  await settle(tester);
  await tester.pump();
}

void main() {
  const a = (Offset(0.2, 0.3), Offset(0.6, 0.5));

  test('the similarity is the identity for the same points, a shift for '
      'shifted points, and scales and turns with them', () {
    expect(similarity(a, a), (a: 1.0, b: 0.0, dx: 0.0, dy: 0.0));
    final shift = similarity(a, (
      a.$1 + const Offset(0.1, -0.2),
      a.$2 + const Offset(0.1, -0.2),
    ))!;
    expect(shift.a, closeTo(1, 1e-12));
    expect(shift.b, closeTo(0, 1e-12));
    expect(shift.dx, closeTo(0.1, 1e-12));
    expect(shift.dy, closeTo(-0.2, 1e-12));
    final twice = similarity(a, (a.$1 * 2, a.$2 * 2))!;
    expect(place(twice, const Offset(0.4, 0.4)), _near(const Offset(0.8, 0.8)));
    final turn = similarity(
      (Offset.zero, const Offset(1, 0)),
      (Offset.zero, const Offset(0, 1)),
    )!;
    expect(turn.a, closeTo(0, 1e-12));
    expect(turn.b, closeTo(1, 1e-12));
    expect(place(turn, const Offset(0, 2)), _near(const Offset(-2, 0)));
    expect(similarity((a.$1, a.$1), a), isNull, reason: 'points that meet');
  });

  test('alignment lands a photo\'s points on the reference\'s in the frame, '
      'whatever the shapes, and back again', () {
    const tall = Size(1080, 1920);
    const wide = Size(4000, 3000);
    const ref = (Offset(0.4, 0.2), Offset(0.45, 0.7));
    const points = (Offset(0.3, 0.55), Offset(0.7, 0.6));
    final s = alignment(wide, points, tall, ref)!;
    for (final (p, q) in [(points.$1, ref.$1), (points.$2, ref.$2)]) {
      expect(
        place(s, onFrame(alignFrame, wide, p)),
        _near(onFrame(alignFrame, tall, q)),
      );
    }
    expect(math.atan2(s.b, s.a), isNot(closeTo(0, 0.1)), reason: 'it turns');
    final back = alignment(tall, ref, wide, points)!;
    for (final p in [const Offset(0.1, 0.9), const Offset(0.5, 0.5)]) {
      final at = onFrame(alignFrame, wide, p);
      expect(place(back, place(s, at)), _near(at));
    }
    expect(
      onPhoto(alignFrame, wide, onFrame(alignFrame, wide, points.$1)),
      _near(points.$1),
    );
  });

  test('points in the other order than the reference\'s never turn a photo '
      'upside down', () {
    const image = Size(3000, 4000);
    const left = Offset(0.35, 0.4);
    const right = Offset(0.65, 0.42);
    const ref = (Offset(0.4, 0.45), Offset(0.6, 0.45));
    final same = alignment(image, (left, right), image, ref)!;
    final other = alignment(image, (right, left), image, ref)!;
    expect(same.a, greaterThan(0));
    expect(other, same);
    const top = Offset(0.5, 0.2);
    const bottom = Offset(0.5, 0.8);
    expect(alignment(image, (bottom, top), image, (top, bottom)), (
      a: 1.0,
      b: 0.0,
      dx: 0.0,
      dy: 0.0,
    ));
  });

  test('points and the reference are kept by file name beside the frames, '
      'a bad value loses only them, and a delete forgets them', () async {
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final [old, mid, newest] = album.of(null);
    final bytes = newest.file.readAsBytesSync();
    album.frame(newest.file, (x: 0, y: 0, zoom: 2));
    expect(album.reference(album.of(null)), isNull);
    album.anchor(mid.file, a);
    album.anchor(newest.file, (const Offset(0.5, 0.1), const Offset(0.5, 0.9)));
    expect(shelf.album.reference(album.of(null))?.path, mid.file.path);
    album.makeReference(album.of(null), newest.file);
    final read = shelf.album;
    expect(read.anchors(mid.file), a);
    expect(read.anchors(old.file), isNull);
    expect(read.reference(read.of(null))?.path, newest.file.path);
    expect(newest.file.readAsBytesSync(), bytes, reason: 'never touched');

    Map<String, Object?> json() =>
        jsonDecode(album.file.readAsStringSync()) as Map<String, Object?>;
    for (final bad in [
      'near',
      [1, 2],
      3,
    ]) {
      album.file.writeAsStringSync(jsonEncode({...json(), 'anchors': bad}));
      final b = shelf.album;
      expect(b.anchors(mid.file), isNull);
      expect(b.framing(newest.file), (x: 0.0, y: 0.0, zoom: 2.0));
      expect(b.of(null), hasLength(3));
    }
    album.file.writeAsStringSync(
      jsonEncode({
        ...json(),
        'anchors': {
          mid.file.uri.pathSegments.last: [-0.5, 0.25, 1.5, 2],
        },
      }),
    );
    expect(shelf.album.anchors(mid.file), (
      const Offset(0, 0.25),
      const Offset(1, 1),
    ));
    album.anchor(mid.file, a);
    expect(await album.remove([newest]), isTrue);
    expect(json()['references'], isEmpty);
    expect((json()['anchors']! as Map).keys, [mid.file.uri.pathSegments.last]);
    expect(album.reference(album.of(null))?.path, mid.file.path);
  });

  testWidgets('Align steps through the photos oldest first: drag a point, '
      'Next carries the points on, Skip leaves a photo unaligned, Done keeps '
      'them, and the timelapse moves each photo onto the reference', (
    tester,
  ) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    await _openAlign(tester, shelf);
    final [old, mid, newest] = shelf.album.of(null);
    expect(find.textContaining('1 of 3'), findsOneWidget);
    final one = find.bySemanticsLabel('Point 1');
    final from = tester.getCenter(one);
    await tester.drag(one, const Offset(40, -60));
    await tester.pump();
    final dragged = tester.getCenter(one);
    expect(dragged.dx, greaterThan(from.dx + 10));
    expect(dragged.dy, lessThan(from.dy - 20));
    await tester.tap(find.text('Next'));
    await tester.pump();
    final first = shelf.album.anchors(old.file)!;
    expect(first.$1.dy, lessThan(startAnchors.$1.dy));
    expect(find.textContaining('2 of 3'), findsOneWidget);
    expect(
      tester.getCenter(one),
      dragged,
      reason: 'it starts with the points before',
    );
    expect(find.byType(Opacity), findsWidgets, reason: 'the ghost');
    await tester.drag(find.bySemanticsLabel('Point 2'), const Offset(0, 40));
    await tester.pump();
    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(shelf.album.anchors(mid.file), isNull);
    await tester.drag(find.bySemanticsLabel('Point 2'), const Offset(30, 0));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(find.byType(AlignEditor), findsNothing);
    expect(shelf.album.anchors(newest.file), isNot(first));
    expect(shelf.album.reference(shelf.album.of(null))?.path, old.file.path);

    await decoded(tester, find.byType(LinedPhoto));
    final moves = <bool>[];
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 600));
      moves.addAll([
        for (final t in tester.widgetList<Transform>(
          find.ancestor(
            of: find.descendant(
              of: find.byType(LinedPhoto),
              matching: find.byType(RawImage),
            ),
            matching: find.byType(Transform),
          ),
        ))
          !t.transform.isIdentity(),
      ]);
    }
    expect(moves, contains(true), reason: 'the newest photo moves');
  });

  testWidgets('each point moves by its screen-reader actions, never off the '
      'frame, and Align to this photo makes the reference', (tester) async {
    await screen(tester);
    final handle = tester.ensureSemantics();
    final shelf = Shelf().seeded();
    await _openAlign(tester, shelf);
    List<String?> actions(String label) => [
      for (final id
          in tester
                  .getSemantics(find.bySemanticsLabel(label))
                  .getSemanticsData()
                  .customSemanticsActionIds ??
              [])
        CustomSemanticsAction.getAction(id)!.label,
    ];
    void act(String of, String label) {
      final node = tester.semantics.find(find.bySemanticsLabel(of));
      node.owner!.performAction(
        node.id,
        SemanticsAction.customAction,
        CustomSemanticsAction.getIdentifier(
          CustomSemanticsAction(label: label),
        ),
      );
    }

    expect(actions('Point 1'), [
      'Move Point 1 up',
      'Move Point 1 down',
      'Move Point 1 left',
      'Move Point 1 right',
    ]);
    final from = tester.getCenter(find.bySemanticsLabel('Point 2'));
    act('Point 2', 'Move Point 2 right');
    await tester.pump();
    expect(
      tester.getCenter(find.bySemanticsLabel('Point 2')).dx,
      greaterThan(from.dx),
    );
    for (var i = 0; i < 30; i++) {
      if (!actions('Point 1').contains('Move Point 1 up')) break;
      act('Point 1', 'Move Point 1 up');
      await tester.pump();
    }
    expect(actions('Point 1'), isNot(contains('Move Point 1 up')));
    await tester.tap(find.text('Next'));
    await tester.pump();
    final [old, mid, _] = shelf.album.of(null);
    expect(shelf.album.anchors(old.file)!.$1.dy, greaterThanOrEqualTo(0));
    await tester.tap(find.text('Align to this photo'));
    await tester.pump();
    expect(shelf.album.reference(shelf.album.of(null))?.path, mid.file.path);
    expect(find.textContaining('2 of 3, the reference'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Save video hands each aligned photo its move and the others '
      'none', (tester) async {
    await screen(tester);
    final shelf = Shelf().seeded();
    final album = shelf.album;
    final [old, _, newest] = album.of(null);
    album.anchor(old.file, a);
    album.anchor(newest.file, (
      a.$1 + const Offset(0.1, 0),
      a.$2 + const Offset(0.1, 0),
    ));
    final saved = <TimelapseVideo>[];
    await shelf.precache(tester);
    await _sizes(tester, shelf);
    await tester.pumpWidget(_page(shelf, saved));
    await settle(tester);
    await openGroup(tester);
    await tester.tap(find.bySemanticsLabel('Share'));
    await settle(tester);
    await tester.tap(find.widgetWithText(PillButton, 'Save video'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    final [first, unaligned, last] = saved.single.aligns;
    expect(first, (a: 1.0, b: 0.0, dx: 0.0, dy: 0.0));
    expect(unaligned, isNull);
    expect(last!.dx, lessThan(0));
  });
}
