import 'dart:convert';
import 'dart:math' as math;

import '../engine/activities.dart';
import '../engine/cycle.dart';
import '../engine/plates.dart';
import '../engine/program.dart';
import '../engine/programs.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/store.dart';
import '../log/time.dart';
import '../log/water.dart';
import '../settings/prefs.dart';
import '../stretch/stretch_moves.dart';
import '../stretch/stretch_routine.dart';
import 'demo_log.dart';

/// US Pacific time's offset on [d]: daylight time from the second Sunday
/// of March to the first Sunday of November.
int pacific(Day d) {
  Day sunday(int month, int nth) {
    final first = Day(d.year, month, 1);
    return first.plusDays((7 - first.dayOfWeek) % 7 + 7 * (nth - 1));
  }

  return !d.isBefore(sunday(3, 2)) && d.isBefore(sunday(11, 1))
      ? -7 * 3600
      : -8 * 3600;
}

/// The custom program the play history builds and runs for eight weeks.
const playSplit = 'Upper lower 4x';

/// The custom stretch routine the play history builds.
const playRoutine = 'Hips and hamstrings';

/// A made-up lifter's year up to [now] (ADR 84), as the lines the app
/// writes: every tap goes through [Commands] on a [Store], so progression,
/// a failed stage, a reset, a deload and a custom program's cycles come out
/// as the app would write them. The first weeks hold the session shapes
/// older versions wrote (no mode, `open`, `quick`). Nothing after [now] is
/// written and no line comes from a real log.
List<String> playLog(Stamp now, {int Function(Day) offsetOf = pacific}) {
  final p = _Play(now, offsetOf);
  final today = now.toLocalDate();
  for (var d = today.minusDays(364); !d.isAfter(today); d = d.plusDays(1)) {
    p.day(d, d.epochDay - today.epochDay + 364);
  }
  return const LineSplitter().convert(utf8.decode(p.store.bytes));
}

final class _Play {
  _Play(this.now, this.offsetOf);

  final Stamp now;
  final int Function(Day) offsetOf;
  final rand = math.Random(84);
  var store = Store();
  final cap = <String, double>{};
  var trained = 0;
  var lastLift = 0;
  var swapped = false;
  var cleared = false;
  var duped = false;

  AppState get s => store.state;

  static final rests = {
    for (final t in Tier.values) t: Prefs.restDefaults[t.id]!,
  };

  Stamp at(Day d, int hour, [int minute = 0]) =>
      Stamp(d, hour * 3600 + minute * 60, offsetOf(d));

  bool chance(double p) => rand.nextDouble() < p;

  void tap(Stamp t, List<Event> Function(AppState) build) {
    if (!t.isAfter(now)) store.dispatch(t, build);
  }

  void raw(Stamp t, Map<String, Object?> line) {
    if (t.isAfter(now)) return;
    final json = jsonEncode({
      'v': 2,
      'seq': s.lastSeq + 1,
      'ts': t.format(),
      ...line,
    });
    store = Store([...store.bytes, ...javaUtf8('$json\n')]);
  }

