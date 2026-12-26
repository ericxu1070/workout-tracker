import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/exercises/library.dart';
import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/home/train_at_home.dart';
import 'package:repsilon/log/builtins.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/settings_ui/day_planner.dart';
import 'package:repsilon/settings_ui/program_builder.dart';
import 'package:repsilon/settings_ui/rows.dart';
import 'package:repsilon/settings_ui/settings_nav.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/muscle_map.dart';

import 'harness.dart';

Finder text(String s) => find.text(s, findRichText: true);

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Back').first, warnIfMissed: false);
  await settle(tester);
}

Future<void> next(WidgetTester tester) => tapText(tester, 'Next');

/// Taps the muscle button [label] on a workout's muscles screen.
Future<void> chip(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(FilterChip, label));
  await settle(tester);
}

Future<List<String?>> builder(
  WidgetTester tester,
  Host host,
  Future<String?> Function(BuildContext, SettingsNav) go,
) async {
  final done = <String?>[];
  await open(tester, host, (c, nav) async {
    done.add(await go(c, nav));
  }, height: 2400);
  return done;
}

/// Types [typed] into [field] as a keyboard does: over its selection, or at
/// the cursor.
Future<void> typeIn(WidgetTester tester, Finder field, String typed) async {
  await tester.ensureVisible(field);
  await tester.tap(field);
  await tester.pump();
  final v = tester.testTextInput.editingState!;
  final text = v['text'] as String;
  final a = v['selectionBase'] as int, b = v['selectionExtent'] as int;
  final (from, to) = a <= b ? (a, b) : (b, a);
  tester.testTextInput.updateEditingValue(
    TextEditingValue(
      text: text.replaceRange(from, to, typed),
      selection: TextSelection.collapsed(offset: from + typed.length),
    ),
  );
  await tester.pump();
}

String fieldText(WidgetTester tester, [Finder? f]) => tester
    .widget<EditableText>(f ?? find.byType(EditableText).last)
    .controller
    .text;

bool saveOn(WidgetTester tester) => tester
    .widget<PillButton>(find.widgetWithText(PillButton, 'Save program'))
    .enabled;

/// Taps Next until the review shows, and gives how many screens it took.
Future<int> toReview(WidgetTester tester) async {
  var n = 0;
  while (text('Your program').evaluate().isEmpty) {
    await next(tester);
    n++;
  }
  return n;
}

List<String> shown(WidgetTester tester) => [
  for (final r in tester.widgetList<FigureRow>(find.byType(FigureRow))) r.id,
];

bool trains(String id, BodyPart part) =>
    (const Builtins().targets(id)?.primary ?? const <Muscle>[]).any(
      part.muscles.contains,
    );

/// Where on screen a tap lands well inside [m] on the map, front or rear:
/// in its largest region, away from its edges.
Offset mapPoint(WidgetTester tester, Muscle m, {bool female = false}) {
  final g = female ? 'f' : 'm';
  final views = [bodyViews['${g}f']!, bodyViews['${g}b']!];
  final map = find.byType(MuscleMap);
  final size = tester.getSize(map);
  final origin = tester.getTopLeft(map);
  final regions =
      [
        for (final (i, v) in views.indexed)
          for (final (part, path) in v.parts)
            if (part == m) (i, v, path.getBounds()),
      ]..sort(
        (a, b) =>
            (b.$3.width * b.$3.height).compareTo(a.$3.width * a.$3.height),
      );
  for (final (i, v, b) in regions) {
    final f = fitView(v, i, size);
    bool inside(Offset at) => muscleAt(v, at, 0) == m;
    for (var y = 0.5; y < 0.95; y += 0.05) {
      for (final x in [0.5, 0.4, 0.6, 0.3, 0.7, 0.2, 0.8]) {
        for (final at in [
          Offset(b.left + b.width * x, b.top + b.height * y),
          Offset(b.left + b.width * x, b.top + b.height * (1 - y)),
        ]) {
          final d = 1.5 / f.s;
          if ([
            at,
            ...[
              for (final o in [
                Offset(d, 0),
                Offset(-d, 0),
                Offset(0, d),
                Offset(0, -d),
              ])
                at + o,
            ],
          ].every(inside)) {
            return origin + f.at + (at - v.box.topLeft) * f.s;
          }
        }
      }
    }
  }
  throw StateError('no point inside $m');
}

