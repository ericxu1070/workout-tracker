import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/backup.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/plan_file.dart';
import 'package:repsilon/log/time.dart';

final doc = File('../docs/plan-format.md').readAsStringSync();
final example = RegExp(
  r'```json\n(.*?)```',
  dotAll: true,
).firstMatch(doc)!.group(1)!;

Program read(Object? json, [AppState? state]) =>
    PlanFile.read(state ?? AppState(), utf8.encode(jsonEncode(json)));

Map<String, Object?> plan({
  Object? version = 1,
  Object? name = 'Plan',
  Object? weekdays,
  Object? title = 'Push',
  Object? days,
  Object? exercises,
  Map<String, Object?> second = const {},
}) => {
  'version': version,
  'name': name,
  'weekdays': ?weekdays,
  'days':
      days ??
      [
        {
          'title': title,
          'exercises':
              exercises ??
              [
                {
                  'exercise': 'ohp',
                  'sets': 3,
                  'reps': [8, 8, 8],
                },
                {
                  'exercise': 'bench',
                  'sets': 3,
                  'reps': [8, 8, 8],
                  ...second,
                },
              ],
        },
      ],
};

/// Seven days of [n] exercises in all, as long as an exercise can be written.
Map<String, Object?> longPlan(int n) {
  final ids = [for (final m in Catalog.all) m.id];
  return plan(
    days: [
      for (var day = 0; day < 7; day++)
        {
          'title': 'Día $day',
          'exercises': [
            for (var i = day; i < n; i += 7)
              {
                'exercise': ids[i ~/ 7],
                'sets': 10,
                'reps': [12, 12, 12],
                'progression': {'kind': 'reps', 'top': 15, 'lb': 5},
              },
          ],
        },
    ],
  );
}

