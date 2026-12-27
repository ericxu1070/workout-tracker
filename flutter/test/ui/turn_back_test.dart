import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/ripple_route.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';

const _in = Duration(milliseconds: 300);
const _out = Duration(milliseconds: 250);
const _it = Key('it');
const _below = Key('below');

Widget _app(Widget child) => WidgetsApp(
  color: darkLook.accent,
  pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) =>
      PushRoute<T>(forward: _in, reverse: _out, pageBuilder: (c, _, _) => b(c)),
  builder: (context, page) => RepsilonTheme(
    palette: darkLook,
    child: DefaultTextStyle(style: TextStyles.body, child: page!),
  ),
  home: child,
);

/// How strongly [of] shows, all fades over it multiplied.
double _shown(WidgetTester t, Finder of) {
  var shown = 1.0;
  t.element(of).visitAncestorElements((e) {
    if (e.widget case final FadeTransition f) shown *= f.opacity.value;
    return true;
  });
  return shown;
}

/// Turns a motion back at each tenth of its way in, and expects no part of
/// [seen] (each from 0 to 1) to move further in one millisecond than a page
/// does at its fastest.
Future<void> _smooth(
  WidgetTester t, {
  required Duration length,
  required Future<void> Function() start,
  required Future<void> Function() back,
  required Map<String, double> Function() seen,
}) async {
  for (var tenth = 1; tenth < 10; tenth++) {
    await start();
    await t.pump();
    await t.pump(length * (tenth / 10));
    var was = seen();
    await back();
    for (var ms = 0; ms < 20; ms++) {
      await t.pump(Duration(milliseconds: ms == 0 ? 0 : 1));
      final now = seen();
      for (final part in was.keys) {
        expect(
          now[part],
          closeTo(was[part]!, 0.04),
          reason: '$part, turned back at $tenth/10, $ms ms after',
        );
      }
      was = now;
    }
    await t.pumpAndSettle();
  }
}

void main() {
  const page = ColoredBox(key: _it, color: Shades.black);
  final routes =
      <String, (PageRoute<void> Function(), double Function(WidgetTester))>{
        'a page': (
          () => PushRoute<void>(
            forward: _in,
            reverse: _out,
            pageBuilder: (_, _, _) => page,
          ),
          (t) => t.getTopLeft(find.byKey(_it)).dx / 800,
        ),
        'the Track circle page': (
          () => RippleRoute<void>(
            center: const Offset(400, 550),
            forward: _in,
            reverse: _out,
            pageBuilder: (_, _, _) => page,
          ),
          (t) {
            final oval = t.widget<ClipOval>(
              find.ancestor(
                of: find.byKey(_it),
                matching: find.byType(ClipOval),
              ),
            );
            return oval.clipper!.getClip(const Size(800, 600)).width / 2000;
          },
        ),
      };
  for (final MapEntry(key: name, value: (route, place)) in routes.entries) {
    testWidgets(
      '$name turned back half way goes on from where it is, and so '
      'does the page below',
      (t) async {
        await t.pumpWidget(_app(const SizedBox.expand(key: _below)));
        final nav = t.state<NavigatorState>(find.byType(Navigator));
        await _smooth(
          t,
          length: _in,
          start: () async => unawaited(nav.push(route())),
          back: () async => nav.pop(),
          seen: () => {
            'place': place(t),
            'below': _shown(t, find.byKey(_below, skipOffstage: false)),
          },
        );
      },
      variant: TargetPlatformVariant.all(
        excluding: {
          TargetPlatform.fuchsia,
          TargetPlatform.linux,
          TargetPlatform.macOS,
          TargetPlatform.windows,
        },
      ),
    );
  }

  /// Puts [of] on screen with a value that [_smooth] flips.
  Future<Future<void> Function()> flips(
    WidgetTester t,
    Widget Function(bool on) of,
  ) async {
    var on = false;
    late StateSetter set;
    await t.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, s) {
            set = s;
            return Align(alignment: Alignment.topLeft, child: of(on));
          },
        ),
      ),
    );
    return () async => set(() => on = !on);
  }

  const box = SizedBox(key: _it, width: 200, height: 100);

  testWidgets('a list that opens, turned back half way, goes on from where '
      'it is', (t) async {
    final flip = await flips(t, (on) => Disclosed(open: on, child: box));
    await _smooth(
      t,
      length: Motion.discloseIn,
      start: flip,
      back: flip,
      seen: () => {
        'height': t.getSize(find.byType(Disclosed)).height / 100,
        'fade': _shown(t, find.byKey(_it)),
      },
    );
  });

  testWidgets('the undo bar, dismissed as it rises, goes on from where it '
      'is', (t) async {
    final flip = await flips(
      t,
      (on) => UndoBar(on ? 'Saved' : null, () {}, onDismiss: () {}),
    );
    final bar = find.byType(PhysicalShape);
    await _smooth(
      t,
      length: Motion.sheetIn,
      start: flip,
      back: flip,
      seen: () => {
        'height': t.getSize(find.byType(UndoBar)).height / 80,
        'top': t.getTopLeft(bar).dy / 80,
        'fade': _shown(t, bar),
      },
    );
  });
}
