import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/account/timelapse.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/ui/components.dart';

import 'keep_fixtures.dart';

Widget _page(Shelf shelf, List<TimelapseVideo> saved) => host(
  ProgressScreen(
    photos: shelf.photos,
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

void main() {
  test('each photo holds its slot and fades in through the first half, '
      'looping', () {
    const slot = Duration(milliseconds: 400);
    expect(timelapseAt(Duration.zero, 3, slot), (0, 1.0));
    expect(timelapseAt(const Duration(milliseconds: 399), 3, slot), (0, 1.0));
    expect(timelapseAt(const Duration(milliseconds: 400), 3, slot), (1, 0.0));
    expect(timelapseAt(const Duration(milliseconds: 500), 3, slot), (1, 0.5));
    expect(timelapseAt(const Duration(milliseconds: 600), 3, slot), (1, 1.0));
    expect(timelapseAt(const Duration(milliseconds: 800), 3, slot), (2, 0.0));
    expect(timelapseAt(const Duration(milliseconds: 1200), 3, slot).$1, 0);
  });

  testWidgets('Play timelapse shows the photos oldest first, 0.4 s each, '
      'with the date under each, round and round', (tester) async {
    final shelf = Shelf().seeded();
    await _play(tester, shelf, []);
    expect(find.text('Timelapse'), findsOneWidget);
    expect(_showing(tester), 'Progress photo, Jan 13');
    expect(_inView(find.text('Jan 13')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 390));
    expect(_showing(tester), 'Progress photo, Jan 13');
    await tester.pump(const Duration(milliseconds: 20));
    expect(_showing(tester), 'Progress photo, Feb 12');
    expect(_inView(find.text('Feb 12')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    final fading = tester.widget<Opacity>(
      find
          .ancestor(
            of: _inView(find.byType(Image)).last,
            matching: find.byType(Opacity),
          )
          .first,
    );
    expect(fading.opacity, closeTo(0.55, 0.05));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_showing(tester), 'Progress photo, Mar 14');
    await tester.pump(const Duration(milliseconds: 400));
    expect(_showing(tester), 'Progress photo, Jan 13');
  });

  Future<void> nudge(WidgetTester tester, SemanticsAction a, int times) async {
    for (var i = 0; i < times; i++) {
      final node = tester.semantics.find(
        find.bySemanticsLabel('Timelapse speed'),
      );
      node.owner!.performAction(node.id, a);
      await tester.pump();
    }
  }

  testWidgets('the speed is a slider under the timelapse that starts in the '
      'middle, at 0.4 s each', (tester) async {
    final shelf = Shelf().seeded();
    await _play(tester, shelf, []);
    final slider = tester.widget<StepSlider>(find.byType(StepSlider));
    expect(slider.stop, timelapseStops ~/ 2);
    expect(slider.from, timelapseStops ~/ 2);
    final track = tester.getRect(find.byType(StepSlider));
    final thumb = tester.getRect(find.byType(SliderThumb));
    expect(thumb.center.dx, closeTo(track.center.dx, 0.5));
    expect(track.center.dx, closeTo(180, 0.5));
    expect(
      track.top,
      greaterThan(tester.getRect(_inView(find.byType(AspectRatio))).bottom),
    );
    expect(find.text('0.4 s each'), findsOneWidget);
    expect(
      [for (var s = 0; s <= timelapseStops; s++) timelapseSlot(s)],
      [
        1600,
        1131,
        800,
        566,
        400,
        283,
        200,
        141,
        100,
      ].map((ms) => Duration(milliseconds: ms)),
    );
  });

  testWidgets('the slider sets how long each photo holds, from where it is', (
    tester,
  ) async {
    final shelf = Shelf().seeded();
    await _play(tester, shelf, []);
    await nudge(tester, SemanticsAction.increase, 2);
    expect(find.text('0.2 s each'), findsOneWidget);
    expect(_showing(tester), 'Progress photo, Jan 13');
    await tester.pump(const Duration(milliseconds: 210));
    expect(_showing(tester), 'Progress photo, Feb 12');
    await nudge(tester, SemanticsAction.decrease, 4);
    expect(find.text('0.8 s each'), findsOneWidget);
    expect(_showing(tester), 'Progress photo, Feb 12');
    await tester.pump(const Duration(milliseconds: 700));
    expect(_showing(tester), 'Progress photo, Feb 12');
    await tester.pump(const Duration(milliseconds: 110));
    expect(_showing(tester), 'Progress photo, Mar 14');
  });

  testWidgets('Save video hands over the photos oldest first with their '
      'dates and the speed, and says when it is in the gallery', (
    tester,
  ) async {
    final shelf = Shelf().seeded();
    final saved = <TimelapseVideo>[];
    await _play(tester, shelf, saved);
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
    expect(v.slot, const Duration(milliseconds: 400));
    expect(find.text('Saved to the gallery.'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back').last);
    await tester.pump();
    expect(find.text('Timelapse'), findsNothing);
  });

  testWidgets('every photo fills a 3 by 4 frame as the camera guide framed '
      'it, whatever its own shape', (tester) async {
    final shelf = Shelf().seeded();
    File('${shelf.photos.dir.path}/${FoodLog.name(day(today.minusDays(90)))}')
        .writeAsBytesSync(
          silhouette(0x2f3b4c, 0xc8b8a6, 60, width: 160, height: 90),
        );
    await _play(tester, shelf, []);
    expect(_showing(tester), 'Progress photo, Dec 14, 2029');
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
