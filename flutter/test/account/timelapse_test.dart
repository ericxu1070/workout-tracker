import 'dart:io';

import 'package:flutter/widgets.dart';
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
    onBack: () {},
  ),
);

String _showing(WidgetTester tester) => [
  for (final s in tester.widgetList<Semantics>(find.byType(Semantics)))
    if (s.properties.label case final l? when l.startsWith('Progress photo, '))
      l,
].last;

Future<void> _play(
  WidgetTester tester,
  Shelf shelf,
  List<TimelapseVideo> saved,
) async {
  await screen(tester);
  await tester.pumpWidget(_page(shelf, saved));
  await settle(tester);
  await tester.tap(find.text('Play timelapse'));
  await tester.pump();
}

Finder _inView(Finder f) =>
    find.descendant(of: find.byType(TimelapseView), matching: f);

double _topOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find
          .ancestor(
            of: _inView(find.byType(Image)).last,
            matching: find.byType(Opacity),
          )
          .first,
    )
    .opacity;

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

  testWidgets('Play timelapse shows the photos oldest first, Normal at '
      '1.6 s each, with the date under each, round and round', (tester) async {
    final shelf = Shelf().seeded();
    await _play(tester, shelf, []);
    expect(find.text('Timelapse'), findsOneWidget);
    expect(_showing(tester), 'Progress photo, Jan 13');
    expect(_inView(find.text('Jan 13')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1590));
    expect(_showing(tester), 'Progress photo, Jan 13');
    await tester.pump(const Duration(milliseconds: 410));
    expect(_topOpacity(tester), closeTo(0.5, 0.05));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_showing(tester), 'Progress photo, Feb 12');
    expect(_inView(find.text('Feb 12')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(_showing(tester), 'Progress photo, Mar 14');
    await tester.pump(const Duration(milliseconds: 1600));
    expect(_showing(tester), 'Progress photo, Jan 13');
  });

  testWidgets('a crossfade keeps the outgoing date until halfway through '
      'the fade, then shows the incoming one', (tester) async {
    final shelf = Shelf().seeded();
    await _play(tester, shelf, []);
    await tester.pump(const Duration(milliseconds: 1920));
    expect(_topOpacity(tester), closeTo(0.4, 0.01));
    expect(_showing(tester), 'Progress photo, Jan 13');
    expect(_inView(find.text('Jan 13')), findsOneWidget);
    expect(_inView(find.text('Feb 12')), findsNothing);
    await tester.pump(const Duration(milliseconds: 160));
    expect(_topOpacity(tester), closeTo(0.6, 0.01));
    expect(_showing(tester), 'Progress photo, Feb 12');
    expect(_inView(find.text('Feb 12')), findsOneWidget);
    expect(_inView(find.text('Jan 13')), findsNothing);
  });

  testWidgets('the speed is Slow, Normal or Fast under the timelapse, from '
      'Normal, and sets how long each photo holds from where it is', (
    tester,
  ) async {
    final shelf = Shelf().seeded();
    await _play(tester, shelf, []);
    final speed = tester.widget<Segmented>(
      find.widgetWithText(Segmented, 'Normal').first,
    );
    expect(speed.options, ['Slow', 'Normal', 'Fast']);
    expect(speed.selected, 1);
    expect(
      tester.getRect(find.byWidget(speed)).top,
      greaterThan(tester.getRect(_inView(find.byType(AspectRatio))).bottom),
    );
    expect(find.text('1.6 s each'), findsOneWidget);
    await tester.tap(find.text('Fast').last, warnIfMissed: false);
    await tester.pump();
    expect(find.text('0.83 s each'), findsOneWidget);
    expect(_showing(tester), 'Progress photo, Jan 13');
    await tester.pump(const Duration(milliseconds: 1100));
    expect(_showing(tester), 'Progress photo, Feb 12');
    await tester.tap(find.text('Slow').last, warnIfMissed: false);
    await tester.pump();
    expect(find.text('1.6 s each'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1590));
    expect(_showing(tester), 'Progress photo, Feb 12');
    await tester.pump(const Duration(milliseconds: 500));
    expect(_showing(tester), 'Progress photo, Mar 14');
  });

  testWidgets('Hard cut, beside Crossfade, shows each photo whole at once', (
    tester,
  ) async {
    final shelf = Shelf().seeded();
    await _play(tester, shelf, []);
    final cut = tester.widget<Segmented>(
      find.widgetWithText(Segmented, 'Crossfade').first,
    );
    expect(cut.options, ['Crossfade', 'Hard cut']);
    expect(cut.selected, 0);
    await tester.tap(find.text('Hard cut').last, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 1610));
    expect(_showing(tester), 'Progress photo, Feb 12');
    expect(_topOpacity(tester), 1.0);
    expect(_inView(find.byType(Image)), findsOneWidget);
  });

  for (final (mode, fade) in [('Crossfade', true), ('Hard cut', false)]) {
    testWidgets('Save video hands over the photos oldest first with their '
        'dates, the speed and $mode, and says when it is in the gallery', (
      tester,
    ) async {
      final shelf = Shelf().seeded();
      final saved = <TimelapseVideo>[];
      await _play(tester, shelf, saved);
      await tester.tap(find.text(mode).last, warnIfMissed: false);
      await tester.tap(find.text('Fast').last, warnIfMissed: false);
      await tester.tap(find.text('Save video'));
      await tester.pump();
      await tester.pump();
      final v = saved.single;
      expect(
        [for (final f in v.photos) f.uri.pathSegments.last],
        [
          '20300113T080000-0700.jpg',
          '20300212T080000-0700.jpg',
          '20300314T080000-0700.jpg',
        ],
      );
      expect(v.dates, ['Jan 13', 'Feb 12', 'Mar 14']);
      expect(v.slot, const Duration(milliseconds: 830));
      expect(v.fade, fade);
      expect(find.text('Saved to the gallery.'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Back').last);
      await tester.pump();
      expect(find.text('Timelapse'), findsNothing);
    });
  }

  testWidgets('every photo fills a 3 by 4 frame as the camera guide framed '
      'it, whatever its own shape', (tester) async {
    final shelf = Shelf().seeded();
    File('${shelf.folder.path}/${FoodLog.name(day(today.minusDays(90)))}')
        .writeAsBytesSync(
          silhouette(0x2f3b4c, 0xc8b8a6, 60, width: 160, height: 90),
        );
    await _play(tester, shelf, []);
    expect(_showing(tester), 'Progress photo, Dec 14, 2029');
    final frame = tester.getSize(_inView(find.byType(AspectRatio)));
    expect(frame.width / frame.height, closeTo(3 / 4, 0.01));
    final images = tester.widgetList<Image>(_inView(find.byType(Image)));
    expect(images, isNotEmpty);
    expect(images.map((i) => i.fit).toSet(), {BoxFit.cover});
  });

  testWidgets('one photo is no timelapse', (tester) async {
    await screen(tester);
    final shelf = Shelf()..shot(today, 60);
    await tester.pumpWidget(_page(shelf, []));
    await settle(tester);
    expect(find.text('Play timelapse'), findsNothing);
  });
}