  void day(Day d, int n) {
    final week = n ~/ 7;
    final dow = d.dayOfWeek;
    final holiday =
        (d.month == 12 && d.day >= 22) || (d.month == 1 && d.day <= 2);
    final lapse = week >= 26 && week < 29;
    if (n == 0) {
      tap(
        at(d, 10),
        (_) => Commands.setup({
          Lift.squat: 185,
          Lift.bench: 145,
          Lift.deadlift: 225,
          Lift.ohp: 95,
        }, Programs.gzclp),
      );
    }
    if (!lapse || chance(0.2)) {
      if (chance(0.85)) weighIn(d, n);
      if (n == 80) {
        final typo = at(d, 7, 12);
        tap(typo, (s) => Commands.logBodyWeight(s, null, typo, 197.4));
      }
      if (n == 81) {
        tap(
          at(d, 7, 30),
          (s) => Commands.clearBodyWeight(
            s,
            s.bodyWeights.keys.firstWhere((k) => s.bodyWeights[k]!.lb > 190),
          ),
        );
      }
    }
    if (!lapse && chance(0.75)) water(d);
    if (!lapse && chance(0.6)) meals(d);
    if (n == 70) {
      tap(
        at(d, 20),
        (s) => Commands.newStretchRoutine(s, playRoutine, [
          for (final id in [
            'hips_pigeon',
            'hamstrings_seated_single',
            'hips_kneeling_lunge',
            'hamstrings_legs_up_wall',
          ])
            ?StretchMoves.of(id),
        ]),
      );
    }
    if (n == 231) splitDefine(d);
    if (n == 238) choose(d, s.customPrograms.keys.single);
    if (n == 294) choose(d, Programs.gzclp);
    final custom = s.programId != Programs.gzclp;
    final liftDay = custom ? const {1, 2, 4, 5} : const {1, 3, 5};
    if (n > 0 && !holiday && !lapse && liftDay.contains(dow) && chance(0.92)) {
      if (n > 60 && n - lastLift > 14) deload(d);
      if (n < 21) {
        legacy(d, n);
      } else if (dow == 5 && !custom && chance(0.2)) {
        top(d);
      } else {
        workout(d, n);
      }
      if (chance(0.5)) stretch(at(d, 19, 40), StretchRoutines.idAfterWorkout);
      lastLift = n;
    }
    if (n == 9) openSession(d);
    if (n == 16) quickSession(d);
    if (n >= 21 && !lapse && dow <= 5 && chance(0.18)) oneOff(d);
    if ((dow == 7 && week.isEven) || (lapse && chance(0.35))) home(d);
    if ((dow == 2 || dow == 4) && chance(0.4)) {
      stretch(at(d, 21), chance(0.5) ? 'desk-reset' : 'bedtime-wind-down');
    }
    if (dow == 7 && n > 70 && chance(0.6)) {
      stretch(at(d, 17), s.customStretches.keys.single);
    }
    if (dow == 6 && !lapse && chance(0.8)) run(d, n);
    if (dow == 7 && chance(0.4)) walk(d);
    if (n == 315) liveRide(d);
  }

  void weighIn(Day d, int n) {
    final t = at(d, 7, 5 + rand.nextInt(20));
    final trend = 184 - 8 * (1 - math.exp(-n / 150)) + 1.5 * math.sin(n / 40);
    final lb = trend + (rand.nextDouble() - 0.5) * 1.6;
    tap(t, (s) => Commands.logBodyWeight(s, null, t, lb));
  }

  void water(Day d) {
    for (final hour in [9, 12, 15, 18].where((_) => chance(0.7))) {
      final t = at(d, hour, rand.nextInt(50));
      final ml = [250, 350, 500, 750][rand.nextInt(4)];
      tap(t, (s) => WaterLog.logWater(s, ml, t));
    }
  }

  static const _breakfasts = [
    ('oatmeal with banana', 320, 450),
    ('greek yogurt and granola', 280, 400),
    ('eggs and toast', 380, 520),
  ];
  static const _lunches = [
    ('chicken rice bowl', 550, 750),
    ('turkey sandwich', 450, 620),
    ('burrito', 700, 950),
  ];
  static const _dinners = [
    ('salmon and potatoes', 600, 850),
    ('pasta with meat sauce', 650, 900),
    ('stir fry with tofu', 500, 700),
    ('steak and salad', 600, 800),
  ];

  void meals(Day d) {
    for (final (hour, menu) in [
      (8, _breakfasts),
      (12, _lunches),
      (20, _dinners),
    ]) {
      if (!chance(0.8)) continue;
      final t = at(d, hour, 10 + rand.nextInt(40));
      final (label, low, high) = menu[rand.nextInt(menu.length)];
      final confirmed = chance(0.6);
      tap(
        t,
        (_) => [
          FoodEstimate(
            meal: '${photoName(t)}.jpg',
            label: label,
            kcalLow: low,
            kcalHigh: high,
            confirmed: confirmed,
          ),
        ],
      );
    }
  }

