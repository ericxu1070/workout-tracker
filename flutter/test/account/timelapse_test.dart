import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:repsilon/account/film.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/account/timelapse.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/ui/components.dart';

import 'keep_fixtures.dart';

Widget _page(Shelf shelf, List<TimelapseVideo> saved) => host(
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
);

Future<void> _open(
  WidgetTester tester,
  Shelf shelf,
  List<TimelapseVideo> saved,
) async {
  await screen(tester);
  await tester.pumpWidget(_page(shelf, saved));
  await settle(tester);
  await openGroup(tester);
}

Future<void> _play(WidgetTester tester) async {
  await tester.tap(find.text('Play'));
  await tester.pump();
}

/// The photos in the frame, the one fading in last.
Finder get _photos => find.byType(LinedPhoto);

String _showing(WidgetTester tester) =>
    tester.widgetList<LinedPhoto>(_photos).last.photo.uri.pathSegments.last;

double _topOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find.ancestor(of: _photos.last, matching: find.byType(Opacity)).first,
    )
    .opacity;

const _jan = '20300113T080000-0700.jpg';
const _feb = '20300212T080000-0700.jpg';
const _mar = '20300314T080000-0700.jpg';

/// Picks [choice] on the Save video sheet and shuts the sheet.
Future<void> _onSheet(WidgetTester tester, String choice) async {
  await tester.tap(find.bySemanticsLabel('Share'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(choice).first);
  await tester.tapAt(const Offset(10, 10));
  await tester.pumpAndSettle();
}

void main() {
  test('each photo holds its slot and fades in through the first half, '
      'looping', () {
    const slot = Duration(milliseconds: 400);
    Duration ms(int n) => Duration(milliseconds: n);
    expect(timelapseAt(Duration.zero, 3, slot, true), (0, 1.0));
    expect(timelapseAt(ms(399), 3, slot, true), (0, 1.0));
    expect(timelapseAt(ms(400), 3, slot, true), (1, 0.0));
    expect(timelapseAt(ms(500), 3, slot, true), (1, 0.5));
    expect(timelapseAt(ms(600), 3, slot, true), (1, 1.0));
    expect(timelapseAt(ms(800), 3, slot, true), (2, 0.0));
    expect(timelapseAt(ms(1200), 3, slot, true).$1, 0);
  });

  test('a hard cut shows each photo whole from the start of its slot', () {
    const slot = Duration(milliseconds: 400);
    Duration ms(int n) => Duration(milliseconds: n);
    expect(timelapseAt(Duration.zero, 3, slot, false), (0, 1.0));
    expect(timelapseAt(ms(400), 3, slot, false), (1, 1.0));
    expect(timelapseAt(ms(500), 3, slot, false), (1, 1.0));
    expect(timelapseAt(ms(800), 3, slot, false), (2, 1.0));
    expect(timelapseAt(ms(1200), 3, slot, false).$1, 0);
  });

  test('Slow, Normal and Fast play the whole loop in 10, 5 and 2.5 s, each '
      'photo held from 0.15 s to 1.6 s', () {
    expect(
      [for (final (name, _) in timelapseSpeeds) name],
      ['Slow', 'Normal', 'Fast'],
    );
    expect(
      [
        for (final (_, loop) in timelapseSpeeds)
          [
            for (final n in [2, 10, 60, 200]) timelapseSlot(loop, n),
          ],
      ],
      [
        [1600, 1000, 170, 150],
        [1600, 500, 150, 150],
        [1250, 250, 150, 150],
      ].map((row) => row.map((ms) => Duration(milliseconds: ms))),
    );
  });

  testWidgets('Play shows the photos oldest first, Normal at 1.6 s each, '
      'with the date of each, once, and stops on the latest', (tester) async {
    final shelf = Shelf().seeded();
    await _open(tester, shelf, []);
    await _play(tester);
    expect(_showing(tester), _jan);
    expect(find.text('Jan\u00a013'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1590));
    expect(_showing(tester), _jan);
    await tester.pump(const Duration(milliseconds: 410));
    expect(_showing(tester), _feb);
    expect(_topOpacity(tester), closeTo(0.5, 0.05));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Feb\u00a012'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(_showing(tester), _mar);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(_showing(tester), _mar);
    expect(find.text('Play'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);
  });

  testWidgets('a crossfade keeps the outgoing date until halfway through '
      'the fade, then shows the incoming one', (tester) async {
    final shelf = Shelf().seeded();
    await _open(tester, shelf, []);
    await _play(tester);
    await tester.pump(const Duration(milliseconds: 1920));
    expect(_topOpacity(tester), closeTo(0.4, 0.01));
    expect(find.text('Jan\u00a013'), findsOneWidget);
    expect(find.text('Feb\u00a012'), findsNothing);
    await tester.pump(const Duration(milliseconds: 160));
    expect(_topOpacity(tester), closeTo(0.6, 0.01));
    expect(find.text('Feb\u00a012'), findsOneWidget);
    expect(find.text('Jan\u00a013'), findsNothing);
  });

  testWidgets('the speed is Slow, Normal or Fast while it plays, from '
      'Normal, and sets how long each photo holds from where it is', (
    tester,
  ) async {
    final shelf = Shelf().seeded();
    await _open(tester, shelf, []);
    expect(find.byType(Dropdown<int>), findsNothing);
    await _play(tester);
    final speed = tester.widget<Dropdown<int>>(find.byType(Dropdown<int>));
    expect([for (final (_, n) in speed.options) n], ['Slow', 'Normal', 'Fast']);
    expect(speed.selected, 1);
    speed.onPick(2);
    await tester.pump();
    expect(_showing(tester), _jan);
    await tester.pump(const Duration(milliseconds: 820));
    expect(_showing(tester), _jan);
    await tester.pump(const Duration(milliseconds: 20));
    expect(_showing(tester), _feb);
    tester.widget<Dropdown<int>>(find.byType(Dropdown<int>)).onPick(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1590));
    expect(_showing(tester), _feb);
    await tester.pump(const Duration(milliseconds: 20));
    expect(_showing(tester), _mar);
  });

  testWidgets('Hard cut, beside Crossfade, shows each photo whole at once', (
    tester,
  ) async {
    final shelf = Shelf().seeded();
    await _open(tester, shelf, []);
    await tester.tap(find.bySemanticsLabel('Share'));
    await tester.pumpAndSettle();
    final cut = tester.widget<Segmented>(
      find.byWidgetPredicate(
        (w) => w is Segmented && w.options.contains('Crossfade'),
      ),
    );
    expect(cut.options, ['Crossfade', 'Hard cut']);
    expect(cut.selected, 0);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await _onSheet(tester, 'Hard cut');
    await _play(tester);
    await tester.pump(const Duration(milliseconds: 1610));
    expect(_showing(tester), _feb);
    expect(_topOpacity(tester), 1.0);
    expect(_photos, findsOneWidget);
  });

  for (final (mode, fade) in [('Crossfade', true), ('Hard cut', false)]) {
    testWidgets('Save video hands over the photos oldest first with their '
        'dates, the speed and $mode, and says when it is in the gallery', (
      tester,
    ) async {
      final shelf = Shelf().seeded();
      final saved = <TimelapseVideo>[];
      await _open(tester, shelf, saved);
      await tester.tap(find.bySemanticsLabel('Share'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(mode).first, warnIfMissed: false);
      await tester.tap(find.text('Fast').first);
      await tester.tap(find.widgetWithText(PillButton, 'Save video'));
      // Save reads each photo's size from disk, in real time.
      for (var i = 0; i < 200 && saved.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      final v = saved.single;
      expect(
        [for (final f in v.photos) f.uri.pathSegments.last],
        [_jan, _feb, _mar],
      );
      expect(v.dates, ['Jan\u00a013', 'Feb\u00a012', 'Mar\u00a014']);
      expect(v.slot, const Duration(milliseconds: 830));
      expect(v.fade, fade);
      expect(find.text('Saved to the gallery.'), findsOneWidget);
      expect(find.widgetWithText(PillButton, 'Save video'), findsNothing);
    });
  }

  testWidgets('every photo fills a 3 by 4 frame as the camera guide framed '
      'it, whatever its own shape', (tester) async {
    final shelf = Shelf().seeded();
    File('${shelf.folder.path}/${FoodLog.name(day(today.minusDays(90)))}')
        .writeAsBytesSync(
          silhouette(0x2f3b4c, 0xc8b8a6, 60, width: 160, height: 90),
        );
    await _open(tester, shelf, []);
    await _play(tester);
    expect(find.text('Dec\u00a014,\u00a02029'), findsOneWidget);
    final frame = tester.getSize(_photos.last);
    expect(frame.width / frame.height, closeTo(3 / 4, 0.01));
    final images = tester.widgetList<Image>(
      find.descendant(of: _photos, matching: find.byType(Image)),
    );
    expect(images, isNotEmpty);
    expect(images.map((i) => i.fit).toSet(), {BoxFit.cover});
  });

  testWidgets('one photo is no timelapse', (tester) async {
    final shelf = Shelf()..shot(today, 60);
    await _open(tester, shelf, []);
    expect(find.text('Play'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Share'));
    await tester.pumpAndSettle();
    expect(find.text('Send'), findsOneWidget);
    expect(find.text('Timelapse'), findsNothing);
    expect(find.text('Save video'), findsNothing);
  });
}
