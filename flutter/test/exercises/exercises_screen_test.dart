import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/body_weight_screen.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/library.dart' show FigureRow, FilterRow;
import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/exercises/lift_screen.dart';
import 'package:repsilon/history/charts.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/workout/pickers.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/icons.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/ui/muscle_map.dart';

import '../history/fixtures.dart';
import '../looks.dart';

final opened = <String>[];
var bodyWeights = 0;
var backs = 0;

Future<void> show(WidgetTester tester, Widget screen) async {
  surface(tester, 360, 2400);
  await tester.pumpWidget(app(screen));
  await tester.pumpAndSettle();
}

Widget exercisesOf(
  Recorder r, {
  bool mapOpen = false,
  ValueChanged<bool>? onMapOpen,
}) => Live(
  r,
  (s) => ExercisesScreen(
    state: s,
    now: () => now,
    onOpen: opened.add,
    onBodyWeight: () => bodyWeights++,
    onStrength: () {},
    mapOpen: mapOpen,
    onMapOpen: onMapOpen,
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

  testWidgets('exercises.screen: lifts with their 1RM, then the rest', (
    tester,
  ) async {
    await show(tester, exercisesOf(recorder()));
    expect(find.text('Exercises'), findsOneWidget);
    expect(find.text('Lifts'), findsOneWidget);
    expect(find.text('Estimated 1RM'), findsOneWidget);
    expect(find.text('More exercises'), findsOneWidget);
    expect(find.textContaining('Best '), findsWidgets);
    await tester.tap(find.text('Squat').first);
    expect(opened, ['squat']);
  });

  testWidgets('his own lifts come first: the ones logged, then the rest of '
      'the program, above the map and every other exercise', (tester) async {
    final r = recorder([
      for (final e in seed())
        if (e.$2 case SetLogged(exercise: 'deadlift')) ...[] else e,
    ]);
    final logged = {for (final l in r.state.exerciseLogs()) l.id};
    final planned = {
      for (final d in r.state.program.days)
        for (final s in r.state.slots(r.state.program, d)) s.ex,
    }.difference(logged);
    expect(planned, {'deadlift'});
    await show(tester, exercisesOf(r));
    List<String> rows(String group) => [
      for (final s in tester.widgetList<GroupSlice>(
        find.byWidgetPredicate(
          (w) =>
              w is GroupSlice &&
              '${(w.key! as ValueKey).value}'.startsWith(group),
        ),
      ))
        (s.key! as ValueKey<String>).value.split('/').last,
    ];
    expect(rows('own/'), [
      for (final l in r.state.exerciseLogs()) l.id,
      ...planned,
    ]);
    expect(
      rows('move/').toSet().intersection({...logged, ...planned}),
      isEmpty,
    );
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Lifts'), lessThan(top('Muscles worked')));
    expect(top('Muscles worked'), lessThan(top('Body weight')));
    expect(top('Strength'), lessThan(top('More exercises')));

    await show(tester, exercisesOf(empty()));
    expect(rows('own/'), isEmpty);
    expect(find.text('Lifts'), findsNothing);
  });

  testWidgets('the muscle map is folded and not built until one tap opens it, '
      'and says how it was left', (tester) async {
    final semantics = tester.ensureSemantics();
    final left = <bool>[];
    await show(tester, exercisesOf(recorder(), onMapOpen: left.add));
    expect(find.byType(MuscleMap), findsNothing);
    final row = find.bySemanticsLabel('Muscles worked');
    expect(
      tester.getSemantics(row),
      isSemantics(
        isButton: true,
        hasTapAction: true,
        hasExpandedState: true,
        isExpanded: false,
      ),
    );
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(MuscleMap).hitTestable(), findsOneWidget);
    expect(
      tester.getSemantics(row),
      isSemantics(hasExpandedState: true, isExpanded: true),
    );
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(MuscleMap).hitTestable(), findsNothing);
    expect(left, [true, false]);
    semantics.dispose();

    final prefs = Prefs(MemoryStore());
    expect(prefs.muscleMapOpen, isFalse);
    prefs.muscleMapOpen = true;
    expect(prefs.muscleMapOpen, isTrue);
  });

  testWidgets('exercises.pinned-find: the search field and pills stay at the '
      'top on the page color once scrolled', (tester) async {
    await show(tester, exercisesOf(recorder()));
    surface(tester, 360, 640);
    await tester.pumpAndSettle();
    final field = find.byType(SearchField);
    final top = tester.getTopLeft(field).dy;
    await tester.drag(find.text('Squat'), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(find.text('Lifts').hitTestable(), findsNothing);
    expect(tester.getTopLeft(field).dy, lessThan(top));
    expect(tester.getTopLeft(field).dy, 0);
    expect(field.hitTestable(), findsOneWidget);
    expect(find.text('All muscles').hitTestable(), findsOneWidget);
    final band = tester.widget<ColoredBox>(
      find.ancestor(of: field, matching: find.byType(ColoredBox)).first,
    );
    expect(band.color, darkLook.bg);
  });

  testWidgets('exercises.body-weight-row and exercises.strength-row', (
    tester,
  ) async {
    final r = recorder();
    await show(tester, exercisesOf(r));
    final avg = sevenDayAverage(r.state.dailyBodyWeight()).values.last;
    expect(find.text('7-day average ${avg.toStringAsFixed(1)} lb'), findsOne);
    expect(
      find.textContaining(RegExp(r'^Total \d+ lb among lifters like you$')),
      findsOneWidget,
    );
    expect(find.textContaining(RegExp(r'^\d+(st|nd|rd|th)$')), findsOneWidget);
    await tester.tap(find.text('Body weight'));
    expect(bodyWeights, 1);
  });

  testWidgets('exercises.search: forgiving, and no match hides the rest', (
    tester,
  ) async {
    await show(tester, exercisesOf(recorder()));
    final field = find.byType(EditableText);
    await tester.enterText(field, 'PULL UPS');
    await tester.pumpAndSettle();
    expect(find.text('Pull-up'), findsOneWidget);
    expect(find.text('Body weight'), findsNothing);
    await tester.enterText(field, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No exercises match “zzz”'), findsOneWidget);
    expect(
      find.text('Check the spelling, or try part of the name.'),
      findsNothing,
    );
  });

  testWidgets('Polish 20: a search lists the exact name first, then names '
      'that start with it, under a header that fits what is above it', (
    tester,
  ) async {
    await show(tester, exercisesOf(recorder()));
    final field = find.byType(EditableText);
    await tester.enterText(field, 'pull');
    await tester.pumpAndSettle();
    List<String> rest() => [
      for (final slice in tester.widgetList<GroupSlice>(
        find.byWidgetPredicate(
          (w) =>
              w is GroupSlice &&
              (w.key! as ValueKey<String>).value.startsWith('move/'),
        ),
      ))
        (slice.child as FigureRow).name,
    ];
    final names = rest();
    expect(names.first, 'Pull-up');
    expect(names, containsAll(['Archer pull-up', 'Assisted pull-up']));
    expect(find.text('Lifts'), findsOneWidget);
    expect(find.text('More exercises'), findsOneWidget);
    await tester.enterText(field, 'archer');
    await tester.pumpAndSettle();
    expect(find.text('Lifts'), findsNothing);
    expect(find.text('More exercises'), findsNothing);
    expect(find.text('Exercises'), findsNWidgets(2));
    await tester.enterText(field, 'Face pull');
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<FigureRow>(find.byType(FigureRow)).first.name,
      'Face pull',
    );
  });

  testWidgets('exercises.filters and exercises.no-match', (tester) async {
    await show(tester, exercisesOf(recorder()));
    await tester.tap(find.text('All muscles'));
    await tester.pumpAndSettle();
    expect(find.text('Muscle'), findsWidgets);
    await tester.tap(find.text('Chest').last);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Muscle: Chest'), findsOneWidget);
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('Squat'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'zzz');
    await tester.pumpAndSettle();
    expect(
      find.text('Clear the filters to search every exercise.'),
      findsNothing,
    );
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('All muscles'), findsOneWidget);
  });

  testWidgets('W9-G: the Type sheet leads each type with its glyph in place '
      'of the sentence, which TalkBack hears as the hint', (tester) async {
    await show(tester, exercisesOf(recorder()));
    await tester.tap(find.text('All types'));
    await tester.pumpAndSettle();
    expect(find.textContaining('holds you time'), findsNothing);
    for (final (label, glyph, hint) in [
      ('Isometric', Glyph.hold, 'Holds you time, like a plank'),
      ('Dynamic', Glyph.repeat, 'Moves you count in reps'),
    ]) {
      final row = find.ancestor(
        of: find.text(label).last,
        matching: find.byType(GroupRow),
      );
      expect(row, findsOneWidget, reason: label);
      expect(tester.widget<GroupRow>(row).glyph, glyph, reason: label);
      expect(tester.getSemantics(row).hint, hint, reason: label);
    }
  });

  testWidgets('the type filter keeps the isometric holds or the dynamic '
      'moves, with search and the other filters', (tester) async {
    await show(tester, exercisesOf(recorder()));
    await tester.tap(find.text('All types'));
    await tester.pumpAndSettle();
    expect(find.text('Type'), findsWidgets);
    await tester.tap(find.text('Isometric').last);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Type: Isometric'), findsOneWidget);
    expect(find.text('Plank'), findsOneWidget);
    expect(find.text('Dead hang'), findsOneWidget);
    expect(find.text('Squat'), findsNothing);
    expect(find.text('Pull-up'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'hang');
    await tester.pumpAndSettle();
    expect(find.text('Dead hang'), findsOneWidget);
    expect(find.text('Flexed-arm hang'), findsOneWidget);
    expect(find.text('Hanging leg raise'), findsNothing);
    expect(find.text('Plank'), findsNothing);
    await tester.tap(find.text('Isometric'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dynamic').last);
    await tester.pumpAndSettle();
    expect(find.text('Hanging leg raise'), findsOneWidget);
    expect(find.text('Dead hang'), findsNothing);
    await tester.enterText(find.byType(EditableText), '');
    await tester.ensureVisible(find.text('All equipment'));
    await tester.tap(find.text('All equipment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bodyweight').last);
    await tester.pumpAndSettle();
    expect(find.text('Push-up'), findsOneWidget);
    expect(find.text('Plank'), findsNothing);
    expect(find.text('Squat'), findsNothing);
  });

  testWidgets('at 320 dp and 200% text the filters sit in one row that '
      'scrolls sideways, those set first with Clear after them, and the row '
      'goes back to its start when a filter changes', (tester) async {
    ExercisesFind.filter = const LibraryFilter(type: MoveType.hold);
    surface(tester, 320, 2400);
    await tester.pumpWidget(app(exercisesOf(recorder()), width: 320, scale: 2));
    await tester.pumpAndSettle();
    final row = [
      for (final t in ['Isometric', 'Clear', 'All muscles', 'All equipment'])
        tester.getCenter(find.text(t)),
    ];
    expect({for (final c in row) c.dy}, hasLength(1));
    expect([for (final c in row) c.dx], [...row.map((c) => c.dx)]..sort());
    expect(tester.getRect(find.text('Isometric')).right, lessThan(320));
    final pills = find.descendant(
      of: find.byType(FilterRow),
      matching: find.byType(Scrollable),
    );
    ScrollPosition at() => tester.state<ScrollableState>(pills).position;
    expect(at().maxScrollExtent, greaterThan(0));
    await tester.drag(pills, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(at().pixels, greaterThan(0));
    await tester.tap(find.text('All muscles'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chest').last);
    await tester.pumpAndSettle();
    expect(at().pixels, 0);
    final chest = tester.getRect(find.text('Chest'));
    expect(chest.left, lessThan(tester.getRect(find.text('Isometric')).left));
    expect(chest.left, greaterThanOrEqualTo(0));
  });

  testWidgets('exercises.row: a body-weight hold shows its best hold with '
      'no 0 lb', (tester) async {
    final r = recorder();
    r.apply(Commands.quickLog(r.state, 'Side plank', 1, 30, 0, now, right: 25));
    await show(tester, exercisesOf(r));
    expect(find.textContaining(RegExp('Best 0 lb')), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Text &&
            w.data?.replaceAll(RegExp(r'\s'), ' ') ==
                'Best 30 s L, 25 s R, Mar 14',
      ),
      findsOneWidget,
    );
  });

  testWidgets('W7: the filters and Clear are solid chips with the small '
      'radius, the same FilterChip as Stretching\'s, never pills', (
    tester,
  ) async {
    ExercisesFind.filter = const LibraryFilter(type: MoveType.hold);
    await show(tester, exercisesOf(recorder()));
    final chips = find.descendant(
      of: find.byType(FilterRow),
      matching: find.byType(FilterChip),
    );
    expect(chips, findsNWidgets(4));
    final shapes = tester
        .widgetList<Pressable>(
          find.descendant(of: chips, matching: find.byType(Pressable)),
        )
        .map((p) => p.shape);
    expect(shapes, hasLength(4));
    for (final s in shapes) {
      expect(s, isA<RoundedRectangleBorder>());
      expect(
        (s as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(Radii.md),
      );
    }
    ExercisesFind.filter = const LibraryFilter();
  });

  testWidgets('what was searched and filtered is there again when the tab '
      'opens again', (tester) async {
    await show(tester, exercisesOf(recorder()));
    await tester.tap(find.text('All types'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Isometric').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'plank');
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(const SizedBox()));
    await show(tester, exercisesOf(recorder()));
    expect(find.bySemanticsLabel('Type: Isometric'), findsOneWidget);
    expect(find.text('plank'), findsOneWidget);
    expect(find.text('Plank'), findsOneWidget);
    expect(find.text('Side plank'), findsOneWidget);
    expect(find.text('Body weight'), findsNothing);
  });

  testWidgets('exercises.log-weight: neither the Exercises tab nor Body '
      'weight shows Log weight, which the + button has', (tester) async {
    await show(tester, exercisesOf(recorder(seed())));
    expect(find.text('Log weight'), findsNothing);
    await show(tester, bodyWeightOf(recorder(seed())));
    expect(find.text('Log weight'), findsNothing);
    await show(tester, bodyWeightOf(empty()));
    expect(
      find.text(
        'Log your first weigh-in with the + in the tab bar to see your trend.',
      ),
      findsNothing,
    );
  });

  testWidgets('lift.screen and lift.weight-view', (tester) async {
    await show(tester, liftOf(recorder(), 'squat'));
    expect(find.text('Squat'), findsOneWidget);
    expect(find.text('How to'), findsOneWidget);
    expect(find.text('Progress'), findsOneWidget);
    expect(
      find.textContaining(
        RegExp(r'^estimated 1RM from \d+ lb × \d+, up \d+ lb since '),
      ),
      findsOne,
    );
    expect(find.text('Record a max'), findsOneWidget);
    expect(find.textContaining('Last workout · '), findsOneWidget);
  });

  testWidgets('lift.relative-view and lift.percentile-view', (tester) async {
    await show(tester, liftOf(recorder(), 'squat'));
    await tapSegment(tester, 'Per body weight');
    expect(find.textContaining(RegExp(r'^\d\.\d\d×$')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Estimated 1RM \d+ lb at ')), findsOne);
    await tapSegment(tester, 'Percentile');
    expect(
      find.textContaining(RegExp(r'^\d+(st|nd|rd|th) percentile$')),
      findsOne,
    );
    expect(find.text('No body weight yet'), findsNothing);
  });

  testWidgets('lift.relative-view and lift.percentile-view with no weigh-in: '
      'the empty states say No body weight yet, with no Log weight', (
    tester,
  ) async {
    await show(tester, liftOf(unweighed(), 'squat'));
    await tapSegment(tester, 'Per body weight');
    expect(find.text('No body weight yet').hitTestable(), findsOneWidget);
    expect(
      find.text(
        'Log your body weight with the + in the tab bar to see this lift per body '
        'weight.',
      ),
      findsNothing,
    );
    expect(find.text('Log weight'), findsNothing);
    await tapSegment(tester, 'Percentile');
    expect(find.text('No body weight yet').hitTestable(), findsOneWidget);
    expect(
      find.text(
        'Log your body weight with the + in the tab bar to see percentiles.',
      ),
      findsNothing,
    );
    expect(find.text('Log weight'), findsNothing);
  });

  testWidgets('Polish 21: How to sits in a card under a header at the same '
      'inset as Learn in this order', (tester) async {
    await show(tester, liftOf(recorder(), 'push_up'));
    final how = tester.getRect(find.text('How to'));
    expect(how.left, tester.getRect(find.text('Learn in this order')).left);
    final step = find.bySemanticsLabel(RegExp('^Step 1 of'));
    expect(
      find.ancestor(of: step, matching: find.byType(Group)),
      findsOneWidget,
    );
    expect(tester.getRect(step).left, how.left);
  });

  testWidgets('lift.ladder: the step is named, another turns the page into '
      'its own', (tester) async {
    await show(tester, liftOf(recorder(), 'push_up'));
    expect(find.text('Learn in this order'), findsOneWidget);
    expect(find.text('This one'), findsOneWidget);
    expect(find.text('Master first'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    await tester.tap(find.text('Diamond push-up').hitTestable().last);
    await tester.pumpAndSettle();
    expect(find.text('Master first'), findsOneWidget);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Master first'),
          matching: find.byType(GroupRow),
        ),
        matching: find.text('Push-up'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('lift.add-to-split with no split', (tester) async {
    await show(tester, liftOf(recorder(), 'squat'));
    await tester.tap(find.text('Add to program'));
    await tester.pumpAndSettle();
    expect(find.text('No programs yet'), findsOneWidget);
  });

  testWidgets('lift.quick-log opens on this exercise', (tester) async {
    await show(tester, liftOf(recorder(), 'squat'));
    await tester.tap(find.text('Quick log'));
    await tester.pumpAndSettle();
    final sheet = tester.widget<QuickLogSheet>(find.byType(QuickLogSheet));
    expect(sheet.exercise, 'squat');
    expect(sheet.single, isFalse);
  });

  testWidgets('lift.record-max opens a quick log of one single', (
    tester,
  ) async {
    await show(tester, liftOf(recorder(), 'squat'));
    await tester.tap(find.text('Record a max'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<QuickLogSheet>(find.byType(QuickLogSheet)).single,
      isTrue,
    );
  });

  testWidgets('body-weight.empty', (tester) async {
    await show(tester, bodyWeightOf(empty()));
    expect(find.text('No weigh-ins yet'), findsOneWidget);
    expect(
      find.text(
        'Log your first weigh-in with the + in the tab bar to see your trend.',
      ),
      findsNothing,
    );
  });

  testWidgets('charts.pick and charts.readout: a tap pins the nearest point '
      'and reads it, a second tap clears it, a drag scrubs then clears', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, bodyWeightOf(recorder()));
    final chart = find.byType(ChartPick).first;
    final pick = tester.widget<ChartPick>(chart);
    final box = tester.getRect(chart);
    SemanticsNode node() => tester.getSemantics(
      find.descendant(of: chart, matching: find.byType(GestureDetector)).first,
    );
    final last = pick.xAt(pick.count - 1, box.width);
    await tester.tapAt(Offset(box.left + last, box.center.dy));
    await tester.pump();
    expect(node().value, pick.read(pick.count - 1));
    await tester.tapAt(Offset(box.left + last, box.center.dy));
    await tester.pump();
    expect(node().value, isEmpty);

    final first = pick.xAt(0, box.width);
    final g = await tester.startGesture(
      Offset(box.left + first, box.center.dy),
    );
    await g.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(node().value, isNotEmpty);
    await g.moveTo(Offset(box.left + last, box.center.dy));
    await tester.pump();
    expect(node().value, pick.read(pick.count - 1));
    await g.up();
    await tester.pump();
    expect(node().value, isEmpty);
    semantics.dispose();
  });
}
