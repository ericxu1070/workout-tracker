import 'dart:ui' show Tristate;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/gallery.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/step_pill.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/ui/thumb.dart';

import '../looks.dart';

Widget host(Widget child, {bool still = false, double scale = 1}) => WidgetsApp(
  color: const Color(0xFF000000),
  builder: (context, _) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(disableAnimations: still, textScaler: TextScaler.linear(scale)),
    child: RepsilonTheme(
      palette: darkLook,
      child: Align(alignment: Alignment.topLeft, child: child),
    ),
  ),
);

Future<void> size(WidgetTester tester, double width, double height) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets(
    'every control takes a 44 dp finger, is named, and fits, at 320 to 440 dp '
    'and 100% to 200% text',
    (tester) async {
      final semantics = tester.ensureSemantics();
      for (final scale in const [1.0, 1.2, 1.4, 1.6, 1.8, 2.0]) {
        for (var width = 320.0; width <= 440; width++) {
          await size(tester, width, 6000);
          await tester.pumpWidget(
            GalleryApp(palette: darkLook, width: width, textScale: scale),
          );
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull, reason: '$width dp, $scale');
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        }
      }
      semantics.dispose();
    },
  );

  testWidgets('icon buttons, steppers, toggles and tabs say what they are', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await size(tester, 360, 6000);
    await tester.pumpWidget(GalleryApp(palette: darkLook));
    await tester.pumpAndSettle();
    for (final label in [
      'Close',
      'Lighter',
      'Heavier',
      'Decrease squat weight',
      'Increase squat weight',
      'Undo',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    expect(
      tester.getSemantics(find.bySemanticsLabel('Rest timer sound').last),
      matchesSemantics(
        label: 'Rest timer sound',
        hasToggledState: true,
        isToggled: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Heavier')),
      matchesSemantics(label: 'Heavier', isButton: true, hasEnabledState: true),
    );
    final month = tester.getSemantics(find.bySemanticsLabel('Month'));
    expect(month.flagsCollection.isSelected, Tristate.isTrue);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Week'))
          .flagsCollection
          .isSelected,
      Tristate.isFalse,
    );
    for (final t in Tab.values) {
      expect(find.bySemanticsLabel(t.label), findsOneWidget, reason: t.label);
    }
    semantics.dispose();
  });

  test('the highlight spring lands in about 210 ms and never overshoots', () {
    final s = SpringSimulation(Motion.highlight, 0, 1, 0);
    var t = 0.0;
    var last = 0.0;
    while (s.x(t) < 0.98) {
      expect(s.x(t), greaterThanOrEqualTo(last));
      last = s.x(t);
      t += 0.001;
    }
    expect(t, inInclusiveRange(0.195, 0.215));
    for (var u = 0.0; u < 2; u += 0.001) {
      expect(s.x(u), lessThanOrEqualTo(1));
    }
  });

  test('a tapped thumb glides there in about 210 ms with no bounce', () {
    final m = ThumbMotion(0);
    var t = 0.0;
    var reached = double.infinity;
    while (!m.step(3, 1 / 60)) {
      t += 1 / 60;
      expect(m.x, lessThanOrEqualTo(3));
      expect(m.stretch, 0);
      if (m.x >= 3 - 0.06 && reached.isInfinite) reached = t;
    }
    expect(reached, inInclusiveRange(0.18, 0.23));
  });

  test('a dragged thumb follows on the stiff, lightly bouncy spring', () {
    final m = ThumbMotion(0)..momentum = true;
    var peak = 0.0;
    for (var i = 0; i < 60; i++) {
      m.step(1, 1 / 60);
      peak = peak < m.x ? m.x : peak;
    }
    expect(peak, greaterThan(1));
    expect(peak, lessThan(1.1));
  });

  testWidgets('the step pill springs to the next set in about 210 ms', (
    tester,
  ) async {
    await size(tester, 360, 6000);
    await tester.pumpWidget(GalleryApp(palette: darkLook));
    await tester.pumpAndSettle();
    final pill = tester.state<StepPillHostState>(find.byType(StepPillHost));
    final from = pill.rect.top;
    await tester.tap(find.text('Set 3'));
    await tester.pump();
    final to = pill.target!.top;
    expect(to, greaterThan(from));
    var ms = 0;
    while ((to - pill.rect.top).abs() > 0.02 * (to - from)) {
      expect(pill.rect.top, lessThanOrEqualTo(to));
      await tester.pump(const Duration(milliseconds: 5));
      ms += 5;
    }
    expect(ms, inInclusiveRange(190, 220));
    await tester.pumpAndSettle();
    expect(pill.rect.top, closeTo(to, 0.01));
  });

  testWidgets('a swap fades the new control in over 120 ms, the old out over '
      '80 ms', (tester) async {
    Widget swap(String s) =>
        host(SwapFade(child: Txt(s, TextStyles.body, key: ValueKey(s))));
    await tester.pumpWidget(swap('End workout'));
    await tester.pumpWidget(swap('Skip rest'));
    double opacity(String s) => tester
        .widget<FadeTransition>(
          find.ancestor(
            of: find.text(s),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;
    await tester.pump(const Duration(milliseconds: 40));
    expect(opacity('Skip rest'), inExclusiveRange(0, 1));
    expect(opacity('End workout'), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 41));
    expect(find.text('End workout'), findsNothing);
    expect(opacity('Skip rest'), lessThan(1));
    await tester.pump(const Duration(milliseconds: 40));
    expect(opacity('Skip rest'), 1);
  });

  testWidgets('with Remove animations on, every control lands at once', (
    tester,
  ) async {
    var mode = 0;
    var on = false;
    var open = false;
    var step = 0;
    String? undo;
    var shown = 'End workout';
    late StateSetter set;
    await size(tester, 360, 2000);
    await tester.pumpWidget(
      host(
        still: true,
        StatefulBuilder(
          builder: (context, s) {
            set = s;
            return SizedBox(
              width: 360,
              height: 2000,
              child: Stack(
                children: [
                  Column(
                    children: [
                      Segmented(const ['A', 'B', 'C'], mode, (i) => mode = i),
                      Toggle(on, 'Sound', (v) => on = v),
                      Disclosed(
                        open: open,
                        child: Txt('Hidden', TextStyles.body),
                      ),
                      StepPillHost(
                        surface: darkLook.bg,
                        child: Column(
                          children: [
                            for (var i = 0; i < 3; i++)
                              StepPill(
                                on: i == step,
                                child: SizedBox(
                                  height: 44,
                                  child: Txt('Row $i', TextStyles.body),
                                ),
                              ),
                          ],
                        ),
                      ),
                      SwapFade(
                        child: Txt(
                          shown,
                          TextStyles.body,
                          key: ValueKey(shown),
                        ),
                      ),
                      SizedBox(
                        height: 100,
                        child: Stack(
                          children: [UndoBar(undo, () {}, onDismiss: () {})],
                        ),
                      ),
                    ],
                  ),
                  Sheet(
                    visible: open,
                    onDismiss: () {},
                    children: [Txt('Sheet', TextStyles.body)],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    set(() {
      mode = 2;
      on = true;
      open = true;
      step = 2;
      undo = 'Saved';
      shown = 'Skip rest';
    });
    await tester.pump();
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.text('End workout'), findsNothing);
    final thumb = tester.state(find.byType(ThumbRow)) as dynamic;
    expect((thumb.motion as ThumbMotion).x, 2);
    final pill = tester.state<StepPillHostState>(find.byType(StepPillHost));
    expect(pill.rect.top, pill.target!.top);
    expect(
      tester.getBottomLeft(find.text('Sheet')).dy,
      lessThan(2000),
      reason: 'the sheet is up',
    );
  });

  testWidgets('a press gives to 0.97 in 80 ms and eases back over 200 ms', (
    tester,
  ) async {
    await tester.pumpWidget(host(PillButton('Start workout', () {})));
    double scale() => tester
        .widget<Transform>(
          find.descendant(
            of: find.byType(Pressable),
            matching: find.byType(Transform),
          ),
        )
        .transform
        .entry(0, 0);
    final g = await tester.startGesture(
      tester.getCenter(find.text('Start workout')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(scale(), inExclusiveRange(0.97, 1));
    await tester.pump(const Duration(milliseconds: 40));
    expect(scale(), closeTo(0.97, 1e-6));
    await g.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(scale(), inExclusiveRange(0.97, 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(scale(), 1);
  });

  testWidgets('a disabled control fades to 40% and takes no tap', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      host(PillButton('Save', () => taps++, primary: true, enabled: false)),
    );
    await tester.tap(find.text('Save'), warnIfMissed: false);
    expect(taps, 0);
    expect(
      tester
          .widget<Opacity>(
            find.descendant(
              of: find.byType(Pressable),
              matching: find.byType(Opacity),
            ),
          )
          .opacity,
      0.4,
    );
  });

  testWidgets('a held repeating stepper fires every 70 ms after 400 ms, and '
      'every 35 ms after 13 repeats', (tester) async {
    var plus = 0;
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 360,
          child: Stepper(
            '30',
            () {},
            () => plus++,
            repeat: true,
            label: 'hold',
          ),
        ),
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.bySemanticsLabel('Increase hold')),
    );
    await tester.pump(const Duration(milliseconds: 399));
    expect(plus, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(plus, 1);
    await tester.pump(const Duration(milliseconds: 70 * 5));
    expect(plus, 6);
    await tester.pump(const Duration(milliseconds: 70 * 8 - 1));
    expect(plus, 13);
    await tester.pump(const Duration(milliseconds: 1));
    expect(plus, 14);
    await tester.pump(const Duration(milliseconds: 35 * 4));
    expect(plus, 18);
    await g.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(plus, 18);
  });

  testWidgets('a control that writes drops a second tap within 400 ms', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      host(PillButton('Log', () => taps++, writes: true)),
    );
    await tester.tap(find.text('Log'));
    await tester.tap(find.text('Log'));
    expect(taps, 1);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 410)),
    );
    await tester.tap(find.text('Log'));
    expect(taps, 2);
  });

  testWidgets('a tab is chosen as the finger lands', (tester) async {
    await size(tester, 360, 800);
    Tab? picked;
    await tester.pumpWidget(
      host(
        SizedBox(width: 360, child: TabBar(Tab.home, (t) => picked = t, () {})),
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('Account').first),
    );
    await tester.pump();
    expect(picked, Tab.account);
    await g.up();
  });

  testWidgets('dragging the segmented thumb chooses the segment it is let go '
      'over', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, set) => SizedBox(
            width: 300,
            child: Segmented(
              const ['Week', 'Month', 'All'],
              selected,
              (i) => set(() => selected = i),
            ),
          ),
        ),
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('Week').first),
    );
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(selected, 2);
  });

  testWidgets('a tap on a segment away from the thumb chooses it', (
    tester,
  ) async {
    var selected = 0;
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 300,
          child: Segmented(
            const ['Week', 'Month', 'All'],
            selected,
            (i) => selected = i,
          ),
        ),
      ),
    );
    await tester.tap(find.text('All').first);
    expect(selected, 2);
  });

  testWidgets('a press on the thumb that never slides keeps its segment', (
    tester,
  ) async {
    final picks = <int>[];
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 300,
          child: Segmented(const ['Week', 'Month', 'All'], 2, picks.add),
        ),
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('All').first),
    );
    await g.moveBy(const Offset(0, 25));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(picks.where((i) => i != 2), isEmpty);
  });

  testWidgets('a scroll that starts on a segment chooses nothing', (
    tester,
  ) async {
    var selected = 0;
    final scroll = ScrollController();
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 300,
          height: 400,
          child: SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: [
                Segmented(
                  const ['Week', 'Month', 'All'],
                  selected,
                  (i) => selected = i,
                ),
                const SizedBox(height: 2000),
              ],
            ),
          ),
        ),
      ),
    );
    final g = await tester.startGesture(
      tester.getCenter(find.text('All').first),
    );
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(selected, 0);
    expect(scroll.offset, greaterThan(50));
  });

  test('a sheet let go closes when its momentum carries it past halfway', () {
    expect(sheetCloses(0.4, 0), isFalse);
    expect(sheetCloses(0.6, 0), isTrue);
    expect(sheetCloses(0.2, 1), isTrue);
    expect(sheetCloses(0.6, -1), isFalse);
    expect(sheetBand(0.3), 0.3);
    expect(sheetBand(-0.3), closeTo(-0.1, 1e-12));
  });

  testWidgets('a sheet follows the finger and closes when flung down', (
    tester,
  ) async {
    await size(tester, 360, 800);
    var dismissed = 0;
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 360,
          height: 800,
          child: Stack(
            children: [
              Sheet(
                visible: true,
                onDismiss: () => dismissed++,
                children: [
                  const SheetTitle('End workout?', body: '3 sets not logged'),
                  PillButton('End workout', () {}, primary: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(find.text('End workout?')).dy;
    await tester.drag(find.text('End workout?'), const Offset(0, 30));
    await tester.pumpAndSettle();
    expect(dismissed, 0);
    expect(tester.getTopLeft(find.text('End workout?')).dy, closeTo(top, 0.5));
    await tester.fling(find.text('End workout?'), const Offset(0, 200), 2000);
    await tester.pump();
    expect(dismissed, 1);
    await tester.tapAt(const Offset(180, 20));
    expect(dismissed, 2);
  });

  testWidgets('two pills sit side by side while both fit, else stack with the '
      'primary on top', (tester) async {
    Future<void> pair(double width) => tester.pumpWidget(
      host(
        SizedBox(
          width: width,
          child: PillPair('Cancel', () {}, 'Delete workout', () {}),
        ),
      ),
    );
    await pair(400);
    expect(
      tester.getTopLeft(find.text('Cancel')).dy,
      closeTo(tester.getTopLeft(find.text('Delete workout')).dy, 0.5),
    );
    await pair(240);
    expect(
      tester.getTopLeft(find.text('Delete workout')).dy,
      lessThan(tester.getTopLeft(find.text('Cancel')).dy),
    );
  });

  testWidgets('a value sits beside its label when the label fits, else under '
      'it at the end', (tester) async {
    Future<void> row(double width) => tester.pumpWidget(
      host(
        SizedBox(
          width: width,
          child: BesideOrUnder(
            lead: Txt('Rest after a heavy set', TextStyles.body),
            trail: Txt('3 min', TextStyles.body),
          ),
        ),
      ),
    );
    await row(400);
    expect(
      tester.getCenter(find.text('3 min')).dy,
      closeTo(tester.getCenter(find.text('Rest after a heavy set')).dy, 0.5),
    );
    await row(200);
    expect(
      tester.getTopLeft(find.text('3 min')).dy,
      greaterThan(tester.getBottomLeft(find.text('Rest after a heavy set')).dy),
    );
    expect(tester.getTopRight(find.text('3 min')).dx, 200);
    final fits =
        tester.getSize(find.text('Rest after a heavy set')).width +
        tester.getSize(find.text('3 min')).width;
    await row(fits + 2);
    expect(
      tester.getTopLeft(find.text('3 min')).dy,
      greaterThan(tester.getBottomLeft(find.text('Rest after a heavy set')).dy),
      reason: 'beside it, the two would touch',
    );
  });

  testWidgets('display digits keep one size at any text scale', (tester) async {
    Future<double> height(double scale) async {
      await tester.pumpWidget(
        host(
          scale: scale,
          SizedBox(width: 360, child: Stepper('135', () {}, () {}, unit: 'lb')),
        ),
      );
      return tester.getSize(find.text('135')).height;
    }

    expect(await height(2), await height(1));
  });
}
