import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/digest.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/remind/habit.dart';

import '../water/recorder.dart';

export '../stretch_ui/harness.dart' show app, surface, whole;
export '../water/recorder.dart';

/// Thursday noon, the clock every History and Exercises test reads.
final now = Stamp(Day(2030, 3, 14), 12 * 3600, -8 * 3600);

Stamp at(Day d, int hour, [int minute = 0]) =>
    Stamp(d, hour * 3600 + minute * 60, now.offset);

final _day = Programs.of(Programs.gzclp).days.first.id;

/// The made-up lifter's [weeks] weeks, then a top-sets workout on Tuesday,
/// one left running on Wednesday morning, and a quick log of push-ups on
/// Thursday morning. No line comes from a real log.
List<(Stamp, Event)> seed({int weeks = 4}) {
  final out = [
    for (final l in demoLog(now, weeks: weeks))
      if (LogCodec.decode(l) case final e?) (e.ts, e.event),
  ];
  final tue = now.date.minusDays(2);
  final wed = now.date.minusDays(1);
  SetLogged set(
    String id,
    String ex,
    int i,
    int w,
    int reps, {
    String tier = 't1',
    int? sets,
  }) => SetLogged(
    sessionId: id,
    exercise: ex,
    tier: tier,
    stage: '5x3',
    setIndex: i,
    targetReps: 3,
    actualReps: reps,
    targetWeight: w,
    weight: w,
    amrap: false,
    sets: sets,
  );
  out.addAll([
    (
      at(tue, 7),
      SessionStart(
        sessionId: 'top1',
        program: Programs.gzclp,
        day: _day,
        mode: 'top',
      ),
    ),
    (at(tue, 7, 10), set('top1', 'squat', 1, 245, 3, sets: 3)),
    (at(tue, 7, 20), set('top1', 'bench', 1, 175, 2, sets: 3)),
    (
      at(tue, 7, 40),
      SessionEnd(
        sessionId: 'top1',
        program: Programs.gzclp,
        day: _day,
        startedAt: at(tue, 7).format(),
        durationSec: 2400,
      ),
    ),
    (
      at(wed, 6),
      SessionStart(sessionId: 'run1', program: Programs.gzclp, day: _day),
    ),
    (at(wed, 6, 5), set('run1', 'ohp', 1, 95, 3)),
    (at(wed, 6, 9), set('run1', 'ohp', 2, 95, 3)),
    (
      at(wed, 7),
      SessionEnd(
        sessionId: 'run1',
        program: Programs.gzclp,
        day: _day,
        startedAt: at(wed, 6).format(),
        durationSec: 3600,
      ),
    ),
  ]);
  final state = AppState.fold([
    for (final (i, (ts, e)) in out.indexed) Entry(i + 1, ts, e),
  ]);
  final quickAt = at(now.date, 8);
  out.addAll([
    for (final e in Commands.quickLog(state, 'Push-up', 2, 20, null, quickAt))
      (quickAt, e),
  ]);
  out.sort((a, b) => a.$1.compareTo(b.$1));
  return out;
}

/// A log of [seed].
Recorder recorder([List<(Stamp, Event)>? events]) =>
    Recorder.timed(() => now, events ?? seed());

/// An empty log.
Recorder empty() => Recorder(() => now);

/// The folded history of [seeded] and what [r] wrote after it, as the
/// oracle prints it, without the line and event counts that an undo's own
/// lines change.
String history(List<(Stamp, Event)> seeded, Recorder r) => [
  for (final l in digest([
    for (final (ts, e) in seeded) LogCodec.encode(Entry(0, ts, e)),
    ...r.lines(),
  ], now.date).split('\n'))
    if (!l.startsWith('lines=') && !l.startsWith('event ')) l,
].join('\n');

/// A time picker that answers [answer] and records what it was asked.
final class FakePick {
  FakePick(this.answer);

  LocalTime? answer;
  final asked = <LocalTime>[];

  Future<LocalTime?> call(LocalTime initial) async {
    asked.add(initial);
    return answer;
  }
}

/// Swipes [row] left past the delete threshold.
Future<void> swipe(WidgetTester tester, Finder row) async {
  await tester.drag(row, const Offset(-400, 0));
  await tester.pumpAndSettle();
}
