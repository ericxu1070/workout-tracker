import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:repsilon/exercises/row_zoom.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/ripple_route.dart';
import 'package:repsilon/ui/theme.dart';

const _page = Key('page');
final _row = GlobalKey();

void _set(WidgetTester t, FakeAccessibilityFeatures features) {
  t.platformDispatcher.accessibilityFeaturesTestValue = features;
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Widget _built(BuildContext _, _, _) =>
    const ColoredBox(key: _page, color: Color(0xFF000000));

final _routes = <String, PageRoute<void> Function(BuildContext)>{
  'pushed': (c) => PushRoute<void>(
    forward: Motion.of(c, Motion.sheetIn),
    reverse: Motion.of(c, Motion.sheetOut),
    pageBuilder: _built,
  ),
  'from the Track menu': (c) => RippleRoute<void>(
    center: const Offset(200, 500),
    forward: Motion.of(c, Motion.rippleIn),
    reverse: Motion.of(c, Motion.rippleOut),
    pageBuilder: _built,
  ),
  'from an exercise row': (c) =>
      RowZoomRoute(context: c, row: _row, pageBuilder: _built),
};

/// Opens [route] over a first page, and stops on the frame after.
Future<NavigatorState> _open(
  WidgetTester t,
  PageRoute<void> Function(BuildContext) route,
) async {
  await t.pumpWidget(MaterialApp(home: SizedBox.expand(key: _row)));
  final nav = t.state<NavigatorState>(find.byType(Navigator));
  nav.push(route(nav.context));
  await t.pump();
  await t.pump(const Duration(milliseconds: 16));
  return nav;
}

void main() {
  testWidgets('iOS Reduce Motion and Android Remove animations each turn '
      'motion off, while the app is open', (t) async {
    late bool on;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            on = Motion.on(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(on, isTrue);
    for (final off in const [
      FakeAccessibilityFeatures(reduceMotion: true),
      FakeAccessibilityFeatures(disableAnimations: true),
    ]) {
      _set(t, off);
      await t.pump();
      expect(on, isFalse);
      _set(t, const FakeAccessibilityFeatures());
      await t.pump();
      expect(on, isTrue);
    }
  });

  for (final MapEntry(key: name, value: route) in _routes.entries) {
    testWidgets('a page $name is there at once with Reduce Motion, and gone '
        'at once', (t) async {
      _set(t, const FakeAccessibilityFeatures(reduceMotion: true));
      final nav = await _open(t, route);
      expect(ModalRoute.of(t.element(find.byKey(_page)))!.animation!.value, 1);
      nav.pop();
      await t.pump();
      await t.pump();
      expect(find.byKey(_page), findsNothing);
    });

    testWidgets('a page $name before Reduce Motion came on goes at once', (
      t,
    ) async {
      final nav = await _open(t, route);
      expect(
        ModalRoute.of(t.element(find.byKey(_page)))!.animation!.value,
        lessThan(1),
      );
      await t.pumpAndSettle();
      _set(t, const FakeAccessibilityFeatures(reduceMotion: true));
      await t.pump();
      nav.pop();
      await t.pump();
      await t.pump();
      expect(find.byKey(_page), findsNothing);
    });
  }

  testWidgets('a guide screen keeps its state when Reduce Motion comes on, and '
      'the next one replaces it at once', (t) async {
    Widget guide(String at) => MaterialApp(
      home: StepSlide(
        forward: true,
        child: Material(
          key: ValueKey('page $at'),
          child: TextField(key: Key(at)),
        ),
      ),
    );
    await t.pumpWidget(guide('one'));
    await t.pumpWidget(guide('two'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'typed');
    _set(t, const FakeAccessibilityFeatures(reduceMotion: true));
    await t.pump();
    expect(find.text('typed'), findsOneWidget);

    await t.pumpWidget(guide('three'));
    expect(find.byKey(const Key('two')), findsNothing);
    expect(t.getTopLeft(find.byKey(const Key('three'))).dx, 0);
  });

  for (final still in [false, true]) {
    testWidgets('the edge drag back, still: $still', (t) async {
      await _open(t, _routes['pushed']!);
      await t.pumpAndSettle();
      _set(t, FakeAccessibilityFeatures(reduceMotion: still));
      await t.pump();
      final g = await t.startGesture(const Offset(5, 300));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(50, 0));
        await t.pump(const Duration(milliseconds: 16));
      }
      final left = t.getTopLeft(find.byKey(_page)).dx;
      expect(left, still ? 0 : greaterThan(300));
      await g.up();
      if (still) {
        await t.pump();
        await t.pump();
      } else {
        await t.pumpAndSettle();
      }
      expect(find.byKey(_page), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }
}
