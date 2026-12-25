import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/engine/ladders.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/exercises/descriptions.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/library.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import '../history/fixtures.dart';
import '../stretch_ui/harness.dart' show FakeCoach;

final class _Routes extends NavigatorObserver {
  final changes = <String>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      changes.add('push');

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      changes.add('replace');

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      changes.add('pop');
}

/// [id]'s page pushed over the Exercises tab as the app pushes it, on a
/// 360 by 800 dp phone at [scale] text, over the demo log with the second
/// step of every ladder logged, so a tap goes from an unlogged page to a
/// logged one and back.
Future<(AppModel, _Routes)> _open(
  WidgetTester tester,
  String id, {
  double width = 360,
  double scale = 1,
}) async {
  surface(tester, width, 800);
  final model = AppModel.memory(now, demoLog(now));
  for (final l in Ladders.all) {
    await model.apply(
      Commands.quickLog(model.state, model.state.name(l[1]), 3, 5, null, now),
    );
  }
  expect({
    for (final l in model.state.exerciseLogs()) l.id,
  }, containsAll([for (final l in Ladders.all) l[1]]));
  final pages = Pages(model, (_) => FakeCoach());
  final routes = _Routes();
  await tester.pumpWidget(
    MaterialApp(
      navigatorObservers: [routes],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: RepsilonTheme(
          palette: Palettes.of(true, Tint.blue),
          child: DefaultTextStyle(
            style: TextStyles.body.copyWith(
              color: Palettes.of(true, Tint.blue).fg,
            ),
            child: child!,
          ),
        ),
      ),
      home: Builder(builder: (context) => pages.exercises(context)),
    ),
  );
  await tester.pumpAndSettle();
  pages.lift(tester.element(find.byType(ExercisesScreen)), id);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  routes.changes.clear();
  return (model, routes);
}

Finder get _ladder => find.text('Learn in this order');

Finder get _scrollable => find
    .descendant(of: find.byType(LiftScreen), matching: find.byType(Scrollable))
    .first;

Finder get _title => find.byWidgetPredicate(
  (w) => w is Semantics && (w.properties.header ?? false),
);

Offset _at(WidgetTester tester) =>
    tester.renderObject<RenderBox>(_ladder).localToGlobal(Offset.zero);

void main() {
  for (final (width, scale) in [(360.0, 1.0), (320.0, 2.0)]) {
    testWidgets('lift.ladder at $width dp and ${scale * 100}% text: a tap on '
        'another step switches the page in place, on the same route, with '
        'the ladder where it was and the title, figure and How to of the '
        'step', (tester) async {
      final steps = {for (final l in Ladders.all) ...l};
      final starts = [
        for (final l in Ladders.all) l.first,
        for (final m in Catalog.all)
          if (Ladders.of(m.id) != null && !steps.contains(m.id)) m.id,
      ];
      for (final start in starts) {
        final ladder = Ladders.of(start)!;
        final (model, routes) = await _open(
          tester,
          start,
          width: width,
          scale: scale,
        );
        await tester.scrollUntilVisible(_ladder, 200, scrollable: _scrollable);
        await tester.pump(const Duration(seconds: 1));
        await Scrollable.ensureVisible(tester.element(_ladder), alignment: 0.3);
        await tester.pump(const Duration(seconds: 1));
        final page = ModalRoute.of(tester.element(find.byType(LiftScreen)));
        for (final step in [
          ...ladder.where((s) => s != start),
          if (ladder.contains(start)) start,
        ]) {
          final name = model.state.name(step);
          final row = find.descendant(
            of: find.byType(GroupRow),
            matching: find.text(name),
          );
          await tester.ensureVisible(row.first);
          await tester.pump(const Duration(seconds: 1));
          final top = _at(tester);
          await tester.tap(row.first);
          await tester.pump();
          expect(routes.changes, isEmpty, reason: step);
          expect(
            ModalRoute.of(tester.element(find.byType(LiftScreen))),
            same(page),
            reason: step,
          );
          expect(_at(tester), top, reason: step);
          final inline = find.byWidgetPredicate(
            (w) =>
                w is Txt &&
                w.style == TextStyles.headline &&
                w.maxLines == 1 &&
                w.text == name,
          );
          expect(
            inline,
            findsOneWidget,
            reason: 'inline title after tapping $name',
          );
          await tester.pump(const Duration(milliseconds: 200));
          expect(_at(tester), top, reason: '$step after 200 ms');
          final scroll = tester.state<ScrollableState>(_scrollable).position;
          final down = scroll.pixels;
          scroll.jumpTo(0);
          await tester.pump();
          expect(
            find.descendant(of: _title, matching: find.text(name)),
            findsOneWidget,
            reason: step,
          );
          expect(
            tester.widget<FigureWell>(find.byType(FigureWell)).id,
            step,
            reason: step,
          );
          final how = find.text(
            Descriptions.steps(Descriptions.of(step)!).first,
          );
          await tester.ensureVisible(how.last);
          await tester.pump();
          expect(how.hitTestable(), findsOneWidget, reason: step);
          scroll.jumpTo(down);
          await tester.pump();
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
