import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/lifting.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show back, scrollOf, weighed;

const statusBar = 24.0;

/// The app's color at [at], in dp.
Future<Color> pixel(WidgetTester tester, Offset at) async {
  final image = await captureImage(find.byType(Repsilon).evaluate().single);
  final dpr = tester.view.devicePixelRatio;
  final bytes = (await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  final i = ((at.dy * dpr).round() * image.width + (at.dx * dpr).round()) * 4;
  image.dispose();
  return Color.fromARGB(
    bytes.getUint8(i + 3),
    bytes.getUint8(i),
    bytes.getUint8(i + 1),
    bytes.getUint8(i + 2),
  );
}

/// The app as drawn: its RGBA bytes and its width in pixels.
Future<(ByteData, int)> shot(WidgetTester tester) async {
  final image = await captureImage(find.byType(Repsilon).evaluate().single);
  final bytes = (await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  final width = image.width;
  image.dispose();
  return (bytes, width);
}

/// The pixels of [rect], in dp, as drawn in [s].
List<int> pixelsIn(WidgetTester tester, (ByteData, int) s, Rect rect) {
  final (bytes, width) = s;
  final dpr = tester.view.devicePixelRatio;
  return [
    for (var y = (rect.top * dpr).ceil(); y < (rect.bottom * dpr).floor(); y++)
      for (
        var x = (rect.left * dpr).ceil();
        x < (rect.right * dpr).floor();
        x++
      )
        bytes.getUint32((y * width + x) * 4),
  ];
}

/// Scrolls [screen]'s first card 50 dp past the top of the screen, so it
/// lies under the status bar, and checks the status bar shows the page
/// color over it.
Future<void> cardUnderClock(WidgetTester tester, Type screen) async {
  final card = find.descendant(
    of: find.byType(screen),
    matching: find.byType(Group),
  );
  final scroll = tester.state<ScrollableState>(scrollOf(screen));
  final top = tester.getRect(card.first).top;
  scroll.position.jumpTo(scroll.position.pixels + top + 50);
  await tester.pump();
  expect(tester.getRect(card.first).top, -50);
  final p = RepsilonTheme.of(tester.element(card.first));
  final x = tester.getRect(card.first).center.dx;
  expect(await pixel(tester, Offset(x, statusBar / 2)), p.bg);
  expect(await pixel(tester, Offset(x, statusBar + Space.lg + 4)), isNot(p.bg));
}

void main() {
  testWidgets('the status bar icons follow the theme on a tab, a pushed page '
      'and the track menu', (tester) async {
    final rig = weighed();
    await launch(tester, rig);
    Brightness? icons() {
      expect(SystemChrome.latestStyle?.systemNavigationBarColor, isNull);
      return SystemChrome.latestStyle?.statusBarIconBrightness;
    }

    Future<void> theme(prefs.Mode mode) async {
      rig.model.changeSettings(
        (p) => p.theme = (mode: mode, tint: prefs.Tint.blue),
      );
      await settle(tester);
    }

    Future<void> each() async {
      await theme(prefs.Mode.dark);
      expect(icons(), Brightness.light);
      await theme(prefs.Mode.light);
      expect(icons(), Brightness.dark);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await theme(prefs.Mode.system);
      expect(icons(), Brightness.light);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pump();
      await settle(tester);
      expect(icons(), Brightness.dark);
    }

    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await each();
    await tapText(tester, 'Weigh-in');
    expect(find.byType(HomeScreen).hitTestable(), findsNothing);
    await each();
    await back(tester);
    await tester.tap(find.bySemanticsLabel('Track').last);
    await settle(tester);
    await each();
  });

  testWidgets('every tab keeps the clock on the page color at every scroll, '
      'and nothing shows through Progress\'s pinned switch', (tester) async {
    tester.view.padding = const FakeViewPadding(top: statusBar * 2);
    addTearDown(tester.view.resetPadding);
    await launch(tester, weighed());
    tester.view.physicalSize = const Size(720, 480);
    await settle(tester);
    for (final (tab, screen) in [
      ('Home', HomeScreen),
      ('Progress', HistoryScreen),
      ('Exercises', ExercisesScreen),
      ('Account', AccountTab),
    ]) {
      await tester.tap(find.text(tab).last, warnIfMissed: false);
      await settle(tester);
      final p = RepsilonTheme.of(tester.element(find.byType(screen)));
      final bg = pixelsIn(tester, (
        ByteData(4)..setUint32(0, _rgba(p.bg)),
        1,
      ), const Rect.fromLTWH(0, 0, 0.5, 0.5)).single;
      final scroll = tester.state<ScrollableState>(scrollOf(screen));
      final max = scroll.position.maxScrollExtent;
      expect(max, greaterThan(100), reason: tab);
      for (var at = 0.0; at <= max; at += 29) {
        scroll.position.jumpTo(at);
        await tester.pump();
        final strip = pixelsIn(
          tester,
          await shot(tester),
          const Rect.fromLTWH(0, 0, 360, statusBar),
        );
        expect(
          strip.where((c) => c != bg),
          isEmpty,
          reason: '$tab scrolled $at',
        );
      }
    }
    await tester.tap(find.text('Progress').last, warnIfMissed: false);
    tester.view.physicalSize = const Size(720, 360);
    await settle(tester);
    final scroll = tester.state<ScrollableState>(scrollOf(HistoryScreen));
    final switcher = find.byType(Segmented);
    final drawn = <List<int>>[];
    final tops = <double>{};
    final max = scroll.position.maxScrollExtent;
    for (final at in [max - 50, max - 25, max]) {
      scroll.position.jumpTo(at);
      await tester.pump();
      tops.add(tester.getRect(switcher).top);
      drawn.add(
        pixelsIn(
          tester,
          await shot(tester),
          switchAndAbove(tester.getRect(switcher)),
        ),
      );
    }
    expect(tops, hasLength(1));
    expect(drawn[1], drawn[0]);
    expect(drawn[2], drawn[0]);
  });

  testWidgets('R2: rows scroll under the clock on Home and the workout page '
      'into the page color, fading out below it', (tester) async {
    tester.view.padding = const FakeViewPadding(top: statusBar * 2);
    addTearDown(tester.view.resetPadding);
    await launch(tester, weighed(today: true));
    await cardUnderClock(tester, HomeScreen);
    await tapText(tester, 'Train again');
    expect(find.byType(LiftingScreen), findsOneWidget);
    await cardUnderClock(tester, LiftingScreen);
  });
}

Rect switchAndAbove(Rect r) => Rect.fromLTRB(
  r.left - Space.sm,
  r.top - Space.sm,
  r.right + Space.sm,
  r.bottom,
);

int _rgba(Color c) =>
    ((c.r * 255).round() << 24) |
    ((c.g * 255).round() << 16) |
    ((c.b * 255).round() << 8) |
    (c.a * 255).round();
