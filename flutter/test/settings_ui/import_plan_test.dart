import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/components.dart';

import '../log/plan_file_test.dart' show example, longPlan;
import 'harness.dart';
import 'pick_fake.dart';

const _own = ExerciseDefine(
  exercise: 'zercher_squat',
  name: 'Zercher squat',
  lower: true,
);

Finder text(String s) => find.text(s, findRichText: true);

void main() {
  Future<void> import(WidgetTester tester, Host host) async {
    await open(
      tester,
      host,
      (c, nav) => nav.page(c, SettingsPage.program),
      height: 3000,
    );
    await tapText(tester, 'New program');
    await tapText(tester, 'Import a plan');
  }

  testWidgets('an imported plan opens at its review, is written only on Save '
      'and leaves the program in use alone', (tester) async {
    final host = Host();
    final inUse = host.model.state.programId;
    FakePicker(example);
    await import(tester, host);
    expect(text('Your program'), findsOneWidget);
    expect(text('Two-day full body'), findsOneWidget);
    expect(text('Full body B'), findsOneWidget);
    expect(host.written(), isEmpty);

    await guard(tester);
    await tapText(tester, 'Save program');
    final line = host.written().single;
    final wrote = jsonDecode(line) as Map<String, Object?>;
    final file = jsonDecode(example) as Map<String, Object?>;
    expect(wrote['type'], 'program_define');
    expect(wrote['program'], 'two_day_full_body');
    expect(wrote['weekdays'], file['weekdays']);
    expect([
      for (final d in wrote['days']! as List) {...(d as Map)..remove('day')},
    ], file['days']);
    expect(host.model.state.programId, inUse);
    expect(text('Two-day full body'), findsOneWidget);
  });

  testWidgets('a plan with a name already in use is saved beside the first', (
    tester,
  ) async {
    final host = Host();
    final before = {...host.model.state.customPrograms};
    final name = before.values.single.name;
    FakePicker(example.replaceFirst('Two-day full body', name));
    await import(tester, host);
    await guard(tester);
    await tapText(tester, 'Save program');
    final after = host.model.state.customPrograms;
    expect(after.length, 2);
    expect(after[before.keys.single], same(before.values.single));
    expect({for (final p in after.values) p.name}, {name});
  });

  testWidgets('picking no file changes nothing', (tester) async {
    final host = Host();
    FakePicker(null);
    await import(tester, host);
    expect(text('Start from scratch'), findsOneWidget);
    expect(find.byType(GroupFooter), findsNothing);
    expect(host.written(), isEmpty);
  });

  testWidgets('a refused file says why in the sheet, and another can be '
      'picked', (tester) async {
    final host = Host();
    final picker = FakePicker(example.replaceFirst('"squat"', '"squats"'));
    await import(tester, host);
    expect(
      text(
        'Day 1 (Full body A), exercise 1 uses "squats", '
        'which is not in the app.',
      ),
      findsOneWidget,
    );
    picker.next = StateError('');
    await tapText(tester, 'Import a plan');
    expect(text('The app could not open this file.'), findsOneWidget);
    expect(find.textContaining('squats'), findsNothing);
    picker.next = Exception();
    await tapText(tester, 'Import a plan');
    expect(text('The app could not open this file.'), findsOneWidget);
    picker.next = example.replaceFirst('"lb": 5', '"lb": 1e999');
    await tapText(tester, 'Import a plan');
    expect(
      find.textContaining('"lb", a whole number from 0 to 50.'),
      findsOneWidget,
    );
    picker.next = jsonEncode(longPlan(200));
    await tapText(tester, 'Import a plan');
    expect(find.textContaining('too many exercises to save'), findsOneWidget);
    picker.next = utf8.encode(' ' * 70000);
    await tapText(tester, 'Import a plan');
    expect(text('This file is too large to be a plan.'), findsOneWidget);
    expect(host.written(), isEmpty);
    picker.next = example;
    await tapText(tester, 'Import a plan');
    expect(text('Your program'), findsOneWidget);
    expect(picker.opened, 7);
  });

  testWidgets('the New program rows are read once', (tester) async {
    final semantics = tester.ensureSemantics();
    final host = Host();
    await open(
      tester,
      host,
      (c, nav) => nav.page(c, SettingsPage.program),
      height: 3000,
    );
    await tapText(tester, 'New program');
    for (final l in ['Start from scratch', 'Import a plan']) {
      expect(find.semantics.byLabel(l), findsOne, reason: l);
    }
    semantics.dispose();
  });

  testWidgets('a program grown too long is not saved, says so, and keeps the '
      'draft', (tester) async {
    final host = Host();
    await open(
      tester,
      host,
      (c, nav) => nav.reviewPlan(
        c,
        Program('', 'Long', [
          for (var day = 0; day < 7; day++)
            ProgramDay('day_$day', 'Day $day', [
              for (final m in Catalog.all.take(29))
                Commands.suggestedSlot(host.model.state, m.id),
            ]),
        ]),
      ),
    );
    await tapText(tester, 'Save program');
    expect(text('Too long to save'), findsOneWidget);
    expect(find.textContaining('of its 203.'), findsOneWidget);
    expect(host.written(), isEmpty);
    await tapText(tester, 'Keep editing');
    expect(text('Too long to save'), findsNothing);
    expect(text('Your program'), findsOneWidget);
    expect(text('Long'), findsOneWidget);
  });

  testWidgets('every exercise the app knows, and one of the user\'s own, '
      'survives the review in the order of the file', (tester) async {
    final ids = [for (final m in Catalog.all) m.id, 'zercher_squat'];
    final host = Host(
      build: [
        ...fixture(),
        (_) => const [_own],
      ],
    );
    final chunks = [
      for (var i = 0; i < ids.length; i += 30) ids.skip(i).take(30).toList(),
    ];
    FakePicker(
      jsonEncode({
        'version': 1,
        'name': 'Everything',
        'days': [
          for (final c in chunks)
            {
              'title': 'Day',
              'exercises': [
                for (final id in c)
                  {
                    'exercise': id,
                    'sets': 10,
                    'reps': [50, 1, 50],
                  },
              ],
            },
        ],
      }),
    );
    await import(tester, host);
    await guard(tester);
    await tapText(tester, 'Save program');
    final p = host.model.state.customPrograms['everything']!;
    expect([
      for (final d in p.days) [for (final s in d.slots) s.ex],
    ], chunks);
    expect(
      {
        for (final d in p.days)
          for (final s in d.slots) (s.wave!.key, s.plan),
      },
      {('10x50,1,50', null)},
    );
  });
}
