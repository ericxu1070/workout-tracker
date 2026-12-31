import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/builtins.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/remap.dart';
import 'package:repsilon/log/time.dart';

/// One of every event, each field set and none at its default, so that a
/// field the decoder drops changes the line. Every field naming an exercise
/// holds [_old] or [_other].
const _samples = <Event>[
  ProgramStart(fiveRm: {'squat': 225}, program: 'gzclp'),
  ProgramChosen(program: 'gzclp', perWeek: 4),
  IncrementsSet(upperStep: 5, lowerStep: 10, cycleBump: 15),
  ExerciseDefine(exercise: _old, name: 'Mine', lower: true),
  DayExercises(program: 'gzclp', day: 'a', exercises: [_old, _other]),
  ProgramDefine(
    program: 'my-plan',
    name: 'Mine',
    from: 'gzclp',
    weekdays: [1, 3],
    days: [
      SplitDay(
        day: 'a',
        title: 'Day A',
        exercises: [
          SplitSlot(exercise: _old, sets: 3, reps: [8], plan: RepsPlan(12, 5)),
          SplitSlot(
            exercise: _other,
            sets: 4,
            reps: [5, 3],
            plan: WeightPlan(3, 10),
          ),
          SplitSlot(exercise: 'third', sets: 2, reps: [10], plan: KeepPlan()),
        ],
      ),
    ],
  ),
  ProgramRemove(program: 'my-plan'),
  ProgressionEvent(
    exercise: _old,
    tier: 't1',
    kindId: 'add',
    fromWeight: 100,
    toWeight: 105,
    fromStage: '5x3',
    toStage: '6x2',
    sessionId: 's1',
    fiveRm: 130,
    cycleWeek: 2,
    cycleBase: 115,
    scheme: 'wave',
  ),
  SessionStart(
    sessionId: 's1',
    program: 'gzclp',
    day: 'a',
    mode: 'free',
    counts: false,
  ),
  SetLogged(
    sessionId: 's1',
    exercise: _old,
    tier: 't1',
    stage: '5x3',
    setIndex: 1,
    targetReps: 3,
    actualReps: 4,
    targetWeight: 100,
    weight: 105,
    amrap: true,
    restSec: 90,
    restTargetSec: 120,
    rpe: 8.5,
    addedLb: 5.5,
    bodyweightLb: 180.5,
    sets: 5,
    left: 6,
    right: 7,
    seconds: 30,
    targetSeconds: 45,
    maxAttempt: true,
  ),
  ExerciseSwap(sessionId: 's1', exercise: _old, tier: 't1', substitute: _other),
  ExerciseRemap(from: _old, to: _other, bodyweight: true),
  SetCleared(sessionId: 's1', exercise: _old, tier: 't1', setIndex: 1),
  SessionEnd(
    sessionId: 's1',
    program: 'gzclp',
    day: 'a',
    startedAt: _at,
    durationSec: 3600,
    counts: false,
  ),
  SessionDiscard(sessionId: 's1'),
  OneOff(
    id: 'o1',
    exercise: _old,
    setIndex: 1,
    actualReps: 8,
    weight: 50,
    addedLb: 5.5,
    bodyweightLb: 180.5,
    left: 6,
    right: 7,
    seconds: 30,
    maxAttempt: true,
  ),
  OneOffCleared(id: 'o1'),
  ExerciseMeta(
    exercise: _old,
    bodyweightFactor: 0.5,
    parent: _other,
    parentRatio: 0.8,
  ),
  StretchLogged(
    id: 't1',
    at: _at,
    routine: 'hips',
    durationSec: 300,
    moves: ['pigeon'],
  ),
  StretchCleared(id: 't1'),
  StretchRoutineDefine(
    routine: 'mine',
    name: 'Mine',
    moves: [StretchRoutineMove(move: 'pigeon', holdSec: 30)],
  ),
  StretchRoutineRemove(routine: 'mine'),
  WaterLogged(id: 'w1', at: _at, ml: 250),
  WaterCleared(id: 'w1'),
  FoodEstimate(
    meal: 'lunch',
    label: 'Soup',
    kcalLow: 200,
    kcalHigh: 300,
    confirmed: true,
    barcode: '0123',
    brand: 'Acme',
    servings: 1.5,
  ),
  SessionEdit(sessionId: 's1', durationSec: 3000, startedAt: _at),
  BodyWeightLogged(entryId: 'b1', at: _at, weight: 180.5),
  BodyWeightCleared(entryId: 'b1'),
  CardioStart(entryId: 'c1', activity: 'run', name: 'Run'),
  CardioLogged(
    entryId: 'c1',
    activity: 'run',
    name: 'Run',
    startedAt: _at,
    durationSec: 1800,
    distanceM: 5000,
    rpe: 6.5,
    notes: 'easy',
  ),
  CardioCleared(entryId: 'c1'),
];

