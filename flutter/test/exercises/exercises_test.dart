import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/body_weight_screen.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/history/history_math.dart' show lbTenths;
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/components.dart';

import '../history/fixtures.dart';
import '../workout/harness.dart' show field, turn, type;

final opened = <String>[];
var bodyWeights = 0;
var backs = 0;

Future<void> show(WidgetTester tester, Widget screen) async {
  surface(tester, 360, 2400);
  await tester.pumpWidget(app(Overlay.wrap(child: screen)));
  await tester.pumpAndSettle();
}

Widget exercisesOf(Recorder r, {bool mapOpen = false}) => Live(
  r,
  (s) => ExercisesScreen(
    state: s,
    now: () => now,
    onOpen: opened.add,
    onBodyWeight: () => bodyWeights++,
    onStrength: () {},
    mapOpen: mapOpen,
  ),
);

/// [id]'s page with Remove animations on, so its figure stands still and a
/// settle ends.
Widget liftOf(Recorder r, String id) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: true),
    child: Live(
      r,
      (s) => LiftScreen(
        state: s,
        id: id,
        now: () => now,
        apply: r.apply,
        onBack: () => backs++,
        onStrength: () {},
      ),
    ),
  ),
);

/// The made-up lifter's log with no weigh-in in it.
Recorder unweighed() => recorder([
  for (final e in seed())
    if (e.$2 is! BodyWeightLogged) e,
]);

Widget bodyWeightOf(Recorder r) => Live(
  r,
  (s) => BodyWeightScreen(
    state: s,
    now: () => now,
    apply: r.apply,
    onBack: () => backs++,
  ),
);

