import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:repsilon/stretch_ui/player_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/icons.dart';
import 'package:repsilon/ui/sheets.dart';
import 'package:repsilon/ui/theme.dart';

import 'controls_test.dart' show host, size;
import '../number_input.dart';

void main() {
  testWidgets('shell.number-field: right-aligned digits, a placeholder, an '
      'L mark, Next or Done, a commit on focus loss, wider at large text', (
    tester,
  ) async {
    await size(tester, 400, 400);
    var value = '';
    var commits = 0;
    Widget fields({double scale = 1}) => host(
      StatefulBuilder(
        builder: (context, set) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NumberField(
              value,
              (v) => set(() => value = v),
              label: 'Left reps',
              placeholder: '10',
              mark: 'L',
              wheel: const WheelRange(0, 50),
              onCommit: () => commits++,
            ),
            NumberField(
              '',
              (_) {},
              label: 'Weight',
              placeholder: '135.5',
              wheel: const WheelRange(0, 500),
            ),
          ],
        ),
      ),
      scale: scale,
    );
    await tester.pumpWidget(fields());
    expect(find.byType(EditableText), findsNothing);
    expect(find.text('10'), findsOneWidget);
    expect(find.text('L'), findsOneWidget);
    final narrow = tester.getSize(find.byType(NumberField).last).width;

    await openNumber(tester, 'Left reps');
    final left = tester.widget<EditableText>(numberInput('Left reps'));
    expect(left.textAlign, TextAlign.end);
    expect(left.textInputAction, TextInputAction.done);
    await tester.enterText(numberInput('Left reps'), '8');
    await tester.pump();
    expect(value, '8');
    expect(find.text('10'), findsNothing);
    expect(commits, 0);
    await openNumber(tester, 'Weight');
    await tester.pumpAndSettle();
    expect(commits, 1);
    final right = tester.widget<EditableText>(numberInput('Weight'));
    expect(right.textAlign, TextAlign.end);
    expect(right.textInputAction, TextInputAction.done);

    await tester.pumpWidget(fields(scale: 2));
    expect(
      tester.getSize(find.byType(NumberField).last).width,
      greaterThan(narrow),
    );
  });

  testWidgets('water.step-slider: a press on the track jumps there, a drag '
      'from the thumb keeps its grab, a two-way value marks its origin, and '
      'TalkBack steps it', (tester) async {
    await size(tester, 400, 200);
    final semantics = tester.ensureSemantics();
    var stop = 5;
    Widget slider({int? from}) => host(
      SizedBox(
        width: 300,
        child: StatefulBuilder(
          builder: (context, set) => StepSlider(
            stop,
            10,
            (s) => set(() => stop = s),
            description: 'Cup size',
            say: (s) => '${150 + s * 50} ml',
            from: from,
          ),
        ),
      ),
    );
    await tester.pumpWidget(slider());
    final box = tester.getRect(find.byType(StepSlider));
    const knob = Sizes.sliderKnob;
    double xOf(int s) => box.left + knob / 2 + (box.width - knob) * s / 10;

    await tester.tapAt(Offset(xOf(8), box.center.dy));
    await tester.pump();
    expect(stop, 8);

    final g = await tester.startGesture(Offset(xOf(8) + 8, box.center.dy));
    await g.moveBy(const Offset(1, 0));
    await tester.pump();
    expect(stop, 8);
    await g.moveTo(Offset(xOf(3) + 8, box.center.dy));
    await tester.pump();
    expect(stop, 3);
    await g.up();

    final node = tester.getSemantics(find.byType(StepSlider));
    expect(node.label, 'Cup size');
    expect(node.value, '300 ml');
    expect(node.increasedValue, '350 ml');
    node.owner!.performAction(node.id, SemanticsAction.increase);
    await tester.pump();
    expect(stop, 4);

    await tester.pumpWidget(slider(from: 5));
    final tick = find.descendant(
      of: find.byType(StepSlider),
      matching: find.byWidgetPredicate(
        (w) => w is Positioned && w.height == 12 && w.width == 2,
      ),
    );
    expect(tick, findsOneWidget);
    semantics.dispose();
  });

  testWidgets('shell.swipe-delete: the trash sits in the 76 dp action at the '
      'trailing edge, partly or fully open', (tester) async {
    await size(tester, 400, 200);
    var confirming = false;
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 360,
          child: StatefulBuilder(
            builder: (context, set) => SwipeToDelete(
              label: 'Delete row',
              confirming: confirming,
              onDelete: () => set(() => confirming = true),
              child: const ColoredBox(
                color: Color(0xFF808080),
                child: SizedBox(height: 52, width: 360),
              ),
            ),
          ),
        ),
      ),
    );
    final row = tester.getRect(find.byType(SwipeToDelete));
    Rect trash() => tester.getRect(
      find.byWidgetPredicate((w) => w is GlyphIcon && w.glyph == Glyph.trash),
    );
    await tester.drag(find.byType(SwipeToDelete), const Offset(-100, 0));
    await tester.pumpAndSettle();
    expect(trash().center.dx, closeTo(row.right - SwipeToDelete.action / 2, 1));
    await tester.drag(find.byType(SwipeToDelete), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(confirming, isTrue);
    expect(trash().center.dx, closeTo(row.right - SwipeToDelete.action / 2, 1));
  });

  testWidgets('edit-rows.drag and edit-rows.snug: a grip dragged two rows '
      'down moves its row there; each icon keeps a 44 dp target inside a '
      '52 dp row', (tester) async {
    await size(tester, 400, 600);
    final moves = <(int, int)>[];
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 360,
          child: EditRows(
            names: const ['Squat', 'Bench press', 'Deadlift', 'Row'],
            keys: const ['a', 'b', 'c', 'd'],
            onRemove: (_) {},
            onMove: (f, t) => moves.add((f, t)),
          ),
        ),
      ),
    );
    final grips = find.byWidgetPredicate(
      (w) => w is GlyphIcon && w.glyph == Glyph.grip,
    );
    expect(grips, findsNWidgets(4));
    final row = tester.getSize(find.byKey(const ValueKey('a'))).height;
    final g = await tester.startGesture(tester.getCenter(grips.first));
    await g.moveBy(const Offset(0, 20));
    await g.moveBy(Offset(0, row * 2 - 20));
    await tester.pump();
    expect(
      tester.getTopLeft(find.text('Bench press')).dy,
      lessThan(tester.getTopLeft(find.text('Squat')).dy),
    );
    await g.up();
    await tester.pump();
    expect(moves, [(0, 2)]);

    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    expect(row, Sizes.row);
    expect(tester.getTopLeft(find.text('Squat')).dx, 50);
    expect(tester.getCenter(grips.first).dx, 360 - Space.lg - 11);
    final top = tester.getTopLeft(find.byKey(const ValueKey('a'))).dy;
    await tester.tapAt(Offset(Space.lg - 10, top + 5));
    await tester.pump();
    expect(find.text('Delete'), findsOneWidget);
    expect(
      tester.getTopRight(find.bySemanticsLabel('Delete Squat')).dx,
      360 - Space.lg,
    );

    await tester.pumpWidget(
      host(
        SizedBox(
          width: 360,
          child: EditRows(
            names: const ['Squat'],
            keys: const ['z'],
            onRemove: (_) {},
            onMove: (_, _) {},
          ),
        ),
        scale: 2,
      ),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('z'))).height,
      tester.getSize(find.text('Squat')).height + 2 * Space.sm,
    );
  });

  testWidgets('stretch.player.rolling-number: a new digit rolls in over '
      '260 ms and reads as plain text', (tester) async {
    await size(tester, 200, 200);
    final semantics = tester.ensureSemantics();
    Widget number(int n) => host(RollingNumber(n, TextStyles.title1));
    await tester.pumpWidget(number(15));
    await tester.pumpWidget(number(14));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('5'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('5'), findsNothing);
    expect(find.text('4'), findsOneWidget);
    expect(find.bySemanticsLabel('14'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('stretch.player.rolling-number: the digit going out rolls down '
      'ahead of the one coming in, so the two never overlap', (tester) async {
    await size(tester, 200, 200);
    Widget number(int n) => host(RollingNumber(n, TextStyles.title1));
    await tester.pumpWidget(number(6));
    await tester.pumpWidget(number(5));
    for (var ms = 0; ms < 260; ms += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      if (find.text('6').evaluate().isEmpty) break;
      expect(
        tester.getRect(find.text('5')).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('6')).top + 0.5),
        reason: '$ms ms',
      );
    }
  });

  testWidgets('shell.push: a pushed screen slides in over 300 ms as the one '
      'under fades out in 200 ms; Back reverses both in 200 ms; a swap at its '
      'own depth cuts', (tester) async {
    await size(tester, 360, 640);
    late BuildContext home;
    PushRoute<void> route(String name, {bool cut = false}) => PushRoute(
      forward: Motion.sheetIn,
      reverse: Motion.sheetOut,
      cut: cut,
      pageBuilder: (context, _, _) => Center(child: Text(name)),
    );
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (_) => PushRoute<void>(
          forward: Motion.sheetIn,
          reverse: Motion.sheetOut,
          pageBuilder: (context, _, _) {
            home = context;
            return const Center(child: Text('under'));
          },
        ),
      ),
    );
    double shown(String name) => tester
        .widgetList<FadeTransition>(
          find.ancestor(
            of: find.text(name),
            matching: find.byType(FadeTransition),
          ),
        )
        .fold(1.0, (a, f) => a * f.opacity.value);
    double left(String name) => tester.getCenter(find.text(name)).dx - 180;

    unawaited(Navigator.of(home).push(route('top')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(shown('under'), inExclusiveRange(0, 1));
    expect(left('top'), inExclusiveRange(0, 360));
    await tester.pump(const Duration(milliseconds: 100));
    expect(shown('under'), 0);
    expect(left('top'), greaterThan(0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(left('top'), 0);

    Navigator.of(home).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(shown('under'), inExclusiveRange(0, 1));
    expect(left('top'), inExclusiveRange(0, 360));
    await tester.pump(const Duration(milliseconds: 100));
    expect(left('top'), 360);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('top'), findsNothing);
    expect(shown('under'), 1);

    unawaited(Navigator.of(home).push(route('a')));
    await tester.pumpAndSettle();
    unawaited(Navigator.of(home).push(route('over')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(shown('a'), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    Navigator.of(home).pop();
    await tester.pumpAndSettle();
    expect(shown('a'), 1);
    unawaited(Navigator.of(home).pushReplacement(route('b', cut: true)));
    await tester.pump();
    await tester.pump();
    expect(left('b'), 0);
    expect(find.text('a'), findsNothing);
  });

  testWidgets('shell.toggle: 51 by 31, the knob slides over 200 ms, a switch '
      'with its state and label', (tester) async {
    await size(tester, 200, 200);
    final semantics = tester.ensureSemantics();
    var on = false;
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, set) =>
              Toggle(on, 'Rest sound', (v) => set(() => on = v)),
        ),
      ),
    );
    expect(tester.getSize(find.byType(SizedBox).last), Sizes.toggle);
    final node = tester.getSemantics(find.byType(Toggle));
    expect(node.label, 'Rest sound');
    expect(node.flagsCollection.isToggled, Tristate.isFalse);
    double knob() => tester
        .widget<Positioned>(
          find.descendant(
            of: find.byType(Toggle),
            matching: find.byType(Positioned),
          ),
        )
        .left!;
    final off = knob();
    await tester.tap(find.byType(Toggle));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(knob(), greaterThan(off));
    await tester.pump(const Duration(milliseconds: 100));
    expect(knob(), off + Sizes.toggle.width - Sizes.knob - 2 * Sizes.knobInset);
    expect(
      tester.getSemantics(find.byType(Toggle)).flagsCollection.isToggled,
      Tristate.isTrue,
    );
    semantics.dispose();
  });

  testWidgets('shell.disclosed: opens over 260 ms; closes over 180 ms, faded '
      'out by 120 ms', (tester) async {
    await size(tester, 200, 400);
    Widget rows(bool open) => host(
      Disclosed(open: open, child: const SizedBox(height: 100, width: 100)),
    );
    await tester.pumpWidget(rows(false));
    double high() => tester.getSize(find.byType(Disclosed)).height;
    double shown() => tester
        .widget<FadeTransition>(find.byType(FadeTransition).last)
        .opacity
        .value;
    expect(high(), 0);
    await tester.pumpWidget(rows(true));
    await tester.pump(const Duration(milliseconds: 130));
    expect(high(), inExclusiveRange(0, 100));
    await tester.pump(const Duration(milliseconds: 130));
    expect(high(), 100);
    expect(shown(), 1);
    await tester.pumpAndSettle();
    await tester.pumpWidget(rows(false));
    await tester.pump(const Duration(milliseconds: 40));
    expect(shown(), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 80));
    expect(shown(), 0);
    expect(high(), greaterThan(0));
    await tester.pump(const Duration(milliseconds: 60));
    expect(high(), 0);
  });

  testWidgets('shell.sheet: rises in 300 ms as the scrim fades in over 240 ms; '
      'a tap on the scrim closes it, sliding out in 200 ms', (tester) async {
    await size(tester, 360, 640);
    var open = false;
    late StateSetter reopen;
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 360,
          height: 640,
          child: StatefulBuilder(
            builder: (context, set) {
              reopen = set;
              return Sheet(
                visible: open,
                onDismiss: () => set(() => open = false),
                children: const [SheetTitle('Body weight')],
              );
            },
          ),
        ),
      ),
    );
    double scrim() =>
        tester.widget<Opacity>(find.byType(Opacity).first).opacity;
    double top() => tester.getTopLeft(find.text('Body weight')).dy;
    reopen(() => open = true);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final rising = top();
    expect(scrim(), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 150));
    expect(scrim(), 1);
    final rest = top();
    expect(rest, lessThan(rising));
    await tester.tapAt(const Offset(180, 20));
    await tester.pump();
    expect(open, isFalse);
    await tester.pump(const Duration(milliseconds: 100));
    expect(top(), greaterThan(rest));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('Body weight'), findsNothing);
  });

  testWidgets('shell.undo-bar: rises over 300 ms, leaves over 200 ms, '
      'announced politely', (tester) async {
    await size(tester, 360, 200);
    final semantics = tester.ensureSemantics();
    Widget bar(String? text) => host(
      SizedBox(
        width: 360,
        height: 200,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: UndoBar(text, () {}, onDismiss: () {}),
        ),
      ),
    );
    await tester.pumpWidget(bar(null));
    expect(find.textContaining('Saved'), findsNothing);
    await tester.pumpWidget(bar('Saved 182.4 lb'));
    await tester.pump(const Duration(milliseconds: 150));
    final mid = tester.getTopLeft(find.textContaining('Saved')).dy;
    await tester.pump(const Duration(milliseconds: 150));
    final up = tester.getTopLeft(find.textContaining('Saved')).dy;
    expect(up, lessThan(mid));
    expect(
      tester
          .getSemantics(find.textContaining('Saved'))
          .flagsCollection
          .isLiveRegion,
      isTrue,
    );
    await tester.pumpWidget(bar(null));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getTopLeft(find.textContaining('Saved')).dy, greaterThan(up));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.textContaining('Saved'), findsNothing);
    semantics.dispose();
  });

  testWidgets('shell.undo-bar: a swipe down or the close button dismisses it '
      'without undoing; a short pull springs back', (tester) async {
    await size(tester, 360, 200);
    final semantics = tester.ensureSemantics();
    var dismissed = 0;
    var undone = 0;
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 360,
          height: 200,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: UndoBar(
              'Saved 182.4 lb',
              () => undone++,
              onDismiss: () => dismissed++,
            ),
          ),
        ),
      ),
    );
    final text = find.text('Saved 182.4 lb');
    final rest = tester.getTopLeft(text).dy;
    await tester.drag(text, const Offset(0, 24));
    await tester.pumpAndSettle();
    expect(dismissed, 0);
    expect(tester.getTopLeft(text).dy, moreOrLessEquals(rest, epsilon: 0.01));

    final close = find.bySemanticsLabel('Dismiss');
    expect(tester.getSize(close).shortestSide, Sizes.tapTarget);
    expect(
      tester.getSemantics(close),
      matchesSemantics(
        label: 'Dismiss',
        isButton: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    await tester.tap(close);
    await tester.pump();
    expect(dismissed, 1);

    await tester.drag(text, const Offset(0, 80));
    await tester.pump();
    expect(dismissed, 2);
    expect(undone, 0);
    semantics.dispose();
  });
}