  void stretch(Stamp t, String routine) {
    if (t.isAfter(now)) return;
    final r = StretchRoutines.of(routine, s, t.toLocalDate());
    final moves = chance(0.8) ? r.moves : r.moves.take(r.moves.length - 1);
    tap(
      t,
      (_) => [
        StretchLogged(
          id: 'st${t.epochSecond}',
          at: t.format(),
          routine: r.id,
          durationSec: math.max(moves.fold(0, (a, m) => a + m.holdSec), 1),
          moves: [for (final m in moves) m.id],
        ),
      ],
    );
  }

  void run(Day d, int n) {
    final start = at(d, 8, 30 + rand.nextInt(20));
    final km = 4 + (n ~/ 60) + rand.nextInt(3);
    final sec = km * (360 - (n ~/ 6).clamp(0, 40)) + rand.nextInt(120);
    final rpe = 6 + rand.nextInt(3) / 2;
    final end = start.plusSeconds(sec + 600);
    tap(
      end,
      (s) => Commands.logCardio(
        s,
        null,
        const Activity('running', 'Running'),
        start,
        sec,
        km * 1000,
        rpe,
        null,
        end,
      ),
    );
    if (!duped && n >= 100) {
      duped = true;
      tap(
        end,
        (s) => Commands.logCardio(
          s,
          null,
          const Activity('running', 'Running'),
          start.plusSeconds(60),
          sec,
          km * 1000,
          null,
          null,
          end,
        ),
      );
      tap(
        end.plusSeconds(30),
        (s) => Commands.clearCardio(s, s.cardio.keys.last),
      );
    }
  }

  void walk(Day d) {
    final start = at(d, 15, rand.nextInt(30));
    final sec = 1800 + rand.nextInt(4) * 600;
    final end = start.plusSeconds(sec + 300);
    final notes = chance(0.3) ? 'Around the lake' : null;
    tap(
      end,
      (s) => Commands.logCardio(
        s,
        null,
        const Activity('walking', 'Walking'),
        start,
        sec,
        sec ~/ 900 * 1200,
        null,
        notes,
        end,
      ),
    );
  }

  void liveRide(Day d) {
    final start = at(d, 10);
    final end = start.plusSeconds(3600 + 600);
    tap(
      start,
      (s) =>
          Commands.startCardio(s, const Activity('cycling', 'Cycling'), start),
    );
    tap(end, (s) => Commands.stopCardio(s, end, 4200, 32000, 7, 'Hills'));
  }

  void home(Day d) {
    var t = at(d, 11);
    for (final (name, sets, reps, right) in [
      ('Diamond push-up', 3, 8 + trained ~/ 30, null),
      ('Bodyweight squat', 3, 20, null),
      ('Plank', 3, 45 + trained ~/ 10, null),
      ('Single-leg calf raise', 3, 15, 14),
      ('Side plank', 2, 30, 25),
    ]) {
      if (!chance(0.8)) continue;
      t = t.plusSeconds(300);
      final at = t;
      tap(
        at,
        (s) => Commands.quickLog(s, name, sets, reps, 0, at, right: right),
      );
    }
  }

  void oneOff(Day d) {
    final t = at(d, 12, 30);
    final (name, reps, weight) = [
      ('Barbell curl', 10, 55),
      ('Face pull', 15, 40),
      ('Pull-up', 6, 0),
      ('Hammer curl', 12, 30),
    ][rand.nextInt(4)];
    tap(t, (s) => Commands.quickLog(s, name, 3, reps, weight, t));
  }

