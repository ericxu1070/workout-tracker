import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/row_zoom.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/ripple_route.dart';

import '../onboarding/harness.dart';

const _in = Duration(milliseconds: 300);
const _out = Duration(milliseconds: 250);
const _frame = Duration(milliseconds: 16);

/// Counts its builds, as a page that reads the theme or the screen's size is
/// built again when it moves to a new parent.
class _Below extends StatelessWidget {
  const _Below();

  static var builds = 0;

  @override
  Widget build(BuildContext context) {
    MediaQuery.sizeOf(context);
    builds++;
    return const SizedBox.expand();
  }
}

enum _Kind { push, ripple, zoom }

PageRoute<void> _route(_Kind kind, BuildContext context, Widget page) =>
    switch (kind) {
      _Kind.push => PushRoute<void>(
        forward: _in,
        reverse: _out,
        pageBuilder: (_, _, _) => page,
      ),
      _Kind.ripple => RippleRoute<void>(
        center: const Offset(180, 700),
        forward: _in,
        reverse: _out,
        pageBuilder: (_, _, _) => page,
      ),
      _Kind.zoom => RowZoomRoute(
        context: context,
        row: GlobalKey(),
        pageBuilder: (_, _, _) => page,
      ),
    };

NavigatorState _nav(WidgetTester tester) =>
    tester.state<NavigatorState>(find.byType(Navigator).first);

/// How strongly the page below shows, all fades over it multiplied.
double _shown(Finder below) {
  var shown = 1.0;
  below.evaluate().single.visitAncestorElements((e) {
    if (e.widget case final FadeTransition f) shown *= f.opacity.value;
    return true;
  });
  return shown;
}

Future<List<double>> _frames(WidgetTester tester, Finder below) async {
  final all = <double>[];
  for (var i = 0; i < 60; i++) {
    await tester.pump(_frame);
    if (below.evaluate().isEmpty) break;
    all.add(_shown(below));
  }
  return all;
}

void main() {
  final both = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });

  for (final below in [null, ..._Kind.values]) {
    for (final above in _Kind.values) {
      testWidgets('${below?.name ?? 'the first page'} stays in place under '
          '${above.name}, and fades only under push', (tester) async {
        await launch(tester, Rig(log: started()));
        final nav = _nav(tester);
        Finder page = find.byType(HomeScreen, skipOffstage: false);
        if (below != null) {
          nav.push(_route(below, nav.context, const _Below()));
          await tester.pumpAndSettle();
          page = find.byType(_Below, skipOffstage: false);
        }
        Element at() => page.evaluate().single;
        final parents = <Element>[];
        void chain(List<Element> into) => at().visitAncestorElements((e) {
          into.add(e);
          return true;
        });
        chain(parents);
        final builds = _Below.builds;

        nav.push(_route(above, nav.context, const SizedBox.expand()));
        final opening = await _frames(tester, page);
        nav.pop();
        final closing = await _frames(tester, page);

        final after = <Element>[];
        chain(after);
        expect(after, parents);
        expect(_Below.builds, builds);
        expect(closing.last, 1);
        final faded = above == _Kind.push;
        expect(opening.any((o) => o < 0.5), faded);
        expect(closing.any((o) => o < 0.5), faded);
      }, variant: both);
    }
  }

  testWidgets('an edge swipe let go half way leaves the page below in place '
      'and hidden', (tester) async {
    await launch(tester, Rig(log: started()));
    final nav = _nav(tester);
    final page = find.byType(HomeScreen, skipOffstage: false);
    nav.push(_route(_Kind.push, nav.context, const _Below()));
    await tester.pumpAndSettle();
    final builds = _Below.builds;
    final home = page.evaluate().single;
    final drag = await tester.startGesture(const Offset(5, 400));
    await drag.moveBy(const Offset(40, 0));
    await drag.moveBy(const Offset(76, 0));
    await tester.pump();
    expect(_shown(page), closeTo(0.32, 0.12));
    await drag.up();
    await tester.pumpAndSettle();
    expect(nav.canPop(), isTrue);
    expect(find.byType(HomeScreen), findsNothing);
    expect(page.evaluate().single, same(home));
    expect(_Below.builds, builds);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
