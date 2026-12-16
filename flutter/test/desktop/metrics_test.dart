import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/desktop/format.dart';
import 'package:repsilon/desktop/log.dart';
import 'package:repsilon/desktop/metrics.dart';
import 'package:repsilon/log/time.dart';

const _pacific = -8 * 3600 * 1000;

int _instant(int qt) => qt + _pacific;

Map<String, Object?> _asQt(Dashboard d, String status) => {
  'workouts': d.workouts,
  'weeks': [
    for (final w in d.weeks) {'t': dayMs(w), 'label': dayLabel(dayMs(w))},
  ],
  'strength': {
    'lifts': [
      for (final l in d.strength.lifts)
        {
          'id': l.id,
          'name': l.name,
          'points': [
            for (final p in l.points) {'t': p.t, 'v': p.v},
          ],
          'latest': l.latest,
          'ratio': l.ratio,
        },
    ],
    'gzclp': d.strength.gzclp,
    'cycle': d.strength.cycle,
    'custom': d.strength.custom,
  },
  'volume': [
    for (final v in d.volume)
      {
        'week': v.week,
        'lift': v.lift,
        'tier': v.tier,
        'reps': v.reps,
        'tonnage': v.tonnage,
      },
  ],
  'sessions': [
    for (final p in d.sessions) {'t': p.t, 'v': p.v},
  ],
  'perWeek': d.perWeek,
  'timeline': {
    'rows': [
      for (final r in d.timeline.rows)
        {
          'id': r.id,
          'name': r.name,
          'events': [
            for (final e in r.events)
              {
                't': e.t,
                'kind': e.kind,
                'tier': e.tier,
                'fromStage': e.fromStage,
                'toStage': e.toStage,
                'fromWeight': e.fromWeight,
                'toWeight': e.toWeight,
              },
          ],
        },
    ],
    'start': d.timeline.start,
    'end': d.timeline.end,
  },
  'rest': [
    for (final r in d.rest)
      {'tier': r.tier, 'n': r.n, 'actual': r.actual, 'target': r.target},
  ],
  'bodyWeight': [
    for (final p in d.bodyWeight) {'t': p.t, 'v': p.v, 'avg': p.avg},
  ],
  'cardio': {
    'minutes': d.cardioMinutes,
    'activities': [
      for (final a in d.activities)
        {
          'id': a.id,
          'name': a.name,
          'sessions': a.sessions,
          'minutes': a.minutes,
          'distanceM': a.distanceM,
        },
    ],
  },
  'water': [
    for (final p in d.water) {'t': p.t, 'v': p.v, 'avg': p.avg},
  ],
  'stretches': {
    'perWeek': d.stretchesPerWeek,
    'total': d.stretchesTotal,
    'routines': [
      for (final r in d.routines)
        {
          'id': r.id,
          'name': r.name,
          'sessions': r.sessions,
          'minutes': r.minutes,
        },
    ],
  },
  'status': status,
};

Object? _onLogClock(Object? qt, [String path = '']) => switch (qt) {
  Map<String, Object?> m => {
    for (final MapEntry(:key, :value) in m.entries)
      if (!const {'first', 'firstT', 'program'}.contains(key))
        key: _onLogClock(value, '$path/$key'),
  },
  List<Object?> l => [for (final v in l) _onLogClock(v, path)],
  int t
      when path.endsWith('/points/t') ||
          path.endsWith('/sessions/t') ||
          path.endsWith('/events/t') ||
          path == '/timeline/end' =>
    _instant(t),
  _ => qt,
};

void _same(Object? dart, Object? qt, String path) {
  switch ((dart, qt)) {
    case (Map<String, Object?> a, Map<String, Object?> b):
      expect(a.keys.toSet(), b.keys.toSet(), reason: path);
      for (final k in a.keys) {
        _same(a[k], b[k], '$path/$k');
      }
    case (List<Object?> a, List<Object?> b):
      expect(a.length, b.length, reason: path);
      for (var i = 0; i < a.length; i++) {
        _same(a[i], b[i], '$path/$i');
      }
    case (num a, num b):
      expect(a, closeTo(b, 1e-9 * (1 + b.abs())), reason: path);
    default:
      expect(dart, qt, reason: path);
  }
}