  void splitDefine(Day d) {
    final t = at(d, 20);
    tap(t, (s) => Commands.copySplit(s, 'upper_lower', playSplit));
    final id = s.customPrograms.keys.single;
    tap(
      t.plusSeconds(60),
      (s) =>
          Commands.setWave(s, id, 'upper_a', 'bench', const Wave(5, [8, 6, 5])),
    );
    tap(
      t.plusSeconds(90),
      (s) => Commands.removeSplitExercise(s, id, 'lower_b', 'leg_extension'),
    );
  }

  void choose(Day d, String id) {
    tap(at(d, 17, 50), (s) => Commands.chooseProgram(s, id));
  }

  void deload(Day d) {
    final t = at(d, 17, 55);
    for (final day in s.program.days) {
      for (final ex in s.exercisesOf(day)) {
        if (ex.weight case final w?
            when ex.tier != Tier.t3 && !ex.tier.cyclic) {
          tap(t, (s) => Commands.editWeight(s, ex, _round5(w * 0.85)));
        }
      }
    }
  }

  static int _round5(double w) => (w / 5).round() * 5;

  double _cap(Exercise ex) => cap[ex.id] ??= switch (s.fiveRm[ex.id]) {
    final five? => five * 7 / 6,
    _ => (ex.weight ?? _guess(ex)) * 1.55,
  };

  int _guess(Exercise ex) => switch (ex.id) {
    'lat_pulldown' || 'seated_cable_row' || 'barbell_row' => 85,
    'dumbbell_row' || 'incline_db_press' => 40,
    'calf_raise' || 'leg_curl' || 'leg_extension' => 70,
    'leg_press' => 180,
    'romanian_deadlift' => 135,
    'lateral_raise' || 'hammer_curl' => 15,
    'tricep_pushdown' || 'face_pull' => 35,
    'barbell_curl' => 50,
    _ => s.fiveRm[ex.id] != null ? _round5(s.fiveRm[ex.id]! * 0.6) : 45,
  };

  int _reps(Exercise ex, int weight, int set) {
    if (weight <= 0) return ex.scheme.reps;
    final fresh = 30 * (_cap(ex) / weight - 1) * (1 - 0.05 * (set - 1));
    final got = (fresh + rand.nextInt(3) - 1).floor();
    return got < 1 ? 1 : got;
  }

  void _ready(Stamp t) {
    for (Exercise? ex; (ex = Commands.missingWeight(s)) != null;) {
      final e = ex!;
      final w = Commands.estimate(s, e, Plates()) ?? _guess(e);
      tap(t, (s) => Commands.startingWeight(s, e, w));
    }
  }

  void workout(Day d, int n) {
    var t = at(d, 18);
    if (t.plusSeconds(5400).isAfter(now)) return;
    _ready(t);
    tap(t, (s) => Commands.start(s, t));
    final a = s.active;
    if (a == null) return;
    for (final ex in s.exercises(a.program, a.day)) {
      var exercise = ex;
      if (!swapped && n >= 105 && ex.id == 'lat_pulldown') {
        swapped = true;
        tap(t, (s) => Commands.swap(s, ex, 'Seated cable row'));
        exercise = s.performed(ex);
      }
      final weight = exercise.weight ?? _guess(exercise);
      for (var i = 1; i <= exercise.scheme.sets; i++) {
        t = t.plusSeconds(
          90 + rand.nextInt(90) + (ex.tier == Tier.t1 ? 90 : 0),
        );
        final avail = _reps(exercise, weight, i);
        final reps = exercise.scheme.amrap && i == exercise.scheme.sets
            ? avail
            : math.min(avail, exercise.scheme.reps);
        final at = t;
        final e = exercise;
        if (!cleared && n >= 56 && i == 2) {
          cleared = true;
          tap(
            at,
            (s) => Commands.logSet(s, e, i, reps, weight + 50, at, rests),
          );
          tap(at.plusSeconds(20), (s) => Commands.clearSet(s, e, i));
        }
        tap(at, (s) => Commands.logSet(s, e, i, reps, weight, at, rests));
      }
    }
    _end(t.plusSeconds(240));
  }