void main() {
  plannerTruth();
  testWidgets('the program name starts empty under a grey My program, so '
      'typing gives just the name, and Save waits for one', (tester) async {
    final host = Host(build: fixture(split: false));
    await builder(tester, host, (c, nav) => nav.buildProgram(c));
    await toReview(tester);
    expect(fieldText(tester), '');
    expect(text('My program'), findsOneWidget);
    expect(saveOn(tester), isFalse);
    await typeIn(tester, find.byType(EditableText).last, 'Strong');
    expect(fieldText(tester), 'Strong');
    expect(saveOn(tester), isTrue);
  });

  testWidgets('renaming a saved program selects its whole name, so typing '
      'replaces it', (tester) async {
    final host = Host(build: fixture(split: false));
    await saved(host);
    final id = host.model.state.programId;
    await open(tester, host, (c, nav) => nav.editProgram(c, id), height: 2400);
    await typeIn(tester, find.byType(EditableText).last, 'Strong');
    expect(fieldText(tester), 'Strong');
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    expect(host.model.state.program.name, 'Strong');

    await open(tester, host, (c, nav) => nav.split(c, id), height: 2400);
    await tapText(tester, 'Name');
    await typeIn(tester, find.byType(EditableText).last, 'Lean');
    expect(fieldText(tester), 'Lean');
  });

  testWidgets('from scratch Next works on every screen, and the saved '
      'program has three full body workouts of suggested exercises, no '
      'weekdays, and is in use', (tester) async {
    final host = Host(build: fixture(split: false));
    final done = await builder(tester, host, (c, nav) => nav.buildProgram(c));
    expect(text('Where do you train?'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 1 of 23'), findsOneWidget);
    expect(await toReview(tester), 22);
    expect(find.bySemanticsLabel('Step 23 of 23'), findsOneWidget);
    await typeIn(tester, find.byType(EditableText).last, 'Strong');
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);

    final p = host.model.state.program;
    expect(done, [p.id]);
    expect(p.name, 'Strong');
    expect(p.weekdays, isNull);
    expect(p.days.map((d) => d.title), [
      'Full body A',
      'Full body B',
      'Full body C',
    ]);
    expect(p.days.map((d) => d.slots.map((s) => s.ex)), [
      ['bench', 'barbell_row', 'ohp', 'squat', 'romanian_deadlift'],
      [
        'incline_db_press',
        'lat_pulldown',
        'lateral_raise',
        'leg_press',
        'leg_curl',
      ],
      ['bench', 'barbell_row', 'ohp', 'squat', 'romanian_deadlift'],
    ]);
    final define = host.written().firstWhere(
      (l) => l.contains('"program_define"'),
    );
    expect(define, isNot(contains('weekdays')));
  });

  testWidgets('Back goes one screen at a time, and from the first leaves '
      'without writing', (tester) async {
    final host = Host(build: fixture(split: false));
    final done = await builder(tester, host, (c, nav) => nav.buildProgram(c));
    await tapText(tester, 'Home');
    final titles = <String>[];
    String title() =>
        tester.widgetList<PageTitle>(find.byType(PageTitle)).last.text;
    while (text('Your program').evaluate().isEmpty) {
      titles.add(title());
      await next(tester);
    }
    expect(titles.take(5), [
      'Where do you train?',
      'What do you have at home?',
      'What equipment can you use?',
      'What do you want to train with?',
      'How many workouts a week?',
    ]);
    for (final t in titles.reversed) {
      await back(tester);
      expect(title(), t);
    }
    await back(tester);
    expect(text('Discard this program?'), findsOneWidget);
    await tapText(tester, 'Discard');
    expect(text('Where do you train?'), findsNothing);
    expect(done, [null]);
    expect(host.written(), isEmpty);
  });

  test('each place prefills its equipment and focus', () {
    expect(Place.gym.gear, Equipment.values);
    expect(Place.bodyweight.gear, [Equipment.bodyweight]);
    expect(Place.light.gear, [
      Equipment.dumbbell,
      Equipment.bodyweight,
      Equipment.other,
    ]);
    expect(Place.homeGym.gear, [
      Equipment.barbell,
      Equipment.dumbbell,
      Equipment.bodyweight,
      Equipment.other,
    ]);
    expect(Place.values.map((p) => p.focus), [
      TrainWith.weights,
      TrainWith.bodyweight,
      TrainWith.mix,
      TrainWith.weights,
    ]);
  });

  test('bodyweight only never offers an exercise that needs equipment, for '
      'any muscle or focus', () {
    final state = Host().model.state;
    for (final part in BodyPart.values) {
      for (final focus in TrainWith.values) {
        for (final id in offeredFor(
          state,
          part,
          gear: {...Place.bodyweight.gear},
          focus: focus,
          home: true,
        )) {
          expect(
            const Builtins().gear(id) == Equipment.bodyweight ||
                id == homeGearException,
            isTrue,
            reason: id,
          );
          expect(id, isNot(startsWith('weighted_')));
          expect(id, isNot(startsWith('assisted_')));
          expect(needsApparatus, isNot(contains(id)));
          expect(trains(id, part), isTrue, reason: '$id for $part');
        }
      }
    }
  });

  test('a bar, rings or a wheel needs Other beside the body', () {
    final state = Host().model.state;
    for (final id in needsApparatus) {
      expect(state.moves[id], isNotNull, reason: id);
      expect(fitsGear(state.builtins, id, {Equipment.bodyweight}), isFalse);
      expect(
        fitsGear(state.builtins, id, {Equipment.bodyweight, Equipment.other}),
        isTrue,
        reason: id,
      );
    }
    expect(
      fitsGear(state.builtins, 'weighted_pull_up', {
        Equipment.bodyweight,
        Equipment.dumbbell,
      }),
      isFalse,
    );
    expect(
      fitsGear(state.builtins, 'weighted_pull_up', {
        Equipment.bodyweight,
        Equipment.dumbbell,
        Equipment.other,
      }),
      isTrue,
    );
    expect(fitsGear(state.builtins, 'push_up', {Equipment.bodyweight}), isTrue);
  });

  test('the gym offers every exercise that trains the muscle, and every '
      'exercise under some muscle', () {
    final state = Host().model.state;
    final all = libraryMoves(state, const {}).map((m) => m.id);
    final offered = <String>{};
    for (final part in BodyPart.values) {
      for (final focus in TrainWith.values) {
        final got = offeredFor(
          state,
          part,
          gear: {...Place.gym.gear},
          focus: focus,
        );
        expect(got.toSet(), {
          for (final id in all)
            if (trains(id, part)) id,
        }, reason: '$part');
        offered.addAll(got);
      }
    }
    expect(offered, {
      for (final id in all)
        if (const Builtins().targets(id) != null) id,
    });
  });

  test('focus orders and hides nothing', () {
    final state = Host().model.state;
    final gear = {...Place.gym.gear};
    List<String> chest(TrainWith f) =>
        offeredFor(state, BodyPart.chest, gear: gear, focus: f);
    expect(chest(TrainWith.weights).first, 'bench');
    expect(chest(TrainWith.bodyweight).first, 'push_up');
    expect(
      chest(TrainWith.weights).toSet(),
      chest(TrainWith.bodyweight).toSet(),
    );
  });

  test('suggested muscles follow the workouts a week, and a workout is '
      'named from its muscles', () {
    String names(int n) => suggestedParts(n).map(partsName).join(' / ');
    expect(names(1), 'Full body');
    expect(names(3), 'Full body / Full body / Full body');
    expect(names(4), 'Upper body / Lower body / Upper body / Lower body');
    expect(
      names(6),
      'Chest, shoulders and triceps / Back and biceps / Lower body / '
      'Chest, shoulders and triceps / Back and biceps / Lower body',
    );
    expect(partsName([BodyPart.chest, BodyPart.triceps]), 'Chest and triceps');
    expect(partsName([BodyPart.chest]), 'Chest');
  });

  testWidgets('every muscle tapped on the buttons or on the map offers only '
      'exercises for it', (tester) async {
    final host = Host(build: fixture(split: false));
    await builder(tester, host, (c, nav) => nav.buildProgram(c));
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    expect(text('Which muscles?'), findsOneWidget);
    for (final p in suggestedParts(3).first) {
      await chip(tester, p.label);
    }
    final female = host.model.prefs.bodyFemale;
    for (final part in BodyPart.values) {
      for (final byMap in [false, true]) {
        if (byMap) {
          final at = mapPoint(tester, part.muscles.first, female: female);
          await tester.tapAt(at);
          await settle(tester);
        } else {
          await chip(tester, part.label);
        }
        expect(
          tester
              .widget<FilterChip>(find.widgetWithText(FilterChip, part.label))
              .selected,
          isTrue,
          reason: '$part by map $byMap',
        );
        await next(tester);
        expect(
          text('Which ${part.label.toLowerCase()} exercises?'),
          findsOneWidget,
        );
        final ids = shown(tester);
        expect(ids, isNotEmpty);
        for (final id in ids) {
          expect(trains(id, part), isTrue, reason: '$id for $part');
        }
        await back(tester);
        await chip(tester, part.label);
      }
    }
  });

  test('every muscle of the map is in exactly one group', () {
    for (final m in Muscle.values) {
      expect(BodyPart.of(m).muscles, contains(m));
    }
  });

  testWidgets('Home, Bodyweight only offers only bodyweight exercises on '
      'screen, suggests Train at home\'s, and names a picked pair', (
    tester,
  ) async {
    final host = Host(build: fixture(split: false));
    await builder(tester, host, (c, nav) => nav.buildProgram(c));
    await tapText(tester, 'Home');
    await next(tester);
    expect(text('Bodyweight only'), findsOneWidget);
    await next(tester);
    expect(
      [
        for (final r in tester.widgetList<CheckRow>(find.byType(CheckRow)))
          if (r.on) r.text,
      ],
      ['Bodyweight'],
    );
    await next(tester);
    await next(tester);
    await tapText(tester, '1');
    await next(tester);
    for (final p in suggestedParts(1).first) {
      await chip(tester, p.label);
    }
    await chip(tester, 'Chest');
    await chip(tester, 'Triceps');
    expect(text('Chest and triceps'), findsNWidgets(2));
    await next(tester);
    final chest = shown(tester);
    expect(chest.first, 'push_up');
    for (final id in chest) {
      expect(const Builtins().gear(id), Equipment.bodyweight, reason: id);
    }
    await tapText(tester, 'Knee push-up');
    await next(tester);
    final triceps = shown(tester);
    expect(triceps, isNot(contains('push_up')));
    expect(triceps.first, 'diamond_push_up');
    await next(tester);
    await typeIn(tester, find.byType(EditableText).last, 'Home');
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    final day = host.model.state.program.days.single;
    expect(day.title, 'Chest and triceps');
    expect(day.slots.map((s) => s.ex), [
      'push_up',
      'diamond_push_up',
      'bench_dip',
    ]);
  });

  testWidgets('a workout renamed keeps its name, and an emptied name goes '
      'back to the muscles', (tester) async {
    final host = Host(build: fixture(split: false));
    await builder(tester, host, (c, nav) => nav.buildProgram(c));
    for (var i = 0; i < 3; i++) {
      await next(tester);
    }
    await tapText(tester, '1');
    await next(tester);
    final name = find.byType(EditableText).last;
    expect(fieldText(tester, name), '');
    expect(text('Full body'), findsNWidgets(2));
    await typeIn(tester, name, 'Monday');
    await toReview(tester);
    expect(text('Monday'), findsOneWidget);
    await tapText(tester, 'Monday');
    await typeIn(tester, find.byType(EditableText).last, 'Tue');
    expect(fieldText(tester), 'Tue');
    await tester.enterText(find.byType(EditableText).last, '');
    await tester.pump();
    while (text('Your program').evaluate().isEmpty) {
      await tapText(tester, text('Done').evaluate().isEmpty ? 'Next' : 'Done');
    }
    expect(text('Full body'), findsOneWidget);
  });

  testWidgets('the cross leaves at once before any choice, and after one '
      'asks first, then writes nothing', (tester) async {
    final host = Host(build: fixture(split: false));
    final done = await builder(tester, host, (c, nav) => nav.buildProgram(c));
    await tapLabel(tester, 'Leave without saving');
    expect(text('Where do you train?'), findsNothing);
    expect(done, [null]);

    final again = await builder(tester, host, (c, nav) => nav.buildProgram(c));
    await next(tester);
    await next(tester);
    await tapLabel(tester, 'Leave without saving');
    expect(text('Discard this program?'), findsOneWidget);
    await tapText(tester, 'Keep editing');
    expect(text('What do you want to train with?'), findsOneWidget);
    await tapLabel(tester, 'Leave without saving');
    await tapText(tester, 'Discard');
    expect(text('What do you want to train with?'), findsNothing);
    expect(again, [null]);
    expect(host.written(), isEmpty);
  });

  for (final still in const [
    FakeAccessibilityFeatures(reduceMotion: true),
    FakeAccessibilityFeatures(disableAnimations: true),
  ]) {
    testWidgets('the question before leaving stays open when animations go off '
        'or on under it: $still', (tester) async {
      final host = Host(build: fixture(split: false));
      final done = await builder(tester, host, (c, nav) => nav.buildProgram(c));
      await next(tester);
      await next(tester);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      for (final now in [still, const FakeAccessibilityFeatures()]) {
        await tapLabel(tester, 'Leave without saving');
        tester.platformDispatcher.accessibilityFeaturesTestValue = now;
        await settle(tester);
        expect(text('Discard this program?'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(text('Discard this program?'), findsNothing);
        expect(text('What do you want to train with?'), findsOneWidget);
      }
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(text('What equipment can you use?'), findsOneWidget);
      expect(done, isEmpty);
    });
  }

  testWidgets('system Back with a sheet open closes only the sheet', (
    tester,
  ) async {
    final host = Host(build: fixture(split: false));
    await saved(host);
    final id = host.model.state.programId;
    await open(tester, host, (c, nav) => nav.editProgram(c, id), height: 2400);
    await tapText(tester, 'Bench press');
    expect(text('Add reps, then weight'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(text('Add reps, then weight'), findsNothing);
    expect(text('Your program'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(text('Your program'), findsNothing);
  });

  testWidgets('a part opened from the review comes back to it, by Back or '
      'by Done', (tester) async {
    final host = Host(build: fixture(split: false));
    await saved(host);
    final id = host.model.state.programId;
    await open(tester, host, (c, nav) => nav.editProgram(c, id), height: 2400);
    await tapText(tester, 'Equipment');
    expect(text('What equipment can you use?'), findsOneWidget);
    await back(tester);
    expect(text('Your program'), findsOneWidget);
    await tapText(tester, 'Where you train');
    await tapText(tester, 'Home');
    await next(tester);
    expect(text('What do you have at home?'), findsOneWidget);
    await tapText(tester, 'Done');
    expect(text('Your program'), findsOneWidget);
    await tapText(tester, 'Workout A');
    expect(text('Which muscles?'), findsOneWidget);
    await next(tester);
    expect(text('Which chest exercises?'), findsOneWidget);
    await tapText(tester, 'Done');
    expect(text('Your program'), findsOneWidget);
  });

  testWidgets('a workout left empty is marked unsaved on the review, and '
      'the saved ones are lettered in order', (tester) async {
    final host = Host(build: fixture(split: false));
    await builder(tester, host, (c, nav) => nav.buildProgram(c));
    for (var i = 0; i < 4; i++) {
      await next(tester);
    }
    for (var w = 0; w < 3; w++) {
      await next(tester);
      for (final p in suggestedParts(3)[w]) {
        if (w == 1) {
          for (final id in shown(tester)) {
            final row = tester.widget<FigureRow>(
              find.byWidgetPredicate((x) => x is FigureRow && x.id == id),
            );
            if (row.picked == true) {
              await tester.tap(find.byWidget(row));
              await settle(tester);
            }
          }
        }
        expect(
          text('Which ${p.label.toLowerCase()} exercises?'),
          findsOneWidget,
        );
        await next(tester);
      }
    }
    expect(text('Your program'), findsOneWidget);
    expect(text('No exercises, so not saved'), findsOneWidget);
    await typeIn(tester, find.byType(EditableText).last, 'Two');
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    expect(host.model.state.program.days.map((d) => d.title), [
      'Full body A',
      'Full body B',
    ]);
  });

  testWidgets('a name shows its count against the limit as it nears it', (
    tester,
  ) async {
    final host = Host(build: fixture(split: false));
    await builder(tester, host, (c, nav) => nav.copyProgram(c, 'ppl'));
    await typeIn(tester, find.byType(EditableText).last, 'A' * 25);
    expect(find.textContaining('/40'), findsNothing);
    await typeIn(tester, find.byType(EditableText).last, 'B' * 30);
    expect(fieldText(tester), hasLength(40));
    expect(text('40/40'), findsOneWidget);
  });

  testWidgets('the keyboard lifts Save above it, and the sheet names its '
      'steppers', (tester) async {
    final host = Host(build: fixture(split: false));
    await builder(tester, host, (c, nav) => nav.copyProgram(c, 'ppl'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(tester.view.resetViewInsets);
    await settle(tester);
    final screen =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(
      tester.getBottomLeft(find.widgetWithText(PillButton, 'Save program')).dy,
      lessThanOrEqualTo(screen - 300),
    );
    tester.view.resetViewInsets();
    await settle(tester);
    await tapText(tester, 'Bench press');
    for (final l in ['Fewer sets', 'More sets', 'Fewer reps in week 1']) {
      expect(find.bySemanticsLabel(l), findsOneWidget, reason: l);
    }
  });

  test('a hold gains seconds and stays at its top, and an isolation lift '
      'starts at 8 to 10 reps', () {
    final state = Host().model.state;
    final plank = Commands.suggestedSlot(state, 'plank');
    expect(plank.plan, const RepsPlan(45, 0));
    expect(planText(plank.plan!, hold: true), 'Seconds up to 45');
    final curl = Commands.suggestedSlot(state, 'barbell_curl');
    expect((curl.wave!.sets, curl.wave!.reps.first), (3, 8));
    expect(curl.plan, isA<RepsPlan>());
    final squat = Commands.suggestedSlot(state, 'squat');
    expect((squat.wave!.reps.first, squat.plan), (5, const WeightPlan(0, 10)));
    (ChangeKind, PlanState)? step(int at) => Plans.advance(
      const RepsPlan(45, 0),
      (weight: 0, reps: at, week: 0),
      [45, 45, 45],
      sets: 3,
      bottom: 30,
      week: 0,
      delta: 0,
      repStep: 5,
    );
    expect(step(45), isNull);
    expect(step(40)?.$2.reps, 45);
  });

  testWidgets('a preset opens at the review on a copy that keeps its days '
      'and wave, and a double tap on Save writes once', (tester) async {
    final host = Host(build: fixture(split: false));
    await builder(tester, host, (c, nav) => nav.copyProgram(c, 'ppl'));
    expect(text('Your program'), findsOneWidget);
    expect(saveOn(tester), isFalse);
    await typeIn(tester, find.byType(EditableText).last, 'My push, pull, legs');
    final want = lines(
      Commands.saveProgram(
        host.model.state,
        Program(
          '',
          'My push, pull, legs',
          programDraft(host.model.state, 'ppl').days,
          'ppl',
        ),
        use: true,
      ),
    );
    final save = text('Save program');
    await tester.tap(save);
    await tester.pump();
    await tester.tap(save, warnIfMissed: false);
    await settle(tester);
    await guard(tester);
    await settle(tester);
    expect(host.written(), want);
    final p = host.model.state.program;
    expect(p.name, 'My push, pull, legs');
    expect(p.from, 'ppl');
    expect(p.weekdays, isNull);
    expect(
      p.days.map((d) => d.title),
      Programs.of('ppl').days.map((d) => d.title),
    );
    expect(p.days.expand((d) => d.slots).every((s) => s.plan == null), isTrue);
  });

  testWidgets('after Save the guide edits the program at its review, the '
      'weight stays, and the program deletes', (tester) async {
    final host = Host(build: fixture(split: false));
    await saved(host);
    final id = host.model.state.programId;
    final ex = host.model.state.exercisesOf(host.model.state.program.days[0]);
    await host.model.apply(
      Commands.startingWeight(host.model.state, ex.single, 120),
    );
    host.written();
    await open(tester, host, (c, nav) => nav.split(c, id), height: 2400);
    await tapText(tester, 'Edit with the guide');
    expect(text('Your program'), findsOneWidget);
    expect(fieldText(tester), 'Mine');
    await tapText(tester, 'Bench press');
    await tapText(tester, 'Add reps, then weight');
    await tapText(tester, 'Done');
    expect(text('3 × 5–7 · Reps to 7, then +5 lb'), findsOneWidget);
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    final written = host.written();
    expect(written, hasLength(1));
    expect(written.single, contains('"kind":"reps"'));
    expect(written.single, contains('"weekdays":[1]'));
    final state = host.model.state;
    expect(state.programId, id);
    final bench = state.exercisesOf(state.program.days[0]).single;
    expect(bench.plan, const RepsPlan(7, 5));
    expect(bench.weight, 120);

    expect(text('Mine'), findsWidgets);
    expect(text('Save program'), findsNothing);
    await tapText(tester, 'Edit');
    await tapText(tester, 'Delete program');
    await tapText(tester, 'Delete program');
    await guard(tester);
    await settle(tester);
    expect(host.model.state.customPrograms, isEmpty);
    expect(host.model.state.programId, 'gzclp');
  });

  testWidgets('a changed count of workouts drops the old weekdays, and a '
      'hold kept then set to add seconds adds no weight', (tester) async {
    final host = Host(build: fixture(split: false));
    await saved(host, ['plank']);
    final id = host.model.state.programId;
    host.written();
    await open(tester, host, (c, nav) => nav.editProgram(c, id), height: 2400);
    await tapText(tester, 'Plank');
    await tapText(tester, 'Keep the weight');
    await tapText(tester, 'Add reps, then weight');
    await tapText(tester, 'Done');
    expect(find.textContaining('Seconds up to 45'), findsOneWidget);
    await tapText(tester, 'Workouts a week');
    await tapText(tester, '2');
    while (text('Your program').evaluate().isEmpty) {
      await tapText(tester, text('Done').evaluate().isEmpty ? 'Next' : 'Done');
    }
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    expect(host.written().join(), isNot(contains('weekdays')));
    final plank = host.model.state.program.days.first.slots.single;
    expect(plank.ex, 'plank');
    expect((plank.plan as RepsPlan?)?.lb, 0);
  });

  test('a noob gets 3 or 4 machine or dumbbell exercises a workout and '
      'none of the preset\'s, a regular keeps the preset\'s, and only a '
      'hacker may leave a workout without muscles', () {
    final state = Host().model.state;
    final draft = programDraft(state, Programs.gzclp);
    final noob = DayPlanner(() => state, draft, level: DayLevel.noob);
    final regular = DayPlanner(() => state, draft);
    for (var i = 0; i < draft.days.length; i++) {
      final picked = noob.exercisesOf(i);
      expect(picked.length, inInclusiveRange(3, 4), reason: '$picked');
      for (final id in picked) {
        expect(
          state.builtins.gear(id),
          anyOf(Equipment.machine, Equipment.dumbbell),
          reason: id,
        );
      }
      expect(regular.exercisesOf(i), [
        for (final s in draft.days[i].slots) s.ex,
      ]);
    }
    const empty = Program('', '', [ProgramDay('a', 'A', [])]);
    const muscles = (day: 0, part: null);
    expect(DayPlanner(() => state, empty).ready(muscles), isFalse);
    expect(
      DayPlanner(() => state, empty, level: DayLevel.hacker).ready(muscles),
      isTrue,
    );
    expect(
      worksText(state.builtins, 'bench'),
      'Works chest, front delts, triceps',
    );
  });

  testWidgets('a workout\'s screens stand alone: a host walks them with its '
      'own Next and reads the workouts they make', (tester) async {
    final host = Host(build: fixture(split: false));
    final planner = DayPlanner(
      () => host.model.state,
      const Program('', '', []),
    )..count = 1;
    var at = 0;
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(720, 4800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        host,
        page: (_) => StatefulBuilder(
          builder: (context, set) => DayPage(
            planner,
            planner.screens[at],
            bottom: PillButton('Next', () => set(() => at++), primary: true),
          ),
        ),
      ),
    );
    expect(text('Which muscles?'), findsOneWidget);
    for (final p in suggestedParts(1).single) {
      await chip(tester, p.label);
    }
    await chip(tester, 'Chest');
    await next(tester);
    expect(text('Which chest exercises?'), findsOneWidget);
    expect(text('Works chest, front delts, triceps'), findsWidgets);
    bool bench() => planner.days.single.slots.any((s) => s.ex == 'bench');
    final had = bench();
    await tapText(tester, 'Bench press');
    expect(planner.days.single.title, 'Chest');
    expect(bench(), !had);
  });

  testWidgets('an edit saved unchanged writes nothing, and a removed '
      'exercise leaves its workout', (tester) async {
    final host = Host(build: fixture(split: false));
    await saved(host, ['bench', 'squat']);
    final id = host.model.state.programId;
    host.written();
    await open(tester, host, (c, nav) => nav.editProgram(c, id), height: 2400);
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    expect(host.written(), isEmpty);

    await open(tester, host, (c, nav) => nav.editProgram(c, id), height: 2400);
    await tapText(tester, 'Squat');
    await tapText(tester, 'Remove from workout');
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    expect(host.model.state.program.days.single.slots.map((s) => s.ex), [
      'bench',
    ]);
  });

  testWidgets('Your programs shows a built program with no line under it', (
    tester,
  ) async {
    final host = Host();
    await saved(host, ['bench'], false);
    await open(
      tester,
      host,
      (c, nav) => nav.page(c, SettingsPage.program),
      height: 2000,
    );
    expect(text('Mine'), findsOneWidget);
    expect(text('Your own progression'), findsNothing);
  });

  testWidgets('New program puts Start from scratch first, alone, above the '
      'presets', (tester) async {
    final host = Host(build: fixture(split: false));
    await open(
      tester,
      host,
      (c, nav) => nav.page(c, SettingsPage.program),
      height: 2000,
    );
    await tapText(tester, 'New program');
    expect(
      tester.getTopLeft(text('Start from scratch')).dy,
      lessThan(tester.getTopLeft(text('Upper, lower').last).dy),
    );
    expect(
      text('Choose your days, exercises and how each one progresses.'),
      findsNothing,
    );
    await tapText(tester, 'Start from scratch');
    expect(text('Where do you train?'), findsOneWidget);
  });
}

/// Saves a program "Mine" of one workout of [exercises] at their
/// suggestions, on Monday, and puts it in use when [use].
Future<void> saved(
  Host host, [
  List<String> exercises = const ['bench'],
  bool use = true,
]) => host.model.apply(
  Commands.saveProgram(
    host.model.state,
    Program(
      '',
      'Mine',
      [
        ProgramDay('a', 'Workout A', [
          for (final ex in exercises)
            Commands.suggestedSlot(host.model.state, ex),
        ]),
      ],
      null,
      const [1],
    ),
    use: use,
  ),
);

/// [planner]'s screen [at] alone, as a host shows it.
Future<void> showScreen(
  WidgetTester tester,
  Host host,
  DayPlanner planner,
  DayScreen at,
) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(720, 9600);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    app(
      host,
      page: (_) => DayPage(planner, at, bottom: const SizedBox.shrink()),
    ),
  );
  await settle(tester);
}

/// Each screen of [planner] in turn, through [check].
Future<void> eachScreen(
  WidgetTester tester,
  Host host,
  DayPlanner planner,
  Future<void> Function(DayScreen at) check,
) async {
  for (final at in planner.screens) {
    await showScreen(tester, host, planner, at);
    await check(at);
  }
}

void plannerTruth() {
  testWidgets('Your days: each preset workout starts on every muscle its '
      'exercises train first, each exercise checked on each of its '
      'muscles\' screens, and Suggested is exactly what starts checked', (
    tester,
  ) async {
    final host = Host(build: fixture(split: false));
    final state = host.model.state;
    for (final preset in Programs.all) {
      final draft = programDraft(state, preset.id);
      final planner = DayPlanner(() => host.model.state, draft);
      await eachScreen(tester, host, planner, (at) async {
        final day = draft.days[at.day];
        final why = '${preset.id} ${day.id} ${at.part}';
        if (at.part case final part?) {
          final rows = tester.widgetList<FigureRow>(find.byType(FigureRow));
          final shouldPick = {
            for (final s in day.slots)
              if (state.builtins
                      .targets(s.ex)
                      ?.primary
                      .any(part.muscles.contains) ??
                  false)
                s.ex,
          };
          expect(
            {
              for (final r in rows)
                if (r.picked ?? false) r.id,
            },
            shouldPick,
            reason: why,
          );
          expect(
            {
              for (final r in rows)
                if (r.trailing != null) r.id,
            },
            shouldPick,
            reason: why,
          );
        } else {
          expect(text(day.title), findsWidgets, reason: why);
          expect(text('Which muscles?'), findsOneWidget, reason: why);
          expect(planner.partsOf(at.day).toSet(), {
            for (final s in day.slots)
              for (final m
                  in state.builtins.targets(s.ex)?.primary ?? const <Muscle>[])
                BodyPart.of(m),
          }, reason: why);
        }
      });
      expect(
        [
          for (final d in planner.days) [for (final s in d.slots) s.ex],
        ],
        [
          for (final d in draft.days) [for (final s in d.slots) s.ex],
        ],
        reason: preset.id,
      );
    }
  });

  testWidgets('unchecking an exercise on one muscle takes it out of the '
      'workout and off every other muscle\'s screen', (tester) async {
    final host = Host(build: fixture(split: false));
    final planner = DayPlanner(
      () => host.model.state,
      programDraft(host.model.state, Programs.gzclp),
    );
    const b1 = 1;
    expect(
      planner.partsOf(b1),
      containsAll([BodyPart.back, BodyPart.hamstrings, BodyPart.glutes]),
    );
    planner.togglePick(b1, BodyPart.hamstrings, 'deadlift');
    expect(planner.exercisesOf(b1), isNot(contains('deadlift')));
    planner.togglePick(b1, BodyPart.glutes, 'deadlift');
    expect(planner.exercisesOf(b1), contains('deadlift'));
  });

  testWidgets('the Biceps button lights the biceps only, Forearms its own '
      'muscle; a fly or a press works the front delts', (tester) async {
    final host = Host(build: fixture(split: false));
    final planner = DayPlanner(
      () => host.model.state,
      const Program('', '', []),
    )..count = 1;
    for (final p in planner.partsOf(0)) {
      planner.togglePart(0, p);
    }
    await showScreen(tester, host, planner, (day: 0, part: null));
    await chip(tester, 'Biceps');
    expect(tester.widget<MuscleMap>(find.byType(MuscleMap)).levels.keys, [
      Muscle.biceps,
    ]);
    await chip(tester, 'Forearms');
    expect(
      tester.widget<MuscleMap>(find.byType(MuscleMap)).levels.keys.toSet(),
      {Muscle.biceps, Muscle.forearms},
    );
    final builtins = host.model.state.builtins;
    for (final id in ['chest_fly', 'pec_deck', 'bench']) {
      expect(
        worksText(builtins, id),
        isNot(contains('side delts')),
        reason: id,
      );
      expect(worksText(builtins, id), contains('front delts'), reason: id);
    }
    expect(worksText(builtins, 'ohp'), contains('front and side delts'));
  });
}
