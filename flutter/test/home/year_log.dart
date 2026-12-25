import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

/// A made-up year up to [now] whose days vary: workouts of 30 to 130
/// minutes, a few top-set workouts and one-off sets, stretching of 5 to 40
/// minutes, cardio of 15 to 90, two weeks off in summer and a quiet
/// December, from a fixed seed. No line comes from a real log.
List<String> yearLog(Stamp now) {
  final today = now.toLocalDate();
  final first = today.monday.minusDays(7 * 52);
  var seed = 20301;
  int roll(int n) => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) % n;
  Stamp at(Day d, int hour, [int minute = 0]) =>
      Stamp(d, hour * 3600 + minute * 60, now.offset);
  final events = <(Stamp, Event)>[
    (
      at(first.minusDays(1), 9),
      const ProgramStart(
        fiveRm: {'squat': 225, 'bench': 165, 'deadlift': 275, 'ohp': 105},
        program: Programs.gzclp,
      ),
    ),
  ];
  SetLogged squat(String id, int i, {int? sets}) => SetLogged(
    sessionId: id,
    exercise: 'squat',
    tier: 't1',
    stage: '5x3',
    setIndex: i,
    targetReps: 3,
    actualReps: 3,
    targetWeight: 185,
    weight: 185,
    amrap: false,
    sets: sets,
  );
  for (var d = first; !d.isAfter(today); d = d.plusDays(1)) {
    final n = d.epochDay - first.epochDay;
    final off = (n >= 150 && n < 164) || (d.month == 12 && roll(3) > 0);
    if (off) continue;
    final dow = d.dayOfWeek;
    if ((dow == 1 || dow == 3 || dow == 5) && roll(8) > 0) {
      final id = 'w$n';
      final start = at(d, 17 + roll(3), roll(4) * 15);
      final top = roll(12) == 0;
      final sec = top ? 0 : (30 + roll(101)) * 60;
      events.add((
        start,
        SessionStart(
          sessionId: id,
          program: Programs.gzclp,
          day: 'A1',
          mode: top ? 'top' : 'program',
        ),
      ));
      events.add((start.plusSeconds(300), squat(id, 0, sets: top ? 6 : null)));
      final end = start.plusSeconds(top ? 600 : sec);
      events.add((
        end,
        SessionEnd(
          sessionId: id,
          program: Programs.gzclp,
          day: 'A1',
          startedAt: start.format(),
          durationSec: top ? 600 : sec,
        ),
      ));
    } else if (roll(9) == 0) {
      final when = at(d, 12);
      for (var i = 1; i <= 1 + roll(4); i++) {
        events.add((
          when,
          OneOff(
            id: 'o$n',
            exercise: 'push_up',
            setIndex: i,
            actualReps: 15,
            weight: 0,
          ),
        ));
      }
    }
    if (roll(5) < 2) {
      final sec = (5 + roll(36)) * 60;
      final end = at(d, 21, 30);
      events.add((
        end,
        StretchLogged(
          id: 'st$n',
          at: end.format(),
          routine: 'after_workout',
          durationSec: sec,
        ),
      ));
    }
    if ((dow == 6 || dow == 2) && roll(4) > 0) {
      final start = at(d, 8);
      final sec = (15 + roll(76)) * 60;
      events.add((
        start.plusSeconds(sec),
        CardioLogged(
          entryId: 'c$n',
          activity: 'running',
          name: 'Running',
          startedAt: start.format(),
          durationSec: sec,
        ),
      ));
    }
  }
  final kept = [
    for (final e in events)
      if (!e.$1.isAfter(now)) e,
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [
    for (final (i, (ts, event)) in kept.indexed)
      LogCodec.encode(Entry(i + 1, ts, event)),
  ];
}
