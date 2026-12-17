import '../engine/program.dart';
import '../engine/programs.dart';
import '../log/events.dart';
import '../log/time.dart';

const _offset = -8 * 3600;

/// A made-up GZCLP lifter's log, [weeks] weeks up to [now], as the lines a
/// log file holds: workouts on Monday, Wednesday and Friday evenings (calf
/// raises added to every fourth), a weigh-in, water and two meal photos a
/// day, stretching on Tuesday and Thursday and a run on Saturday. Nothing after [now] is written. With
/// [trainedToday] a workout starts two hours before [now]. No line comes from
/// a real log.
List<String> demoLog(Stamp now, {int weeks = 4, bool trainedToday = false}) {
  final today = now.toLocalDate();
  final first = today.monday.minusDays(7 * (weeks - 1));
  final events = <(Stamp, Event)>[];
  Stamp at(Day d, int hour, [int minute = 0]) =>
      Stamp(d, hour * 3600 + minute * 60, _offset);

  events.add((
    at(first.minusDays(1), 9),
    const ProgramStart(
      fiveRm: {'squat': 225, 'bench': 165, 'deadlift': 275, 'ohp': 105},
      program: Programs.gzclp,
    ),
  ));
  final days = Programs.of(Programs.gzclp).days;
  var workout = 0;
  void lift(Stamp start) {
    final day = days[workout % days.length];
    final id = 'w$workout';
    final bump = 5 * (workout ~/ days.length);
    events.add((
      start,
      SessionStart(sessionId: id, program: Programs.gzclp, day: day.id),
    ));
    var t = start;
    for (final slot in [
      ...day.slots,
      if (workout % 4 == 0) const Slot('calf_raise', Tier.t3),
    ]) {
      final (sets, reps, base) = switch (slot.tier.id) {
        't1' => (5, 3, 165),
        't2' => (3, 10, 115),
        _ => (3, 15, 60),
      };
      final weight = base + bump;
      for (var i = 0; i < sets; i++) {
        t = t.plusSeconds(slot.tier.defaultRestSec + 45);
        events.add((
          t,
          SetLogged(
            sessionId: id,
            exercise: slot.ex,
            tier: slot.tier.id,
            stage: '${sets}x$reps',
            setIndex: i,
            targetReps: reps,
            actualReps: i == sets - 1 && slot.tier.id == 't1' ? reps + 2 : reps,
            targetWeight: weight,
            weight: weight,
            amrap: i == sets - 1 && slot.tier.id != 't2',
          ),
        ));
      }
    }
    final end = t.plusSeconds(120);
    events.add((
      end,
      SessionEnd(
        sessionId: id,
        program: Programs.gzclp,
        day: day.id,
        startedAt: start.format(),
        durationSec: Stamp.secondsBetween(start, end),
      ),
    ));
    workout++;
  }

  for (var d = first; !d.isAfter(today); d = d.plusDays(1)) {
    final n = d.epochDay - first.epochDay;
    final weighIn = at(d, 7, 10);
    events
      ..add((
        weighIn,
        BodyWeightLogged(
          entryId: 'bw$n',
          at: weighIn.format(),
          weight: 184.6 - n * 0.1 + (n % 3) * 0.3,
        ),
      ))
      ..addAll([
        for (final (i, hour) in [8, 12, 16].indexed)
          (
            at(d, hour),
            WaterLogged(id: 'water$n-$i', at: at(d, hour).format(), ml: 500),
          ),
      ]);
    for (final (i, (hour, label, low, high)) in [
      (8, 'oatmeal and berries', 350, 500),
      (19, 'salmon and potatoes', 600, 850),
    ].indexed) {
      final meal = at(d, hour, 30);
      events.add((
        meal,
        FoodEstimate(
          meal: '${photoName(meal)}.jpg',
          label: label,
          kcalLow: low,
          kcalHigh: high,
          confirmed: i == 0,
        ),
      ));
    }
    switch (d.dayOfWeek) {
      case 1 || 3 || 5 when d != today:
        lift(at(d, 18));
      case 2 || 4:
        events.add((
          at(d, 21),
          StretchLogged(
            id: 'stretch$n',
            at: at(d, 21).format(),
            routine: 'after_workout',
            durationSec: 600,
          ),
        ));
      case 6:
        events.add((
          at(d, 9, 30),
          CardioLogged(
            entryId: 'run$n',
            activity: 'running',
            name: 'Running',
            startedAt: at(d, 9).format(),
            durationSec: 1800,
            distanceM: 5000,
            rpe: 6,
          ),
        ));
    }
  }
  if (trainedToday) lift(now.plusSeconds(-2 * 3600));
  final kept = [
    for (final e in events)
      if (!e.$1.isAfter(now)) e,
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [
    for (final (i, (ts, event)) in kept.indexed)
      LogCodec.encode(Entry(i + 1, ts, event)),
  ];
}

String _two(int n) => '$n'.padLeft(2, '0');

/// A meal photo's name for [at], as the camera writes it.
String photoName(Stamp at) {
  final d = at.toLocalDate();
  final o = at.offset.abs() ~/ 60;
  return '${d.year}${_two(d.month)}${_two(d.day)}T'
      '${_two(at.hour)}${_two(at.minute)}${_two(at.second)}'
      '${at.offset < 0 ? '-' : '+'}${_two(o ~/ 60)}${_two(o % 60)}';
}