void main() {
  test('the example in the docs reads as the program it describes', () {
    final p = PlanFile.read(AppState(), utf8.encode(example));
    expect(p.name, 'Two-day full body');
    expect(p.weekdays, [1, 4]);
    const a = 'full_body_a Full body A', b = 'full_body_b Full body B';
    expect(
      [
        for (final d in p.days)
          for (final s in d.slots)
            ('${d.id} ${d.title}', s.ex, s.wave!.key, s.plan),
      ],
      [
        (a, 'squat', '3x5,5,5', const WeightPlan(0, 5)),
        (a, 'dumbbell_bench_press', '3x8,8,8', const RepsPlan(12, 5)),
        (a, 'plank', '3x30,30,30', const RepsPlan(45, 0)),
        (b, 'deadlift', '2x5,5,5', const WeightPlan(1, 10)),
        (b, 'lat_pulldown', '3x12,10,8', null),
        (b, 'face_pull', '2x15,15,15', const KeepPlan()),
      ],
    );
  });

  test('the docs list every built-in exercise ID and no other', () {
    final list = doc.substring(
      doc.indexOf('## Exercise IDs'),
      doc.indexOf("### The user's own exercises"),
    );
    expect(
      [for (final m in RegExp('`([^`]+)`').allMatches(list)) m[1]]..sort(),
      [for (final m in Catalog.all) m.id]..sort(),
    );
  });

  test("the user's own exercise is known only to its owner", () {
    final json = plan(second: {'exercise': 'zercher_squat'});
    const own = ExerciseDefine(
      exercise: 'zercher_squat',
      name: 'Zercher squat',
      lower: true,
    );
    final state = AppState().apply(Entry(1, Stamp(Day(2030, 1, 1), 0, 0), own));
    expect(read(json, state).days.single.slots.last.ex, 'zercher_squat');
    expect(() => read(json), throwsA(isA<PlanProblem>()));
  });

  test('names lose line breaks and broken characters, and days that share a '
      'title keep their own IDs', () {
    final day = {
      'title': ' Push\n\u0000day\uD800 ',
      'exercises': [
        {
          'exercise': 'bench',
          'sets': 1,
          'reps': [1, 1, 1],
        },
      ],
    };
    final p = read(plan(days: [day, day]));
    expect([for (final d in p.days) d.title], ['Push day', 'Push day']);
    expect([for (final d in p.days) d.id], ['push_day', 'push_day_2']);
  });

  const notPlan = 'This file is not a plan the app can read.';
  const bench = 'Day 1 (Push), exercise 2 (Bench press)';
  const rule = '$bench needs a progression with';
  const kind = '$rule "kind": "weight", "reps" or "none".';
  const weeks = '$rule "weeks", a whole number from 0 to 4.';
  const lb = '$rule "lb", a whole number from 0 to 50.';
  const top = '$rule "top", a whole number from 8 (its reps) to 50.';
  Map<String, Object?> second(String key, Object? value) =>
      plan(second: {key: value});
  final refused = <String, (Object?, String)>{
    'a list': ([1], notPlan),
    'no version': (plan(version: null), 'The plan must say "version": 1.'),
    'version in words': (plan(version: '1'), 'The plan must say "version": 1.'),
    'newer version': (
      plan(version: 2),
      'This plan needs a newer version of the app.',
    ),
    'blank name': (
      plan(name: ' \n'),
      'The plan must have a name of 1 to 40 characters.',
    ),
    'long name': (
      plan(name: 'a' * 41),
      'The plan must have a name of 1 to 40 characters.',
    ),
    for (final w in [
      'Monday',
      <int>[],
      [0],
      [8],
      [1, 1],
      ['1'],
    ])
      'weekdays $w': (
        plan(weekdays: w),
        'Weekdays must be different numbers from 1 to 7.',
      ),
    for (final w in [
      [1],
      [1, 3],
    ])
      'weekdays $w for another number of days': (
        plan(
          weekdays: w,
          days: w.length == 1 ? List.filled(2, <String, Object?>{}) : null,
        ),
        'The plan must have as many weekdays as days, but it has '
            '${w.length} and ${3 - w.length}.',
      ),
    for (final d in [<Object>[], 'x', List.filled(8, <String, Object?>{})])
      'days ${d.runtimeType} $d': (
        plan(days: d),
        'A plan must have 1 to 7 days.',
      ),
    'day in words': (plan(days: ['Push']), 'Day 1 is not written as a day.'),
    'no title': (
      plan(title: 3),
      'Day 1 must have a title of 1 to 40 characters.',
    ),
    'no exercises': (
      plan(exercises: <Object>[]),
      'Day 1 (Push) must have at least one exercise.',
    ),
    'exercise in words': (
      plan(exercises: ['bench']),
      'Day 1 (Push), exercise 1 is not written as an exercise.',
    ),
    'exercise with no ID': (
      second('exercise', null),
      'Day 1 (Push), exercise 2 must have an exercise ID.',
    ),
    'unknown exercise': (
      second('exercise', 'benchpress'),
      'Day 1 (Push), exercise 2 uses "benchpress", which is not in the app.',
    ),
    'long unknown exercise': (
      second('exercise', 'x' * 500),
      'Day 1 (Push), exercise 2 uses "${'x' * 40}…", which is not in the app.',
    ),
    'exercise twice': (
      second('exercise', 'ohp'),
      'Day 1 (Push), exercise 2 (Overhead press) is already in that day.',
    ),
    for (final s in [0, 11, 2.5, '3', null])
      'sets $s': (second('sets', s), '$bench must have 1 to 10 sets.'),
    for (final r in [
      8,
      [8, 8],
      [8, 8, 0],
      [8, 8, 51],
      ['8', '8', '8'],
    ])
      'reps $r': (
        second('reps', r),
        '$bench must have three reps numbers from 1 to 50.',
      ),
    for (final (p, why) in [
      ('weight', kind),
      (<String, Object?>{}, kind),
      ({'kind': 'linear', 'lb': 5}, kind),
      ({'kind': 'weight', 'lb': 5}, weeks),
      ({'kind': 'weight', 'weeks': 5, 'lb': 5}, weeks),
      ({'kind': 'weight', 'weeks': 1}, lb),
      ({'kind': 'weight', 'weeks': 1, 'kg': 2}, lb),
      ({'kind': 'weight', 'weeks': 1, 'lb': 51}, lb),
      ({'kind': 'weight', 'weeks': 1, 'lb': -5}, lb),
      ({'kind': 'weight', 'weeks': 1, 'lb': 2.5}, lb),
      ({'kind': 'reps', 'lb': 5}, top),
      ({'kind': 'reps', 'top': 7, 'lb': 5}, top),
      ({'kind': 'reps', 'top': 51, 'lb': 5}, top),
      ({'kind': 'reps', 'top': 12, 'lb': 51}, lb),
    ])
      'progression $p': (second('progression', p), why),
    'a wave with a progression': (
      plan(
        second: {
          'reps': [8, 6, 4],
          'progression': {'kind': 'none'},
        },
      ),
      '$bench must have the same reps each week to use a progression.',
    ),
  };
  Matcher refuses(String why) =>
      throwsA(isA<PlanProblem>().having((e) => e.text, 'text', why));
  for (final MapEntry(key: name, value: (json, why)) in refused.entries) {
    test('refuses $name', () => expect(() => read(json), refuses(why)));
  }

  test('refuses a progression with a number too large to hold', () {
    final file = jsonEncode(
      second('progression', {'kind': 'weight', 'weeks': 1, 'lb': 7}),
    ).replaceFirst('"lb":7', '"lb":1e999');
    expect(() => PlanFile.read(AppState(), utf8.encode(file)), refuses(lb));
  });

  test('the longest plan accepted can be backed up, and one more exercise is '
      'refused with how many to take out', () {
    String? problem(int n) {
      try {
        read(longPlan(n));
        return null;
      } on PlanProblem catch (e) {
        return e.text;
      }
    }

    int size(int n) {
      final [event] = Commands.saveProgram(
        AppState(),
        read(longPlan(n)),
        use: false,
      );
      final line = LogCodec.encode(
        Entry(123456, Stamp(Day(2030, 1, 1), 0, -18000), event),
      );
      expect(Backup.sendable(123456, line), isTrue);
      return utf8.encode(line).length;
    }

    var most = 100;
    while (problem(most + 1) == null) {
      most++;
    }
    expect(size(most), inInclusiveRange(Backup.maxLine - 200, Backup.maxLine));
    expect(
      problem(most + 1),
      'This program has too many exercises to save. '
      'Take out about 1 of its ${most + 1}.',
    );
    final cut = int.parse(
      RegExp(r'about (\d+) of its 200').firstMatch(problem(200)!)![1]!,
    );
    expect(200 - cut, closeTo(most, 3));
  });

  test('a program is refused for its days alone when they are too many', () {
    Program days(int n) => Program('p', 'P', [
      for (var i = 0; i < n; i++) ProgramDay('day-$i', 'Day $i', const []),
    ], 'ppl');
    expect(
      () => PlanFile.define(days(1000)),
      throwsA(
        isA<PlanProblem>().having(
          (e) => e.text,
          'text',
          matches(
            r'^This program has too many days to save\. '
            r'Take out about \d+ of its 1000\.$',
          ),
        ),
      ),
    );
    expect(
      PlanFile.define(days(999), days(1000)).days,
      hasLength(999),
      reason: 'shorter than the one it replaces',
    );
  });

  test('refuses files that are not JSON, are too large or nest deeply', () {
    void bytes(List<int> b, String why) =>
        expect(() => PlanFile.read(AppState(), b), refuses(why));
    bytes([], notPlan);
    bytes([0xff, 0xd8, 0xff], notPlan);
    bytes(utf8.encode('{"version": 1,'), notPlan);
    bytes(
      List.filled(PlanFile.bytesMax + 1, 0x20),
      'This file is too large to be a plan.',
    );
    const n = PlanFile.bytesMax ~/ 2 - 200;
    bytes(utf8.encode('[' * n + ']' * n), notPlan);
    final deep = jsonEncode(second('progression', 0)).replaceFirst(
      '"progression":0',
      '"progression":{"kind":${'[' * n}${']' * n}}',
    );
    bytes(utf8.encode(deep), kind);
  });
}
