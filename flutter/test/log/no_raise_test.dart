import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/notice_log.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

import 'digest.dart';

const _old = 'test/fixtures/logs/raised-after-miss-log';

/// A GZCLP workout with [sets], reps and weight, done on its [tier] lift,
/// in a store with the workout still open.
(Store, Stamp) _workout(Tier tier, List<(int, int)> sets) {
  final store = Store();
  var at = Stamp(Day(2030, 3, 11), 9 * 3600, -7 * 3600);
  void write(List<Event> Function(AppState) build) =>
      store.dispatch(at = at.plusSeconds(90), build);
  write(
    (_) => Commands.setup({
      Lift.squat: 225,
      Lift.bench: 155,
      Lift.deadlift: 275,
      Lift.ohp: 105,
    }, 'gzclp'),
  );
  for (final ex in store.state.exercisesOf(store.state.nextDay)) {
    if (ex.weight == null) {
      write((s) => Commands.startingWeight(s, ex, 60));
    }
  }
  write((s) => Commands.start(s, at));
  final ex = store.state.sessionExercises().firstWhere((e) => e.tier == tier);
  for (final (i, (reps, weight)) in sets.indexed) {
    write((s) => Commands.logSet(s, ex, i + 1, reps, weight, at, const {}));
  }
  return (store, at);
}

/// What the end of that workout changes, by exercise.
Map<String, (String, int)> _changes(Tier tier, List<(int, int)> sets) {
  final (store, at) = _workout(tier, sets);
  return {
    for (final e in Commands.end(store.state, at, null))
      if (e is ProgressionEvent) e.exercise: (e.kindId, e.toWeight),
  };
}

void main() {
  test('after a missed set and a lower weight, enough reps on the last set '
      'do not raise the weight', () {
    expect(
      _changes(Tier.t1, [(3, 190), (2, 190), (3, 180), (3, 180), (8, 180)]),
      isEmpty,
    );
    expect(_changes(Tier.t3, [(9, 60), (15, 55), (25, 55)]), isEmpty);
  });

  test('without a missed set, or with one and the same weight after it, '
      'the weight rises as it did', () {
    for (final sets in [
      [(3, 190), (3, 190), (3, 190), (3, 190), (3, 190)],
      [(3, 190), (3, 180), (3, 180), (3, 180), (5, 180)],
      [(3, 190), (2, 190), (3, 190), (3, 190), (8, 190)],
      [(3, 190), (3, 190), (3, 190), (2, 180), (8, 190)],
    ]) {
      expect(_changes(Tier.t1, sets), {'squat': ('weight_increase', 200)});
    }
  });

  test('sets short in total still move the lift to its next stage', () {
    expect(
      _changes(Tier.t1, [(3, 190), (1, 190), (3, 180), (3, 180), (3, 180)]),
      {'squat': ('stage_change', 190)},
    );
  });

  test('a lower weight logged from the workout notification counts too', () {
    final (store, at) = _workout(Tier.t1, [(3, 190), (2, 190)]);
    final prefs = Prefs(MemoryStore());
    prefs.setEfforts(store.state.active!.id, {('squat', Tier.t1, 2): 180});
    for (var i = 3; i <= 4; i++) {
      final step = noticeLog(store.state, prefs)!;
      expect((step.i, step.w), (i, 180));
      store.dispatch(
        at.plusSeconds(90 * i),
        (s) => noticeEvents(s, prefs, step, at, undo: false),
      );
    }
    final ex = store.state.sessionExercises().first;
    store.dispatch(
      at.plusSeconds(600),
      (s) => Commands.logSet(s, ex, 5, 8, 180, at, const {}),
    );
    expect(
      Commands.end(store.state, at, null).whereType<ProgressionEvent>(),
      isEmpty,
    );
  });

  test('a workout an older version finished keeps the raise it wrote', () {
    final log = logLines(File('$_old.jsonl').readAsBytesSync());
    expect(
      digest(log, Day(2030, 3, 15)),
      File('$_old.digest.txt').readAsStringSync(),
    );
    final state = Store(File('$_old.jsonl').readAsBytesSync()).state;
    expect(state.gz[('squat', Tier.t1)]!.weight, 200);
  });
}
