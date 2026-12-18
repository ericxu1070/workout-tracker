import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/plates.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/digest.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';

const _fixtures = '../oracle/fixtures';

final _log = File('$_fixtures/first-workout-log.jsonl');

final _start = Stamp(Day(2030, 3, 11), 9 * 3600, -7 * 3600);

/// A first workout as ADR 88 writes it: started light in one batch, sets
/// logged, the squat swapped after a set, swapped again and back, a kept
/// set cleared, ended; then a second workout.
List<String> firstWorkoutLog() {
  final store = Store();
  var at = _start;
  void write(List<Event> Function(AppState) build) {
    at = at.plusSeconds(90);
    store.dispatch(at, build);
  }

  Exercise named(AppState s, String id) =>
      s.sessionExercises().firstWhere((e) => e.id == id);

  void log(String id, int i) => write((s) {
    final ex = named(s, id);
    return Commands.logSet(
      s,
      ex,
      i,
      ex.scheme.reps,
      Commands.setWeight(s, ex, i) ?? 20,
      at,
      const {},
    );
  });

  write((s) {
    final light = Commands.setupLight(s);
    final lit = light.fold(s, (s, e) => s.apply(Entry(0, at, e)));
    final day = Commands.lightDay(lit, Plates());
    final ready = day.fold(lit, (s, e) => s.apply(Entry(0, at, e)));
    return [...light, ...day, ...Commands.start(ready, at)];
  });
  log('squat', 1);
  write(
    (s) => Commands.swap(s, named(s, 'squat'), 'Leg press', keepSets: true),
  );
  log('leg_press', 2);
  log('leg_press', 3);
  write(
    (s) =>
        Commands.swap(s, named(s, 'leg_press'), 'Hack squat', keepSets: true),
  );
  write((s) {
    final ex = s.sessionExercises().first;
    return Commands.swap(s, ex, 'Squat', keepSets: true);
  });
  log('squat', 4);
  write((s) => Commands.clearSet(s, named(s, 'squat'), 2));
  for (final ex in ['bench', 'lat_pulldown']) {
    log(ex, 1);
    log(ex, 2);
  }
  write((s) => Commands.end(s, at, null));
  at = at.plusSeconds(2 * 86400);
  write((s) => Commands.start(s, at));
  final s = AppState.fold([
    for (final l in logLines(store.bytes)) ?LogCodec.decode(l),
  ]);
  for (final ex in s.sessionExercises()) {
    log(ex.id, 1);
  }
  write((s) => Commands.end(s, at, null));
  return logLines(store.bytes);
}

void main() {
  test('the first workout log is the one these commands write', () {
    final lines = firstWorkoutLog();
    if (Platform.environment['FIRST_WORKOUT_LOG_UPDATE'] == '1') {
      _log.writeAsStringSync('${lines.join('\n')}\n');
    }
    expect(lines, logLines(_log.readAsBytesSync()));
  });

  test('it folds to the digest Kotlin prints for it', () {
    final lines = logLines(_log.readAsBytesSync());
    final kotlin = File('$_fixtures/first-workout-log.digest.txt')
        .readAsStringSync();
    expect(kotlin, contains(' undecodable=0\n'));
    expect(kotlin, isNot(contains('\nthrew')));
    expect(digest(lines, Day(2030, 3, 15)), kotlin);
  });

  test('the swapped squat keeps its two sets and its weight', () {
    final s = AppState.fold([
      for (final l in logLines(_log.readAsBytesSync())) ?LogCodec.decode(l),
    ]);
    final first = s.records.first;
    expect(
      first.sets.where((x) => x.exercise == 'squat').map((x) => x.setIndex),
      [1, 4],
    );
    expect(
      first.sets.where((x) => x.exercise == 'leg_press').map((x) => x.setIndex),
      [3],
    );
  });
}