String _docExample() {
  final doc = File('../docs/log-format.md').readAsStringSync();
  return RegExp(r'```jsonl\n(.*?)```', dotAll: true).firstMatch(doc)![1]!;
}

T _find<T>(Iterable<T> rows, bool Function(T) test) => rows.firstWhere(test);

String _line(String json) => '$json\n';

void main() {
  test('Epley on 0.5 x 85 lb for 12 is the exact 59.5, rounded to 60', () {
    expect(epley(0.5 * 85, 12).round(), 60);
  });

  test('the fixture gives the Qt dashboard field for field', () {
    final log = parseLog(
      File('test/desktop/fixtures/fixture.jsonl').readAsStringSync(),
    );
    final qt = jsonDecode(
      File('test/desktop/fixtures/fixture.qt.json').readAsStringSync(),
    ) as Map<String, Object?>;
    _same(
      jsonDecode(
        jsonEncode(_asQt(dashboard(log), log.empty ? 'empty' : 'ready')),
      ),
      _onLogClock(qt),
      '',
    );
  });

  test('the doc example resolves as the doc says', () {
    final log = parseLog(_docExample());
    expect(log.sets, hasLength(7));
    final pushUp = log.sets.last;
    expect(
      (pushUp.session, pushUp.exercise, pushUp.tier, pushUp.reps),
      ('o1796657400', 'push_up', 'custom', 20),
    );
    expect(log.sets[0].rpe, 0);
    expect(log.sets[1].rpe, 8.5);
    expect(log.name('squat'), 'Squat');
    expect(log.name('leg_curl'), 'Leg curl');
    expect(log.bodyWeight.single.day.toString(), '2026-11-21');
    expect(log.bodyWeight.single.weight, 181.4);

    final d = dashboard(log);
    expect(d.workouts, 2);
    final lifts = d.strength.lifts;
    expect(lifts, hasLength(4));
    expect(
      _find(lifts, (l) => l.id == 'push_up').latest,
      closeTo(181.4 * 0.64 * (1 + 12 / 30), 1e-9),
    );
    expect(lifts.any((l) => l.id == 'pull_up'), isFalse);
    expect(_find(lifts, (l) => l.id == 'squat').latest, 215 * 33 / 30);
    expect(lifts.any((l) => l.id == 'handstand_press'), isTrue);
    final squat = _find(d.volume, (v) => v.lift == 'squat');
    expect(squat.reps, 6);
    expect(squat.tonnage, 210.0 * 3 + 215 * 3);
    expect(log.sets[2].exercise, 'seated_cable_row');
    expect(_find(d.volume, (v) => v.lift == 'other').tonnage, 100.0 * 15);
    expect(dayLabel(dayMs(d.weeks.first)), 'Nov 2');
    expect(d.rest.first, (tier: 't1', n: 2, actual: 190.0, target: 180.0));
    expect(d.sessions.first.v, 3120 / 60);
    expect(log.sets.where((s) => s.session == 's1796484600'), hasLength(2));
    expect(d.sessions, hasLength(2));

    expect(log.cardio, hasLength(2));
    expect(log.cardio[0].activity, 'basketball');
    expect(log.cardio[0].durationSec, 3900);
    expect(log.cardio[1].distanceM, 8047);
    expect(d.weeks, hasLength(6));
    expect(dayLabel(dayMs(d.weeks.last)), 'Dec 7');
    expect(d.cardioMinutes, [0.0, 0.0, (2490 + 3900) / 60, 0.0, 0.0, 0.0]);
    expect(d.perWeek.last, 0);
    expect(d.activities.first.name, 'Basketball');

    final rows = d.timeline.rows;
    expect(_find(rows, (r) => r.id == 'squat').events, isEmpty);
    expect(
      _find(rows, (r) => r.id == 'leg_curl').events.first.kind,
      'cycle_repeat',
    );
    expect(_find(rows, (r) => r.id == 'ohp').events, isEmpty);

    expect(log.water, isEmpty);
    expect(log.stretches.single.routine, 'evening');
    expect(d.water, isEmpty);
    expect(d.stretchesTotal, 1);
    expect(d.routines.first.name, 'Evening');
    expect(d.routines.first.minutes, 115 / 60);
  });

  test('every documented type is read or skipped, never both', () {
    final doc = File('../docs/log-format.md').readAsStringSync();
    final types = [
      for (final m in RegExp(
        r'^### `([a-z_]+)`$',
        multiLine: true,
      ).allMatches(doc))
        m[1]!,
    ];
    for (final t in types) {
      expect(
        readTypes.contains(t) != skippedTypes.contains(t),
        isTrue,
        reason: t,
      );
    }
    expect(types, hasLength(readTypes.length + skippedTypes.length));
  });

  test('a custom routine keeps its newest name, built-ins their own', () {
    final d = dashboard(
      parseLog(
        [
          '{"v":2,"seq":1,"ts":"2026-11-16T08:00:00-08:00","type":"stretch","id":"st1","at":"2026-11-16T08:00:00-08:00","routine":"limber-11","duration_sec":300,"moves":[]}',
          '{"v":2,"seq":2,"ts":"2026-11-17T08:00:00-08:00","type":"stretch","id":"st2","at":"2026-11-17T08:00:00-08:00","routine":"limber-11","duration_sec":30,"moves":[]}',
          '{"v":2,"seq":3,"ts":"2026-11-17T09:00:00-08:00","type":"stretch_routine_define","routine":"evening","name":"Evening","moves":[]}',
          '{"v":2,"seq":4,"ts":"2026-11-17T09:01:00-08:00","type":"stretch_routine_define","routine":"evening","name":"Night","moves":[]}',
          '{"v":2,"seq":5,"ts":"2026-11-18T20:00:00-08:00","type":"stretch","id":"st3","at":"2026-11-18T20:00:00-08:00","routine":"evening","duration_sec":600,"moves":[]}',
          '{"v":2,"seq":6,"ts":"2026-11-19T08:00:00-08:00","type":"stretch_routine_remove","routine":"evening"}',
        ].map(_line).join(),
      ),
    );
    expect(d.routines, hasLength(2));
    expect(d.routines[0].name, 'Limber 11');
    expect(d.routines[0].sessions, 2);
    expect(d.routines[1].name, 'Night');
  });

  test('only water is not an empty log', () {
    expect(
      parseLog(
        _line(
          '{"v":2,"seq":1,"ts":"2026-11-20T08:00:00-08:00","type":"water","id":"wt1","at":"2026-11-20T08:00:00-08:00","ml":500}',
        ),
      ).empty,
      isFalse,
    );
  });

  test('a partial last line and another version are skipped', () {
    const line =
        '{"v":2,"seq":1,"ts":"2026-11-21T07:02:00-08:00","type":"body_weight","entry_id":"w1","at":"2026-11-21T07:02:00-08:00","weight":180.0}';
    expect(parseLog(line).bodyWeight, isEmpty);
    expect(parseLog(_line(line)).bodyWeight, hasLength(1));
    expect(
      parseLog(_line(line.replaceFirst('"v":2', '"v":1'))).bodyWeight,
      isEmpty,
    );
  });

  test('an open cardio session is not counted', () {
    expect(
      parseLog(
        _line(
          '{"v":2,"seq":1,"ts":"2026-11-21T07:00:00-08:00","type":"cardio_start","entry_id":"c1","activity":"running","name":"Running"}',
        ),
      ).cardio,
      isEmpty,
    );
  });

  Lift lift(List<String> lines, String id) => _find(
    dashboard(parseLog(lines.map(_line).join())).strength.lifts,
    (l) => l.id == id,
  );

  bool hasLift(List<String> lines, String id) =>
      dashboard(parseLog(lines.map(_line).join())).strength.lifts
          .any((l) => l.id == id);

  test('a bodyweight move charts its effective load', () {
    final lines = [
      '{"v":2,"seq":1,"ts":"2026-11-20T07:00:00-08:00","type":"body_weight","entry_id":"w1","at":"2026-11-20T07:00:00-08:00","weight":180.0}',
      '{"v":2,"seq":2,"ts":"2026-11-20T17:00:00-08:00","type":"exercise_meta","exercise":"pull_up","bodyweight_factor":1.0}',
      '{"v":2,"seq":3,"ts":"2026-11-20T17:01:00-08:00","type":"session_start","session_id":"s1","program":"gzclp","day":"A1"}',
      '{"v":2,"seq":4,"ts":"2026-11-20T17:10:00-08:00","type":"set","session_id":"s1","exercise":"pull_up","tier":"t3","stage":"3x12","set_index":1,"target_reps":12,"actual_reps":10,"weight":0,"added_lb":20.0,"bodyweight_lb":180.0}',
      '{"v":2,"seq":5,"ts":"2026-11-20T17:20:00-08:00","type":"set","session_id":"s1","exercise":"dip","tier":"t3","stage":"3x12","set_index":1,"target_reps":12,"actual_reps":10,"weight":0,"added_lb":0.0}',
      '{"v":2,"seq":6,"ts":"2026-11-20T17:30:00-08:00","type":"session_end","session_id":"s1","program":"gzclp","day":"A1","started_at":"2026-11-20T17:01:00-08:00","duration_sec":1800}',
    ];
    final pullUp = lift(lines, 'pull_up');
    expect(pullUp.latest, 200 * 40 / 30);
    expect(pullUp.ratio, pullUp.latest / 180);
    final dip = lift(lines, 'dip');
    expect(dip.latest, 230.4);
    expect(dip.ratio, dip.latest / 180);
  });

  test('the estimate follows the log format definition', () {
    final lines = [
      '{"v":2,"seq":1,"ts":"2026-11-21T17:00:00-08:00","type":"session_start","session_id":"s1","program":"ppl","day":"push"}',
      '{"v":2,"seq":2,"ts":"2026-11-21T17:10:00-08:00","type":"set","session_id":"s1","exercise":"pull_up","tier":"t3","stage":"3x10","set_index":1,"target_reps":10,"actual_reps":5,"weight":45,"added_lb":45.0}',
      '{"v":2,"seq":3,"ts":"2026-11-21T17:30:00-08:00","type":"session_end","session_id":"s1","program":"ppl","day":"push","started_at":"2026-11-21T17:00:00-08:00","duration_sec":1800}',
      '{"v":2,"seq":4,"ts":"2026-11-22T07:00:00-08:00","type":"body_weight","entry_id":"w1","at":"2026-11-22T07:00:00-08:00","weight":180.0}',
      '{"v":2,"seq":5,"ts":"2026-11-23T17:00:00-08:00","type":"session_start","session_id":"s3","program":"ppl","day":"push"}',
      '{"v":2,"seq":6,"ts":"2026-11-23T17:10:00-08:00","type":"set","session_id":"s3","exercise":"squat","tier":"cycle","stage":"3x10","set_index":1,"target_reps":10,"actual_reps":1,"weight":300}',
      '{"v":2,"seq":7,"ts":"2026-11-23T17:10:00-08:00","type":"set","session_id":"s3","exercise":"bench","tier":"t2","stage":"3x10","set_index":1,"target_reps":10,"actual_reps":10,"weight":160}',
      '{"v":2,"seq":8,"ts":"2026-11-23T17:10:00-08:00","type":"set","session_id":"s3","exercise":"push_up","tier":"t3","stage":"3x10","set_index":1,"target_reps":10,"actual_reps":20,"weight":0,"added_lb":0.0,"bodyweight_lb":180.0}',
      '{"v":2,"seq":9,"ts":"2026-11-23T17:10:00-08:00","type":"set","session_id":"s3","exercise":"assisted_pull_up","tier":"t3","stage":"3x10","set_index":1,"target_reps":10,"actual_reps":8,"weight":40}',
      '{"v":2,"seq":10,"ts":"2026-11-23T17:30:00-08:00","type":"session_end","session_id":"s3","program":"ppl","day":"push","started_at":"2026-11-23T17:00:00-08:00","duration_sec":1800}',
    ];
    expect(lift(lines, 'squat').latest, 300.0);
    expect(lift(lines, 'bench').latest, 160 * 40 / 30);
    expect(lift(lines, 'push_up').latest, 161.28);
    expect(lift(lines, 'assisted_pull_up').latest, 140 * 38 / 30);
    expect(hasLift(lines, 'pull_up'), isFalse);
  });

  test('a one-sided set scores its lower side', () {
    expect(
      lift([
        '{"v":2,"seq":1,"ts":"2026-12-06T09:30:00-08:00","type":"set","session_id":"s1","exercise":"pistol_squat","tier":"custom","stage":"1x10","set_index":1,"target_reps":8,"actual_reps":8,"target_weight":0,"weight":25,"amrap":false,"added_lb":25.0,"bodyweight_lb":180.0,"left":10,"right":8}',
        '{"v":2,"seq":2,"ts":"2026-12-06T09:30:00-08:00","type":"session_end","session_id":"s1","program":"gzclp","day":"A1","started_at":"2026-12-06T09:25:00-08:00","duration_sec":300}',
      ], 'pistol_squat').latest,
      73796 / 300,
    );
  });

  test('a hold, even one logged before it was a hold, makes no estimate '
      'and no reps', () {
    for (final id in [
      'plank',
      'side_plank',
      'wall_sit',
      'dead_hang',
      'flexed_arm_hang',
      'l_sit',
      'hollow_hold',
      'superman_hold',
      'wall_handstand_hold',
      'glute_bridge_hold',
    ]) {
      final d = dashboard(
        parseLog(
          [
            '{"v":2,"seq":1,"ts":"2026-11-02T18:45:10-08:00","type":"set","session_id":"s1","exercise":"$id","tier":"custom","stage":"3x45","set_index":1,"target_reps":45,"actual_reps":45,"target_weight":0,"weight":25,"amrap":false,"added_lb":25.0,"bodyweight_lb":180.0}',
            '{"v":2,"seq":2,"ts":"2026-11-02T18:50:00-08:00","type":"session_end","session_id":"s1","program":"gzclp","day":"A1","started_at":"2026-11-02T18:40:00-08:00","duration_sec":600}',
          ].map(_line).join(),
        ),
      );
      expect(d.strength.lifts.any((l) => l.id == id), isFalse, reason: id);
      expect(_find(d.volume, (v) => v.lift == 'other').reps, 0, reason: id);
    }
  });

  test('assisted help counts against body weight whatever its sign', () {
    final lines = [
      '{"v":2,"seq":1,"ts":"2026-11-20T17:00:00-08:00","type":"exercise_meta","exercise":"band_pull","parent":"assisted_pull_up"}',
      '{"v":2,"seq":2,"ts":"2026-11-21T17:10:00-08:00","type":"set","session_id":"s1","exercise":"band_pull","tier":"t3","stage":"3x8","set_index":1,"target_reps":8,"actual_reps":8,"weight":40,"added_lb":40.0,"bodyweight_lb":180.0}',
      '{"v":2,"seq":3,"ts":"2026-11-21T17:10:00-08:00","type":"set","session_id":"s1","exercise":"assisted_pull_up","tier":"t3","stage":"3x8","set_index":1,"target_reps":8,"actual_reps":8,"weight":40,"added_lb":40.0,"bodyweight_lb":180.0}',
      '{"v":2,"seq":4,"ts":"2026-11-21T17:30:00-08:00","type":"session_end","session_id":"s1","program":"ppl","day":"pull","started_at":"2026-11-21T17:00:00-08:00","duration_sec":1800}',
    ];
    expect(lift(lines, 'band_pull').latest, 140 * 38 / 30);
    expect(lift(lines, 'assisted_pull_up').latest, 140 * 38 / 30);
  });

  test('a remap merges earlier lines into the built-in', () {
    final log = parseLog(
      [
        '{"v":2,"seq":1,"ts":"2026-11-20T07:00:00-08:00","type":"body_weight","entry_id":"w1","at":"2026-11-20T07:00:00-08:00","weight":180.0}',
        '{"v":2,"seq":2,"ts":"2026-11-20T17:00:00-08:00","type":"exercise_define","exercise":"pull_ups","name":"Pull ups","lower":false}',
        '{"v":2,"seq":3,"ts":"2026-11-20T17:01:00-08:00","type":"set","session_id":"s1","exercise":"pull_ups","tier":"t3","stage":"3x15+","set_index":1,"target_reps":15,"actual_reps":10,"target_weight":0,"weight":180,"amrap":false}',
        '{"v":2,"seq":4,"ts":"2026-11-20T17:30:00-08:00","type":"session_end","session_id":"s1","program":"gzclp","day":"A1","started_at":"2026-11-20T17:00:00-08:00","duration_sec":1800}',
        '{"v":2,"seq":5,"ts":"2026-11-24T09:00:00-08:00","type":"exercise_remap","from":"pull_ups","to":"pull_up","bodyweight":true}',
        '{"v":2,"seq":6,"ts":"2026-11-24T09:01:00-08:00","type":"exercise_define","exercise":"pull_ups","name":"Pull ups","lower":false}',
      ].map(_line).join(),
    );
    final set = log.sets.single;
    expect(set.exercise, 'pull_up');
    expect(set.weight, 0);
    expect(set.bodyweightLb, 180.0);
    expect(set.addedLb, isNotNull);
    expect(log.name('pull_ups'), 'Pull ups');
    expect(
      _find(dashboard(log).strength.lifts, (l) => l.id == 'pull_up').latest,
      180 * 40 / 30,
    );
  });

  test('a one-off counts toward stats and never as a workout, '
      'unlike the Qt app, which skipped it', () {
    final log = parseLog(
      [
        '{"v":2,"seq":1,"ts":"2026-11-20T17:00:00-08:00","type":"session_start","session_id":"s1","program":"gzclp","day":"A1"}',
        '{"v":2,"seq":2,"ts":"2026-11-20T17:10:00-08:00","type":"set","session_id":"s1","exercise":"squat","tier":"t1","stage":"5x3+","set_index":1,"target_reps":3,"actual_reps":5,"target_weight":200,"weight":200,"amrap":false}',
        '{"v":2,"seq":3,"ts":"2026-11-20T17:30:00-08:00","type":"session_end","session_id":"s1","program":"gzclp","day":"A1","started_at":"2026-11-20T17:00:00-08:00","duration_sec":1800}',
        '{"v":2,"seq":4,"ts":"2026-11-21T08:00:00-08:00","type":"one_off","id":"o1","exercise":"squat","set_index":1,"actual_reps":5,"weight":220}',
        '{"v":2,"seq":5,"ts":"2026-11-21T08:00:00-08:00","type":"one_off","id":"o1","exercise":"squat","set_index":2,"actual_reps":5,"weight":220}',
        '{"v":2,"seq":6,"ts":"2026-11-21T09:00:00-08:00","type":"one_off","id":"o1","exercise":"squat","set_index":2,"actual_reps":3,"weight":220}',
        '{"v":2,"seq":7,"ts":"2026-11-21T10:00:00-08:00","type":"one_off","id":"o2","exercise":"bench","set_index":1,"actual_reps":5,"weight":150}',
        '{"v":2,"seq":8,"ts":"2026-11-21T10:05:00-08:00","type":"one_off_clear","id":"o2"}',
      ].map(_line).join(),
    );
    final oneOff = [
      for (final s in log.sets)
        if (s.session == 'o1') (s.index, s.tier, s.reps, s.ts.epochSecond),
    ];
    final at = Stamp.parse('2026-11-21T08:00:00-08:00').epochSecond;
    expect(oneOff, [(1, 'custom', 5, at), (2, 'custom', 3, at)]);
    expect(log.sets.any((s) => s.exercise == 'bench'), isFalse);

    final d = dashboard(log);
    expect(d.workouts, 1);
    expect(d.perWeek.fold(0, (a, b) => a + b), 1);
    expect(d.sessions, hasLength(1));
    expect(
      _find(d.strength.lifts, (l) => l.id == 'squat').latest,
      220 * 35 / 30,
    );
    final custom = _find(
      d.volume,
      (v) => v.lift == 'squat' && v.tier == 'custom',
    );
    expect((custom.reps, custom.tonnage), (8, 1760.0));
    expect(d.volume.any((v) => v.lift == 'bench'), isFalse);
  });

  test('a remap reads a one-off as a set', () {
    final log = parseLog(
      [
        '{"v":2,"seq":1,"ts":"2026-11-21T08:00:00-08:00","type":"one_off","id":"o1","exercise":"pull_ups","set_index":1,"actual_reps":8,"weight":180}',
        '{"v":2,"seq":2,"ts":"2026-11-24T09:00:00-08:00","type":"exercise_remap","from":"pull_ups","to":"pull_up","bodyweight":true}',
      ].map(_line).join(),
    );
    final set = log.sets.single;
    expect(
      (set.exercise, set.weight, set.bodyweightLb, set.addedLb),
      ('pull_up', 0, 180.0, 0.0),
    );
  });

  test('water sums per day, cleared entries dropped', () {
    final log = parseLog(
      [
        '{"v":2,"seq":1,"ts":"2026-11-20T08:00:00-08:00","type":"water","id":"wt1","at":"2026-11-20T08:00:00-08:00","ml":500}',
        '{"v":2,"seq":2,"ts":"2026-11-20T12:00:00-08:00","type":"water","id":"wt2","at":"2026-11-20T12:00:00-08:00","ml":750}',
        '{"v":2,"seq":3,"ts":"2026-11-20T14:00:00-08:00","type":"water","id":"wt3","at":"2026-11-20T14:00:00-08:00","ml":250}',
        '{"v":2,"seq":4,"ts":"2026-11-20T14:05:00-08:00","type":"water_clear","id":"wt3"}',
        '{"v":2,"seq":5,"ts":"2026-11-21T09:00:00-08:00","type":"water","id":"wt4","at":"2026-11-21T09:00:00-08:00","ml":1000}',
      ].map(_line).join(),
    );
    expect(log.water, hasLength(3));
    expect([for (final p in dashboard(log).water) p.v], [1250.0, 1000.0]);
  });

  test('stretching counts per week, cleared sessions dropped', () {
    final log = parseLog(
      [
        '{"v":2,"seq":1,"ts":"2026-11-16T08:00:00-08:00","type":"stretch","id":"st1","at":"2026-11-16T08:00:00-08:00","routine":"morning","duration_sec":300,"moves":["neck","chest"]}',
        '{"v":2,"seq":2,"ts":"2026-11-18T20:00:00-08:00","type":"stretch","id":"st2","at":"2026-11-18T20:00:00-08:00","routine":"evening","duration_sec":600,"moves":["hamstring","quad"]}',
        '{"v":2,"seq":3,"ts":"2026-11-19T20:00:00-08:00","type":"stretch","id":"st3","at":"2026-11-19T20:00:00-08:00","routine":"discarded","duration_sec":600,"moves":[]}',
        '{"v":2,"seq":4,"ts":"2026-11-19T20:05:00-08:00","type":"stretch_clear","id":"st3"}',
      ].map(_line).join(),
    );
    expect(log.stretches, hasLength(2));
    expect(log.stretches.first.routine, 'morning');
    final d = dashboard(log);
    expect(d.stretchesTotal, 2);
    expect(d.stretchesPerWeek.last, 2);
  });

  test('a line that is not JSON, or has no readable time, is skipped', () {
    final log = parseLog(
      [
        'not json',
        '[1,2]',
        '{"v":2,"seq":1,"ts":"yesterday","type":"water","id":"wt1","at":"yesterday","ml":500}',
        '{"v":2,"seq":2,"ts":"2026-11-21T09:00:00-08:00","type":"water","id":"wt2","at":"2026-11-21T09:00:00-08:00","ml":1000}',
      ].map(_line).join(),
    );
    expect([for (final w in log.water) w.id], ['wt2']);
  });
}