const _old = 'old_move';
const _other = 'other_move';
const _at = '2026-12-30T08:00:00-08:00';
const _stamp = Stamp(Day(2026, 12, 30), 8 * 3600, -8 * 3600);

/// Every sample and the parts saved inside it, by class.
final _saved = <(Type, List<(String, Object?)>)>[
  for (final e in _samples) ...[
    (e.runtimeType, e.fields),
    if (e is ProgramDefine)
      for (final d in e.days) ...[
        (SplitDay, d.fields),
        for (final s in d.exercises) (SplitSlot, s.fields),
      ],
    if (e is StretchRoutineDefine)
      for (final m in e.moves) (StretchRoutineMove, m.fields),
  ],
];

String _line(Event e) => LogCodec.encode(Entry(1, _stamp, e));

/// [e]'s line after a later remap, or null when the remap dropped it.
String? _after(Event e, String from, String to) {
  final out = remapped([
    Entry(1, _stamp, e),
    Entry(2, _stamp, ExerciseRemap(from: from, to: to)),
  ], const Builtins());
  final kept = out.where((x) => x.seq == 1).firstOrNull;
  return kept == null ? null : LogCodec.encode(kept);
}

/// The names of [fields], nested ones included, whose value is null.
Iterable<String> _nulls(List<(String, Object?)> fields) sync* {
  for (final (k, v) in fields) {
    if (v == null) yield k;
    for (final x
        in v is List<(String, Object?)>
            ? [v]
            : v is List
            ? v
            : []) {
      if (x is List<(String, Object?)>) yield* _nulls(x);
    }
  }
}

void main() {
  // Every class in events.dart that writes fields, with its body.
  final classes = {
    for (final m in RegExp(
      r'^final class (\w+)(?: extends Event)? \{(.*?)\n\}',
      multiLine: true,
      dotAll: true,
    ).allMatches(File('lib/log/events.dart').readAsStringSync()))
      if (m[2]!.contains(' get fields ')) m[1]!: m[2]!,
  };

  test('there is a sample of every event and part', () {
    expect({for (final (type, _) in _saved) '$type'}, classes.keys.toSet());
  });

  test('every field of an event and part is written', () {
    for (final (type, fields) in _saved) {
      expect(
        fields.length,
        RegExp(
          r'^  final [^=(;]+;$',
          multiLine: true,
        ).allMatches(classes['$type']!).length,
        reason: '$type',
      );
    }
  });

  test('no sample leaves a field at its default', () {
    for (final (type, fields) in _saved) {
      final values = {for (final (k, v) in fields) k: '$v'};
      for (final m in RegExp(
        r"this\.(\w+) = (?:const )?'?(.*?)'?[,}]",
      ).allMatches(classes['$type']!)) {
        final key = m[1]!.replaceAllMapped(
          RegExp('[A-Z]'),
          (c) => '_${c[0]!.toLowerCase()}',
        );
        expect(
          values[key],
          isNot(anyOf(isNull, 'null', m[2])),
          reason: '$type needs a sample with another $key',
        );
      }
    }
  });

  test('every event reads back as it was saved', () {
    for (final e in _samples) {
      expect(_nulls(e.fields), isEmpty, reason: '${e.runtimeType}');
      final read = LogCodec.decode(_line(e));
      expect(read, isNotNull, reason: _line(e));
      expect(LogCodec.encode(read!), _line(e));
    }
  });

  test('a remap of another exercise leaves every event alone', () {
    for (final e in _samples) {
      expect(_after(e, 'unrelated', 'new_move'), _line(e));
    }
  });

  test('a remap changes only the exercise it names', () {
    for (final from in [_old, _other]) {
      for (final e in _samples) {
        // A remap is not remapped, and the old exercise's definitions go.
        final expected = switch (e) {
          ExerciseRemap() => _line(e),
          ExerciseDefine(:final exercise) ||
          ExerciseMeta(:final exercise) when exercise == from => null,
          _ => _line(e).replaceAll('"$from"', '"new_move"'),
        };
        expect(
          _after(e, from, 'new_move'),
          expected,
          reason: '${e.runtimeType}, $from',
        );
      }
    }
  });
}