  void top(Day d) {
    final t = at(d, 18);
    if (t.plusSeconds(3600).isAfter(now)) return;
    _ready(t);
    tap(t, (s) => Commands.startTop(s, t));
    final a = s.active;
    if (a == null) return;
    for (final ex in s.exercises(a.program, a.day)) {
      final weight = ex.weight ?? _guess(ex);
      final reps = math.min(_reps(ex, weight, 1), ex.scheme.reps + 2);
      tap(
        t,
        (s) => Commands.logSet(
          s,
          ex,
          1,
          reps,
          weight,
          t,
          rests,
          sets: ex.scheme.sets,
        ),
      );
    }
    final a2 = s.active!;
    final sec = Commands.topDurationSec([
      for (final x in a2.sets.values) x.event,
    ]);
    _end(t.plusSeconds(sec), top: sec);
  }

  void _end(Stamp t, {int? top}) {
    final a = s.active!;
    final pending = Commands.pendingFiveRm(s);
    final five = pending == null ? null : _round5(_cap(pending) * 6 / 7);
    tap(
      t,
      (s) =>
          top != null ? Commands.endTop(s, t, top) : Commands.end(s, t, five),
    );
    trained++;
    for (final ex in s.exercises(a.program, a.day)) {
      cap[ex.id] = _cap(ex) * (1 + 0.006 * math.exp(-trained / 60) + 0.0015);
    }
  }

  void legacy(Day d, int n) {
    workout(d, n);
    final bytes = utf8.decode(store.bytes);
    store = Store(
      javaUtf8(
        bytes.replaceFirst(
          RegExp(r',"mode":"program","counts":true(?=\})'),
          '',
          bytes.lastIndexOf('"type":"session_start"'),
        ),
      ),
    );
  }

  void openSession(Day d) {
    final start = at(d, 10);
    const id = 'open1';
    raw(start, {
      'type': 'session_start',
      'session_id': id,
      'program': Programs.gzclp,
      'day': s.nextDay.id,
      'mode': 'open',
      'counts': false,
    });
    var t = start;
    for (final (i, (ex, reps, extra)) in [
      ('pull_up', 6, {'bodyweight_lb': 183.0}),
      ('pull_up', 5, {'bodyweight_lb': 183.0}),
      ('plank', 0, {'seconds': 45, 'target_seconds': 45}),
    ].indexed) {
      t = t.plusSeconds(180);
      raw(t, {
        'type': 'set',
        'session_id': id,
        'exercise': ex,
        'tier': 't3',
        'stage': '3x15+',
        'set_index': i,
        'target_reps': reps,
        'actual_reps': reps,
        'target_weight': 0,
        'weight': 0,
        'amrap': false,
        ...extra,
      });
    }
    raw(t.plusSeconds(120), {
      'type': 'session_end',
      'session_id': id,
      'program': Programs.gzclp,
      'day': s.nextDay.id,
      'started_at': start.format(),
      'duration_sec': Stamp.secondsBetween(start, t.plusSeconds(120)),
      'counts': false,
    });
  }

  void quickSession(Day d) {
    final t = at(d, 12, 15);
    const id = 'quick1';
    final day = s.nextDay.id;
    raw(t, {
      'type': 'session_start',
      'session_id': id,
      'program': Programs.gzclp,
      'day': day,
      'mode': 'quick',
      'counts': false,
    });
    for (var i = 0; i < 3; i++) {
      raw(t, {
        'type': 'set',
        'session_id': id,
        'exercise': 'barbell_curl',
        'tier': 't3',
        'stage': '3x15+',
        'set_index': i,
        'target_reps': 10,
        'actual_reps': 10,
        'target_weight': 45,
        'weight': 45,
        'amrap': false,
      });
    }
    raw(t, {
      'type': 'session_end',
      'session_id': id,
      'program': Programs.gzclp,
      'day': day,
      'started_at': t.format(),
      'duration_sec': 300,
      'counts': false,
    });
  }
}
