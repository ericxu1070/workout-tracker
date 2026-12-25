import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/history/history_screen.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart' show Space;
import 'package:repsilon/ui/thumb.dart';

import '../looks.dart';
import '../onboarding/harness.dart';

Rig demoRig(Theme theme) =>
    Rig(log: utf8.encode('${demoLog(now).join('\n')}\n'))..prefs.theme = theme;

Future<void> open(WidgetTester tester, String page) async {
  if (page == 'Body weight') {
    await tester.tap(find.text('Exercises').last, warnIfMissed: false);
    await settle(tester);
    await tapText(tester, 'Body weight');
    return;
  }
  await tester.tap(find.text(page).last, warnIfMissed: false);
  await settle(tester);
  if (page == 'Progress') {
    await tester.tap(find.text('All').last, warnIfMissed: false);
    await settle(tester);
  }
}

/// The list the page shows under the middle of the screen.
ScrollableState shownList(WidgetTester tester) {
  final middle = tester.view.physicalSize / tester.view.devicePixelRatio;
  return tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .where((s) => s.widget.axisDirection == AxisDirection.down)
      .firstWhere((s) {
        final box = s.context.findRenderObject()! as RenderBox;
        return (box.localToGlobal(Offset.zero) & box.size).contains(
          Offset(middle.width / 2, middle.height / 2),
        );
      });
}

double thumbAt(WidgetTester tester) =>
    ((tester.state(find.byType(ThumbRow).first) as dynamic).motion
            as ThumbMotion)
        .x;

void main() {
  testWidgets('edge.pinned: the title scrolls away and the switch stays at '
      'the top, over the rows', (tester) async {
    await launch(tester, demoRig(darkTheme));
    await open(tester, 'Progress');
    final rest = tester.getRect(find.byType(Segmented));
    for (final by in [600.0, 1200.0]) {
      shownList(tester).position.jumpTo(by);
      await settle(tester);
      final pinned = tester.getRect(find.byType(Segmented));
      expect(pinned.top, Space.lg);
      expect(pinned.size, rest.size);
      expect(
        tester
            .getRect(
              find.descendant(
                of: find.byType(HistoryScreen),
                matching: find.text('Progress'),
              ),
            )
            .bottom,
        lessThanOrEqualTo(0),
      );
    }
    await tester.tapAt(tester.getCenter(find.text('Week').first));
    await settle(tester);
    expect(tester.getRect(find.byType(Segmented)).top, rest.top);
  });

  for (final reduced in [false, true]) {
    testWidgets('segmented.follows-swipe: 40% of the way to Month, the pill '
        'is 40% of the way${reduced ? ', with Remove animations' : ''}', (
      tester,
    ) async {
      if (reduced) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      await launch(tester, demoRig(darkTheme));
      await tester.tap(find.text('Progress').last, warnIfMissed: false);
      await settle(tester);
      final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
      final g = await tester.startGesture(const Offset(300, 500));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(-360 * 0.4 / 12, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(pages.page, closeTo(0.4, 0.01));
      expect(thumbAt(tester), closeTo(pages.page!, 0.01));
      final thumb = tester.state(find.byType(ThumbRow).first) as dynamic;
      expect((thumb.motion as ThumbMotion).stretch, closeTo(0, 0.01));
      await g.up();
      await tester.pumpAndSettle();
      expect(pages.page, 0);
      expect(thumbAt(tester), 0);
    });

    testWidgets(
      'segmented.spring: let go past halfway, the pill snaps to '
      'Month ${reduced ? 'with no overshoot, with Remove animations' : 'with a small overshoot'}',
      (tester) async {
        if (reduced) {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
        }
        await launch(tester, demoRig(darkTheme));
        await tester.tap(find.text('Progress').last, warnIfMissed: false);
        await settle(tester);
        final g = await tester.startGesture(const Offset(300, 500));
        for (var i = 0; i < 12; i++) {
          await g.moveBy(const Offset(-360 * 0.7 / 12, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await g.up();
        var peak = 0.0;
        for (var i = 0; i < 120; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          if (thumbAt(tester) > peak) peak = thumbAt(tester);
        }
        expect(thumbAt(tester), 1);
        if (reduced) {
          expect(peak, closeTo(1, 0.001));
        } else {
          expect(peak, inExclusiveRange(1, 1.1));
        }
      },
    );
  }
}
