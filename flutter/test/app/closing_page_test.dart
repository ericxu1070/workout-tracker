import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/history/history_screen.dart' as history;
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/account/gym_pass_ui.dart';
import 'package:repsilon/stretch_ui/routine_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/session.dart';

import '../history/fixtures.dart' show FakePick;
import '../looks.dart';
import '../number_input.dart';
import '../stretch_ui/harness.dart' show FakeCoach;
import '../workout/harness.dart' show guard, tapText;
import 'pages_test.dart' show below, launch, now;

final _picture = find.descendant(
  of: find.byType(LastLook),
  matching: find.byType(RawImage),
);

/// How many colors the picture that stands in for a closing page holds.
Future<int> _colors(WidgetTester t) async {
  final bytes = await t.runAsync(
    () => t.widget<RawImage>(_picture.last).image!.toByteData(),
  );
  return bytes!.buffer.asUint32List().toSet().length;
}

/// Expects [page] to be closing as a picture that shows it and takes no tap
/// and no screen reader action, and [log] to stay as it is until it is gone.
Future<void> _closesAsPicture(
  WidgetTester t,
  Finder page,
  Future<List<int>> Function() log,
) async {
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 60));
  expect(page, findsNothing, reason: 'the page itself is gone');
  expect(await _colors(t), greaterThan(20));
  final inside = find
      .ancestor(of: _picture, matching: find.byType(LastLook))
      .first;
  expect(
    find.descendant(of: inside, matching: find.byType(RawGestureDetector)),
    findsNothing,
  );
  expect(
    find.descendant(of: inside, matching: find.byType(Semantics)),
    findsNothing,
  );
  final was = await log();
  for (var y = 60.0; y < 780; y += 40) {
    for (final x in [60.0, 180.0, 330.0]) {
      await t.tapAt(Offset(x, y));
    }
  }
  await t.pump(const Duration(milliseconds: 60));
  expect(await log(), was);
  await t.pump(const Duration(milliseconds: 500));
  await t.pump();
  expect(find.byType(RawImage), findsNothing);
  expect(await log(), was);
}

void main() {
  testWidgets('an ended workout closes as a picture of its page', (t) async {
    final (model, _) = await launch(t);
    await tapText(t, 'Start workout');
    await t.pump();
    await below(t, 'End workout');
    await tapText(t, 'End workout');
    await guard(t);
    await t.tap(find.text('End workout', findRichText: true).last);
    await _closesAsPicture(t, find.byType(SessionScreen), model.bytes);
    expect(model.state.active, isNull);
    expect(find.byType(WorkoutFlow), findsNothing);
  });

  testWidgets('a number still being typed when its workout ends is not '
      'written to it', (t) async {
    final (model, _) = await launch(t);
    await tapText(t, 'Start workout');
    await t.pump();
    final field = t.widgetList<NumberField>(find.byType(NumberField)).first;
    await typeNumber(t, field.label, '7');
    await model.apply(Commands.end(model.state, now, null));
    await _closesAsPicture(t, find.byType(SessionScreen), model.bytes);
    expect(find.byType(WorkoutFlow), findsNothing);
  });

  testWidgets('an ended workout is gone at once with animations off', (
    t,
  ) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final (model, _) = await launch(t);
    await tapText(t, 'Start workout');
    await t.pump();
    await model.apply(Commands.end(model.state, now, null));
    for (var i = 0; i < 3; i++) {
      await t.pump();
    }
    expect(find.byType(WorkoutFlow), findsNothing);
    expect(find.byType(RawImage), findsNothing);
  });

  testWidgets('a deleted routine closes as a picture of its page', (t) async {
    final (model, _) = await launch(t);
    await tapText(t, 'Stretching');
    await t.tap(find.bySemanticsLabel('Open Desk reset').first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await tapText(t, 'Edit');
    await below(t, 'Delete routine');
    await tapText(t, 'Delete routine');
    await guard(t);
    await t.tap(find.text('Delete routine', findRichText: true).last);
    await _closesAsPicture(t, find.byType(StretchRoutineScreen), model.bytes);
    expect(model.state.customStretches, isEmpty);
  });

  /// A blank first page, and the app's own pages to open over it.
  Future<(AppModel, Pages, BuildContext)> over(WidgetTester t) async {
    t.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(720, 1560);
    addTearDown(t.view.reset);
    final (model, _) = await launch(t);
    final pages = Pages(model, (_) => FakeCoach());
    await t.pumpWidget(
      WidgetsApp(
        color: darkLook.accent,
        pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) =>
            PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
        builder: (context, page) => RepsilonTheme(
          palette: darkLook,
          child: DefaultTextStyle(
            style: TextStyles.body.copyWith(color: darkLook.fg),
            child: page!,
          ),
        ),
        home: const SizedBox.expand(key: Key('home')),
      ),
    );
    return (model, pages, t.element(find.byKey(const Key('home'))));
  }

  testWidgets('a deleted workout closes as a picture of its page', (t) async {
    final (model, pages, context) = await over(t);
    await model.apply(Commands.start(model.state, now));
    final ex = model.state.sessionExercises().first;
    await model.apply(
      Commands.logSet(model.state, ex, 1, 5, ex.weight!, now, const {}),
    );
    await model.apply(Commands.end(model.state, now, null));
    final id = model.state.sessions.last.id;
    pages.session(context, id, FakePick(null).call).ignore();
    await t.pumpAndSettle();
    await model.apply(Commands.delete(model.state, WorkoutDeletion(id)));
    await _closesAsPicture(t, find.byType(history.SessionScreen), model.bytes);
  });

  testWidgets('the last gym pass removed closes as a picture', (t) async {
    final (model, pages, context) = await over(t);
    await pages.kept.pass.save((
      id: 'a',
      gym: 'Harbor Barbell Club',
      number: 'HBC-0042-7781',
      format: PassFormat.code128,
    ));
    pages.pass(context).ignore();
    await t.pumpAndSettle();
    expect(find.byType(PassScreen), findsOneWidget);
    await pages.kept.pass.remove('a');
    await _closesAsPicture(t, find.byType(PassScreen), model.bytes);
  });
}
