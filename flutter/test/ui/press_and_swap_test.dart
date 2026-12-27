import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';

const _frame = Duration(milliseconds: 10);

Widget _app(Widget child) => WidgetsApp(
  color: darkLook.accent,
  builder: (context, _) => RepsilonTheme(
    palette: darkLook,
    child: DefaultTextStyle(
      style: TextStyles.body,
      child: Overlay(initialEntries: [OverlayEntry(builder: (_) => child)]),
    ),
  ),
);

void _still(WidgetTester t) {
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

void main() {
  group('a button on a page that scrolls', () {
    var taps = 0;
    final button = find.byType(Pressable);

    Future<void> show(WidgetTester t) {
      taps = 0;
      return t.pumpWidget(
        _app(
          ListView(
            children: [
              Pressable(
                onTap: () => taps++,
                child: const SizedBox(height: 60, width: 300),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      );
    }

    double scale(WidgetTester t) => t
        .widget<Transform>(
          find.descendant(of: button, matching: find.byType(Transform)),
        )
        .transform
        .storage[0];

    testWidgets('acts at the lift of a quick tap, and shows its press all '
        'the way in and out', (t) async {
      await show(t);
      await t.tap(button);
      expect(taps, 1);
      final seen = <double>[];
      for (var i = 0; i < 40; i++) {
        await t.pump(_frame);
        seen.add(scale(t));
      }
      final full = t.widget<Pressable>(button).scale;
      expect(seen.reduce((a, b) => a < b ? a : b), closeTo(full, 0.0001));
      expect(seen.last, 1);
    });

    testWidgets('shows nothing when a scroll starts on it', (t) async {
      await show(t);
      final g = await t.startGesture(t.getCenter(button));
      for (var i = 0; i < 20; i++) {
        await g.moveBy(const Offset(0, -2.5));
        await t.pump(_frame);
        expect(scale(t), 1);
      }
      await g.up();
      await t.pumpAndSettle();
      expect(scale(t), 1);
      expect(taps, 0);
    });

    testWidgets('held and then dragged off, lets go at once', (t) async {
      await show(t);
      final g = await t.startGesture(t.getCenter(button));
      await t.pump(const Duration(milliseconds: 150));
      await t.pump(_frame);
      expect(scale(t), lessThan(1));
      await g.moveBy(const Offset(0, -60));
      await t.pumpAndSettle();
      expect(scale(t), 1);
      await g.up();
      await t.pumpAndSettle();
      expect(taps, 0);
    });

    testWidgets('is never left pressed with animations off', (t) async {
      _still(t);
      await show(t);
      for (var i = 0; i < 3; i++) {
        await t.tap(button);
        await t.pump();
        expect(scale(t), 1);
      }
      expect(taps, 3);
    });
  });

  group('a switch', () {
    Color fill(WidgetTester t) =>
        t.widget<Pressable>(find.byType(Pressable)).fill;

    Future<void> show(WidgetTester t) {
      var on = false;
      return t.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, set) =>
                Center(child: Toggle(on, 'Sound', (v) => set(() => on = v))),
          ),
        ),
      );
    }

    testWidgets('takes its color as its knob slides, both ways', (t) async {
      await show(t);
      final ends = [darkLook.fillPressed, darkLook.accent];
      for (final (from, to) in [(ends[0], ends[1]), (ends[1], ends[0])]) {
        expect(fill(t), from);
        await t.tap(find.byType(Toggle));
        await t.pump();
        await t.pump(Motion.toggle ~/ 4);
        expect(fill(t), isNot(anyOf(from, to)));
        await t.pump(Motion.toggle);
        expect(fill(t), to);
        await t.pumpAndSettle();
      }
    });

    testWidgets('changes at once with animations off', (t) async {
      _still(t);
      await show(t);
      await t.tap(find.byType(Toggle));
      await t.pump();
      await t.pump();
      expect(fill(t), darkLook.accent);
    });
  });

  group('a dropdown', () {
    late List<String> picks;
    final option = find.text('Oldest');

    Future<void> show(WidgetTester t) async {
      picks = [];
      await t.pumpWidget(
        _app(
          Align(
            alignment: Alignment.topLeft,
            child: Dropdown(
              label: 'Sort',
              text: 'Newest',
              options: const [('new', 'Newest'), ('old', 'Oldest')],
              selected: 'new',
              onPick: picks.add,
            ),
          ),
        ),
      );
      await t.tap(find.text('Newest'));
      await t.pumpAndSettle();
    }

    double shown(WidgetTester t) => t
        .widget<Opacity>(
          find.ancestor(of: option, matching: find.byType(Opacity)).last,
        )
        .opacity;

    testWidgets('fades out over 80 ms, and takes no tap and no screen reader '
        'action on its way', (t) async {
      final semantics = t.ensureSemantics();
      await show(t);
      expect(find.semantics.byLabel('Oldest'), findsOne);
      final at = t.getCenter(option);
      await t.tapAt(const Offset(700, 500));
      await t.pump();
      await t.pump(Motion.fadeOut ~/ 2);
      expect(shown(t), closeTo(0.5, 0.01));
      expect(find.semantics.byLabel('Oldest'), findsNothing);
      await t.tapAt(at);
      expect(picks, isEmpty);
      await t.pump(Motion.fadeOut);
      await t.pump();
      expect(option, findsNothing);
      semantics.dispose();
    });

    testWidgets('opened again as it fades, turns back and stays', (t) async {
      await show(t);
      await t.tapAt(const Offset(700, 500));
      await t.pump();
      await t.pump(Motion.fadeOut ~/ 2);
      final half = shown(t);
      await t.tap(find.byType(FilterChip));
      await t.pump();
      expect(shown(t), closeTo(half, 0.01));
      await t.pumpAndSettle();
      expect(shown(t), 1);
      await t.tap(option);
      expect(picks, ['old']);
      await t.pumpAndSettle();
      expect(option, findsNothing);
    });

    testWidgets('goes at once with animations off', (t) async {
      _still(t);
      await show(t);
      await t.tap(option);
      await t.pump();
      expect(option, findsNothing);
      expect(picks, ['old']);
    });
  });
}
