import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/desktop/charts.dart';
import 'package:repsilon/desktop/dashboard.dart';
import 'package:repsilon/desktop/log.dart';
import 'package:repsilon/desktop/metrics.dart';
import 'package:repsilon/desktop/palette.dart';
import 'package:repsilon/desktop/watch.dart';
import 'package:repsilon/settings/store.dart';

final _fixture = dashboard(
  parseLog(File('test/desktop/fixtures/fixture.jsonl').readAsStringSync()),
);

DeskTheme _theme(String name) => DeskTheme.of(
  readColors(
    File('test/desktop/fixtures/themes/$name.toml').readAsStringSync(),
  ),
);

final _synced = DateTime(2026, 11, 21, 18, 30);

Future<MemoryStore> _show(
  WidgetTester tester, {
  String theme = 'tokyo-night',
  bool glass = true,
  DeskTab tab = DeskTab.lifting,
  Size size = const Size(1280, 800),
  LogState? log,
  VoidCallback? onQuit,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final prefs = MemoryStore();
  await prefs.put('glass', glass);
  await prefs.put('tab', tab.name);
  await tester.pumpWidget(
    DeskApp(
      log: ValueNotifier(
        log ?? (status: LogStatus.ready, data: _fixture, syncedAt: _synced),
      ),
      theme: ValueNotifier(_theme(theme)),
      prefs: prefs,
      path: '~/GZCLP/gzclp-log.jsonl',
      now: () => DateTime(2026, 11, 21, 20),
      onQuit: onQuit,
    ),
  );
  await tester.pumpAndSettle();
  return prefs;
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  for (final theme in ['tokyo-night', 'catppuccin-latte']) {
    for (final glass in [true, false]) {
      for (final size in const [Size(1280, 800), Size(900, 600)]) {
        for (final tab in DeskTab.values) {
          final name =
              '${tab.name}-$theme-${glass ? 'glass' : 'flat'}'
              '-${size.width.round()}x${size.height.round()}';
          testWidgets('golden $name', (tester) async {
            await _show(
              tester,
              theme: theme,
              glass: glass,
              tab: tab,
              size: size,
            );
            await expectLater(
              find.byType(DeskApp),
              matchesGoldenFile('goldens/$name.png'),
            );
          });
        }
      }
    }
  }

  testWidgets('G switches the look and 1 to 4 the tab, and both are '
      'remembered', (tester) async {
    final prefs = await _show(tester);
    await _key(tester, LogicalKeyboardKey.keyG);
    expect(prefs['glass'], isFalse);
    await _key(tester, LogicalKeyboardKey.digit3);
    expect(prefs['tab'], 'stretching');
    expect(find.text('Sessions per week'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.digit4);
    expect(find.text('Body weight'), findsOneWidget);
    expect(prefs['tab'], 'body');
  });

  testWidgets('with Remove animations the tab thumb jumps to its tab', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _show(tester);
    await tester.tap(find.text('Cardio'));
    await tester.pump();
    final tweens = tester.widgetList<TweenAnimationBuilder<double>>(
      find.byType(TweenAnimationBuilder<double>),
    );
    expect(tweens, isNotEmpty);
    expect({for (final t in tweens) t.duration}, {Duration.zero});
  });

  testWidgets('clicking a tab picks it', (tester) async {
    final prefs = await _show(tester);
    await tester.tap(find.text('Cardio'));
    await tester.pumpAndSettle();
    expect(prefs['tab'], 'cardio');
    expect(find.text('Minutes per week'), findsOneWidget);
  });

  testWidgets('? shows the shortcuts and Escape hides them; Q quits', (
    tester,
  ) async {
    var quit = false;
    await _show(tester, onQuit: () => quit = true);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.text('Liquid Glass'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.escape);
    expect(find.text('Liquid Glass'), findsNothing);
    await _key(tester, LogicalKeyboardKey.keyQ);
    expect(quit, isTrue);
  });

  testWidgets('hovering a bar reads its week; a click pins it until the '
      'next click', (tester) async {
    await _show(tester, tab: DeskTab.cardio);
    final chart = tester.getRect(find.byType(BarChart));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    final bar = Offset(chart.right - 40, chart.bottom - 60);
    await mouse.addPointer(location: chart.bottomRight + const Offset(10, 10));
    await mouse.moveTo(bar);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(DeskApp),
      matchesGoldenFile('goldens/cardio-hover.png'),
    );
    await mouse.down(bar);
    await mouse.up();
    await mouse.moveTo(chart.bottomRight + const Offset(10, 10));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(DeskApp),
      matchesGoldenFile('goldens/cardio-hover.png'),
    );
    await mouse.down(bar);
    await mouse.up();
    await mouse.moveTo(chart.bottomRight + const Offset(10, 10));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(DeskApp),
      matchesGoldenFile('goldens/cardio-tokyo-night-glass-1280x800.png'),
    );
  });

  testWidgets('a missing log and an empty one say so', (tester) async {
    await _show(tester, log: noLog);
    expect(find.text('No log yet'), findsOneWidget);
    expect(find.text('~/GZCLP/gzclp-log.jsonl'), findsOneWidget);
    await _show(
      tester,
      log: (status: LogStatus.empty, data: null, syncedAt: _synced),
    );
    expect(find.text('The log is empty'), findsOneWidget);
  });

  testWidgets('the arrow keys and J, K scroll the page; Home and End go '
      'to its ends', (tester) async {
    await _show(tester, size: const Size(900, 600));
    final scroll = tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView).first)
        .controller!;
    await _key(tester, LogicalKeyboardKey.keyJ);
    expect(scroll.offset, 64);
    await _key(tester, LogicalKeyboardKey.arrowUp);
    expect(scroll.offset, 0);
    await _key(tester, LogicalKeyboardKey.end);
    expect(scroll.offset, scroll.position.maxScrollExtent);
    await _key(tester, LogicalKeyboardKey.home);
    expect(scroll.offset, 0);
  });
}
