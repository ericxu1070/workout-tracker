import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/settings_ui/program_builder.dart';
import 'package:repsilon/settings_ui/settings_nav.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/format.dart';

import 'harness.dart';

Finder text(String s) => find.text(s, findRichText: true);

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Back').last, warnIfMissed: false);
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

Future<void> pick(WidgetTester tester, int day, List<String> names) async {
  final add = text('Add exercise').at(day);
  await tester.ensureVisible(add);
  await tester.pump();
  await tester.tap(add, warnIfMissed: false);
  await settle(tester);
  for (final n in names) {
    await tester.enterText(find.byType(EditableText), n);
    await tester.pump();
    await tapText(tester, n);
  }
  await tapText(tester, 'Add ${plural(names.length, 'exercise')}');
}

Future<void> type(WidgetTester tester, String label, String value) async {
  await tester.enterText(
    find.descendant(
      of: find.byWidgetPredicate((w) => w is NumberField && w.label == label),
      matching: find.byType(EditableText),
    ),
    value,
  );
  await tester.pump();
}

void main() {
  testWidgets('from scratch: name, days, exercises, sets and reps, '
      'progression and review, then Save writes the program and uses it', (
    tester,
  ) async {
    final host = Host(build: fixture(split: false));
    final done = await builder(tester, host, (c, nav) => nav.buildProgram(c));
    expect(text('Name your program'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 1 of 6'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'Strong');
    await tapText(tester, 'Next');

    expect(text('Days a week'), findsOneWidget);
    await tapText(tester, 'Saturday');
    await tapText(tester, 'Next');

    expect(text('Workout D'), findsOneWidget);
    await pick(tester, 0, ['Bench press', 'Lat pulldown']);
    await pick(tester, 1, ['Squat', 'Plank']);
    expect(text('Lat pulldown'), findsOneWidget);
    await tapText(tester, 'Next');

    expect(text('Sets and reps'), findsOneWidget);
    await type(tester, 'Lat pulldown Reps', '10');
    await type(tester, 'Squat Sets', '0');
    expect(
      tester
          .widget<PillButton>(find.widgetWithText(PillButton, 'Next'))
          .enabled,
      isFalse,
    );
    await type(tester, 'Squat Sets', '5');
    await tapText(tester, 'Next');

    expect(text('Progression'), findsOneWidget);
    await tapText(tester, 'Add weight');
    await tapText(tester, 'Every workout');
    await tapText(tester, 'Every 2 weeks');
    await tapText(tester, 'Next');

    expect(text('Strong'), findsOneWidget);
    expect(text('3 × 10 · +5 lb every 2 weeks'), findsOneWidget);
    expect(text('5 × 5 · +10 lb every 2 weeks'), findsOneWidget);
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);

    final p = host.model.state.program;
    expect(done, [p.id]);
    expect(host.model.state.customPrograms.keys, [p.id]);
    expect(p.name, 'Strong');
    expect(p.from, 'gzclp');
    expect(p.weekdays, [1, 3, 5, 6]);
    expect(p.days.map((d) => d.title), ['Workout A', 'Workout B']);
    expect(
      [
        for (final d in p.days)
          for (final s in d.slots) (s.ex, s.wave!.sets, s.wave!.reps.first),
      ],
      [
        ('bench', 3, 5),
        ('lat_pulldown', 3, 10),
        ('squat', 5, 5),
        ('plank', 3, 30),
      ],
    );
    expect(
      [
        for (final d in p.days)
          for (final s in d.slots) s.plan,
      ],
      [
        const WeightPlan(2, 5),
        const WeightPlan(2, 5),
        const WeightPlan(2, 10),
        const WeightPlan(2, 5),
      ],
    );
    final written = host.written();
    expect(written.where((l) => l.contains('"program_define"')), hasLength(1));
    expect(written.last, contains('"type":"program"'));
  });

  testWidgets('Back goes one step at a time, and from the first leaves', (
    tester,
  ) async {
    final host = Host(build: fixture(split: false));
    final done = await builder(
      tester,
      host,
      (c, nav) => nav.copyProgram(c, 'upper_lower'),
    );
    final titles = [
      'Name your program',
      'Days a week',
      'Exercises',
      'Sets and reps',
      'Progression',
      'My upper, lower',
    ];
    for (final (i, t) in titles.indexed) {
      expect(text(t), findsWidgets, reason: t);
      expect(find.bySemanticsLabel('Step ${i + 1} of 6'), findsOneWidget);
      if (i < titles.length - 1) await tapText(tester, 'Next');
    }
    for (final t in titles.reversed.skip(1)) {
      await back(tester);
      expect(text(t), findsWidgets, reason: t);
    }
    await back(tester);
    expect(text('Name your program'), findsNothing);
    expect(done, [null]);
    expect(host.written(), isEmpty);
  });

  testWidgets('before any setup a built program saves and is in use', (
    tester,
  ) async {
    final host = Host(build: const []);
    final done = await builder(tester, host, (c, nav) => nav.buildProgram(c));
    await tapText(tester, 'Next');
    await tapText(tester, 'Next');
    await pick(tester, 0, ['Squat']);
    for (var i = 0; i < 3; i++) {
      await tapText(tester, 'Next');
    }
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    final state = host.model.state;
    expect(done, [state.programId]);
    expect(state.program.name, 'My program');
    expect(state.program.weekdays, [1, 3, 5]);
    expect(state.program.days, hasLength(1));
  });

  testWidgets('the cross leaves from any step and writes nothing', (
    tester,
  ) async {
    final host = Host(build: fixture(split: false));
    final done = await builder(
      tester,
      host,
      (c, nav) => nav.copyProgram(c, 'upper_lower'),
    );
    await tapText(tester, 'Next');
    await tapText(tester, 'Next');
    await tapLabel(tester, 'Leave without saving');
    expect(text('Exercises'), findsNothing);
    expect(done, [null]);
    expect(host.written(), isEmpty);
  });

  testWidgets('from a preset: the copy keeps its days and wave, and a '
      'double tap on Save writes once', (tester) async {
    final host = Host(build: fixture(split: false));
    await builder(tester, host, (c, nav) => nav.copyProgram(c, 'ppl'));
    for (var i = 0; i < 5; i++) {
      await tapText(tester, 'Next');
    }
    final want = lines(
      Commands.saveProgram(
        host.model.state,
        programDraft(host.model.state, 'ppl'),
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
    expect(p.weekdays, weekdaysFor(Programs.of('ppl').days.length));
    expect(
      p.days.map((d) => d.title),
      Programs.of('ppl').days.map((d) => d.title),
    );
    expect(p.days.expand((d) => d.slots).every((s) => s.plan == null), isTrue);
  });

  testWidgets('after Save the guide edits the program, the weight stays, '
      'and the program deletes', (tester) async {
    final host = Host(build: fixture(split: false));
    await host.model.apply(
      Commands.saveProgram(
        host.model.state,
        Program(
          '',
          'Mine',
          [
            ProgramDay('a', 'Workout A', [
              Commands.suggestedSlot(host.model.state, 'bench'),
            ]),
          ],
          null,
          const [1],
        ),
        use: true,
      ),
    );
    final id = host.model.state.programId;
    final ex = host.model.state.exercisesOf(host.model.state.program.days[0]);
    await host.model.apply(
      Commands.startingWeight(host.model.state, ex.single, 120),
    );
    host.written();
    await open(tester, host, (c, nav) => nav.split(c, id), height: 2400);
    await tapText(tester, 'Edit with the guide');
    expect(text('Save program'), findsOneWidget);
    await tapText(tester, 'Progression');
    await tapText(tester, 'Bench press');
    await tapText(tester, 'Add reps, then weight');
    await tapText(tester, 'Done');
    await tapText(tester, 'Next');
    expect(text('3 × 5–7 · Reps to 7, then +5 lb'), findsOneWidget);
    await tapText(tester, 'Save program');
    await guard(tester);
    await settle(tester);
    final written = host.written();
    expect(written, hasLength(1));
    expect(written.single, contains('"kind":"reps"'));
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

  testWidgets('Your programs shows a built program with no line under it', (
    tester,
  ) async {
    final host = Host();
    await host.model.apply(
      Commands.saveProgram(
        host.model.state,
        Program(
          '',
          'Mine',
          [
            ProgramDay('a', 'Workout A', [
              Commands.suggestedSlot(host.model.state, 'bench'),
            ]),
          ],
          null,
          const [1],
        ),
        use: false,
      ),
    );
    await open(
      tester,
      host,
      (c, nav) => nav.page(c, SettingsPage.program),
      height: 2000,
    );
    expect(text('Mine'), findsOneWidget);
    expect(text('Your own progression'), findsNothing);
  });

  testWidgets('New program puts Start from scratch first, above the presets', (
    tester,
  ) async {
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
    await tapText(tester, 'Start from scratch');
    expect(text('Name your program'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'My program',
    );
  });
}