Future<void> tapSegment(WidgetTester tester, String label) async {
  await tester.tapAt(
    tester.getCenter(
      find
          .descendant(
            of: find.byType(Segmented),
            matching: find.bySemanticsLabel(label),
          )
          .first,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    opened.clear();
    bodyWeights = 0;
    backs = 0;
    ExercisesFind.query = '';
    ExercisesFind.filter = const LibraryFilter();
  });

  testWidgets('sheets.weigh-in.undo: Save on a weigh-in\'s edit writes what '
      'Commands.logBodyWeight does, and undoes', (tester) async {
    final s = seed();
    final r = recorder(s);
    final was = history(s, r);
    await show(tester, bodyWeightOf(r));
    final before = r.state;
    final newest = before.weighIns().last;
    await tester.tap(find.byKey(ValueKey('weighIn/${newest.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit weigh-in'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Day before'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save ${lbTenths(newest.lb)}'));
    await tester.pumpAndSettle();
    final at = newest.at.minusDays(1);
    expect(
      r.lines(),
      asLines(Commands.logBodyWeight(before, newest.id, at, newest.lb), now),
    );
    expect(r.lines(), isNotEmpty);
    expect(find.text('Saved ${lbTenths(newest.lb)}'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(history(s, r), was);
  });

  testWidgets('shell.undo-bar: after a weigh-in\'s edit, the last weigh-in '
      'on Body weight scrolls above the bar and takes taps, at 320 dp and '
      '200% text', (tester) async {
    surface(tester, 320, 640);
    final r = recorder(seed());
    await tester.pumpWidget(app(bodyWeightOf(r), width: 320, scale: 2));
    await tester.pumpAndSettle();
    final newest = find.byKey(
      ValueKey('weighIn/${r.state.weighIns().last.id}'),
    );
    await tester.scrollUntilVisible(newest, 200);
    await tester.tap(newest);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Day before'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Save ').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved '), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -20000));
    await tester.pumpAndSettle();
    final bar = tester.getRect(
      find
          .descendant(
            of: find.byType(UndoBar),
            matching: find.byType(PhysicalShape),
          )
          .first,
    );
    final oldest = find.byKey(
      ValueKey('weighIn/${r.state.weighIns().first.id}'),
    );
    expect(tester.getRect(oldest).overlaps(bar), isFalse);
    expect(oldest.hitTestable(), findsOneWidget);
    await tester.tap(oldest);
    await tester.pumpAndSettle();
    expect(find.text('Edit weigh-in'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('lift.quick-log says Saved with Undo, which clears the sets it '
      'wrote', (tester) async {
    final r = recorder();
    await show(tester, liftOf(r, 'squat'));
    await tester.tap(find.text('Quick log'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 410)),
    );
    await tester.tap(find.textContaining(RegExp(r'^Log \d')).last);
    await tester.pumpAndSettle();
    final written = r.state.oneOffs.keys.last;
    final logged = r.lines().length;
    expect(
      find.textContaining(RegExp(r'^Saved Squat · \d+ × ')),
      findsOneWidget,
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(r.lines().skip(logged), [
      ...asLines([OneOffCleared(id: written)], now),
    ]);
    expect(r.state.oneOffs.containsKey(written), isFalse);
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('lift.bodyweight-factor writes one ExerciseMeta', (tester) async {
    final r = recorder();
    await show(tester, liftOf(r, 'push_up'));
    expect(find.textContaining(RegExp(r'^Default \d+%$')), findsOneWidget);
    await type(tester, 'Factor (%)', '70');
    expect(r.lines(), isEmpty);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(
      r.lines(),
      asLines([
        const ExerciseMeta(exercise: 'push_up', bodyweightFactor: 0.7),
      ], now),
    );
    expect(tester.widget<NumberField>(field('Factor (%)')).value, '70');
    expect(find.text('Next time'), findsOneWidget);
    expect(find.text('Progression'), findsOneWidget);
  });

  testWidgets('lift.bodyweight-factor turned writes once, as it lands', (
    tester,
  ) async {
    final r = recorder();
    await show(tester, liftOf(r, 'push_up'));
    final was = int.parse(
      tester.widget<NumberField>(field('Factor (%)')).value,
    );
    await turn(tester, 'Factor (%)', 4);
    expect(r.lines(), isEmpty, reason: 'a swipe scrolls the page');
    await turn(tester, 'Factor (%)', 4, hold: true);
    expect(
      r.lines(),
      asLines([
        ExerciseMeta(exercise: 'push_up', bodyweightFactor: (was + 4) / 100),
      ], now),
    );
  });

  testWidgets('a screen reader steps the weigh-in slider, never drags it', (
    tester,
  ) async {
    final r = recorder(seed());
    await show(tester, bodyWeightOf(r));
    final newest = r.state.weighIns().last;
    await tester.tap(find.byKey(ValueKey('weighIn/${newest.id}')));
    await tester.pumpAndSettle();
    final data = tester
        .getSemantics(find.bySemanticsLabel(RegExp('Weight\$')))
        .getSemanticsData();
    expect(data.hasAction(SemanticsAction.increase), isTrue);
    expect(data.hasAction(SemanticsAction.scrollLeft), isFalse);
    expect(data.hasAction(SemanticsAction.scrollRight), isFalse);
  });

  testWidgets('a weigh-in shows the slider\'s weight after typed text', (
    tester,
  ) async {
    for (final typed in ['150', '20']) {
      final r = recorder(seed());
      await tester.pumpWidget(const SizedBox());
      await show(tester, bodyWeightOf(r));
      final newest = r.state.weighIns().last;
      await tester.tap(find.byKey(ValueKey('weighIn/${newest.id}')));
      await tester.pumpAndSettle();
      await tester.tap(field('Weight in pounds'));
      await tester.pump(const Duration(milliseconds: 400));
      await type(tester, 'Weight in pounds', typed);
      String box() =>
          tester.widget<NumberField>(field('Weight in pounds')).value;
      expect(box(), typed);
      await tester.tapAt(
        tester.getCenter(find.byType(StepSlider)) + const Offset(60, 0),
      );
      await tester.pumpAndSettle();
      expect(box(), isNot(typed));
      expect(find.text('Save ${box()} lb'), findsOneWidget);
    }
  });

  testWidgets('a weigh-in turns by its own step and saves what it shows', (
    tester,
  ) async {
    final r = recorder(seed());
    await show(tester, bodyWeightOf(r));
    final before = r.state;
    final newest = before.weighIns().last;
    await tester.tap(find.byKey(ValueKey('weighIn/${newest.id}')));
    await tester.pumpAndSettle();
    final wheel = tester.widget<NumberField>(field('Weight in pounds')).wheel;
    await turn(tester, 'Weight in pounds', 3);
    final lb = (newest.lb * 10 + 3 * wheel.step * 10).round() / 10;
    await tester.tap(find.text('Save ${lbTenths(lb)}'));
    await tester.pumpAndSettle();
    expect(
      r.lines(),
      asLines(Commands.logBodyWeight(before, newest.id, newest.at, lb), now),
    );
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('body-weight.edit-delete: swipe, then Undo, same history', (
    tester,
  ) async {
    final s = seed();
    final r = recorder(s);
    final was = history(s, r);
    await show(tester, bodyWeightOf(r));
    expect(find.text('Weigh-ins'), findsOneWidget);
    final before = r.state;
    final newest = before.weighIns().last;
    await swipe(tester, find.byKey(ValueKey('weighIn/${newest.id}')));
    expect(find.text('Delete this weigh-in?'), findsOneWidget);
    await tester.tap(find.text('Delete weigh-in'));
    await tester.pumpAndSettle();
    expect(
      r.lines(),
      asLines(Commands.delete(before, WeighInDeletion(newest.id)), now),
    );
    expect(find.text('Deleted weigh-in'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(history(s, r), was);
  });

  testWidgets('body-weight.edit-delete: a tap edits, and Delete undoes', (
    tester,
  ) async {
    final s = seed();
    final r = recorder(s);
    final was = history(s, r);
    await show(tester, bodyWeightOf(r));
    final before = r.state;
    final newest = before.weighIns().last;
    await tester.tap(find.byKey(ValueKey('weighIn/${newest.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit weigh-in'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Delete weigh-in'));
    await tester.pumpAndSettle();
    expect(
      r.lines(),
      asLines(Commands.clearBodyWeight(before, newest.id), now),
    );
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(history(s, r), was);
  });

  testWidgets('lift.hold-progress and lift.hold-legacy: a plank logged as '
      'reps reads as seconds, and its longest hold leads', (tester) async {
    final d = now.date.minusDays(3);
    SetLogged plank(String id, int i, {int? seconds}) => SetLogged(
      sessionId: id,
      exercise: 'plank',
      tier: 't3',
      stage: '3x30',
      setIndex: i,
      targetReps: 30,
      actualReps: seconds == null ? 50 + i : 0,
      targetWeight: 0,
      weight: 0,
      amrap: false,
      seconds: seconds,
    );
    final day = Programs.of(Programs.gzclp).days.first.id;
    final s = [
      ...seed(),
      (
        at(d, 6),
        SessionStart(sessionId: 'old', program: Programs.gzclp, day: day),
      ),
      (at(d, 6, 1), plank('old', 1)),
      (at(d, 6, 3), plank('old', 2)),
      (
        at(d, 6, 10),
        SessionEnd(
          sessionId: 'old',
          program: Programs.gzclp,
          day: day,
          startedAt: at(d, 6).format(),
          durationSec: 600,
        ),
      ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    await show(tester, liftOf(recorder(s), 'plank'));
    await tester.scrollUntilVisible(
      find.text('longest hold last workout'),
      300,
    );
    expect(find.text('52\u00a0s'), findsWidgets);
    expect(find.text('51\u00a0s'), findsOneWidget);
    expect(find.text('longest hold last workout'), findsOneWidget);
    expect(find.text('Per body weight'), findsNothing);
  });
}
