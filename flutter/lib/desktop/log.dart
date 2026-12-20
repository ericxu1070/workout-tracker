import 'dart:convert';

import '../log/time.dart';
import '../log/builtins.dart';

/// A set as the dashboard reads it: [ts] is when it was first logged and
/// [order] the seq of its first line, so a correction keeps both.
final class DeskSet {
  const DeskSet({
    required this.session,
    required this.exercise,
    required this.tier,
    required this.index,
    required this.reps,
    required this.weight,
    required this.amrap,
    required this.rest,
    required this.restTarget,
    required this.rpe,
    required this.addedLb,
    required this.bodyweightLb,
    required this.ts,
    required this.order,
  });

  final String session;
  final String exercise;
  final String tier;
  final int index;
  final int reps;
  final int weight;
  final bool amrap;
  final int rest;
  final int restTarget;
  final double rpe;
  final double? addedLb;
  final double? bodyweightLb;
  final Stamp ts;
  final int order;
}

final class DeskSession {
  DeskSession(this.id, this.program, this.start, this.durationSec, this.quick);

  final String id;
  final String program;
  Stamp start;
  int durationSec;
  final bool quick;
  int sets = 0;
}

typedef Progression = ({
  String session,
  String exercise,
  String tier,
  String kind,
  String fromStage,
  String toStage,
  int fromWeight,
  int toWeight,
  Stamp ts,
});

typedef DayWeight = ({Day day, double weight});

typedef CardioEntry = ({
  String id,
  String activity,
  String name,
  Stamp start,
  int durationSec,
  int distanceM,
});

typedef Meta = ({double factor, String parent});

typedef WaterEntry = ({String id, Stamp at, int ml});

typedef StretchEntry = ({String id, String routine, Stamp at, int durationSec});

/// The log as the dashboard reads it (ADR 30): ended sessions by start, sets
/// by first log time, one weigh-in per day, and cardio, water and stretches
/// by time.
final class DeskLog {
  var builtins = const Builtins();
  final names = <String, String>{};
  final meta = <String, Meta>{};
  final routineNames = <String, String>{};
  final sets = <DeskSet>[];
  final sessions = <DeskSession>[];
  final events = <Progression>[];
  final bodyWeight = <DayWeight>[];
  final cardio = <CardioEntry>[];
  final water = <WaterEntry>[];
  final stretches = <StretchEntry>[];

  String name(String exercise) {
    final named = names[exercise];
    if (named != null) return named;
    final pretty = exercise.replaceAll('_', ' ');
    return pretty.isEmpty
        ? pretty
        : pretty[0].toUpperCase() + pretty.substring(1);
  }

  bool get empty =>
      sessions.isEmpty &&
      bodyWeight.isEmpty &&
      events.isEmpty &&
      cardio.isEmpty &&
      water.isEmpty &&
      stretches.isEmpty;
}

const readTypes = {
  'exercise_define',
  'session_start',
  'session_end',
  'session_edit',
  'set',
  'set_clear',
  'progression',
  'body_weight',
  'body_weight_clear',
  'cardio',
  'cardio_clear',
  'exercise_meta',
  'water',
  'water_clear',
  'stretch',
  'stretch_clear',
  'stretch_routine_define',
  'exercise_remap',
  'one_off',
  'one_off_clear',
};

const skippedTypes = {
  'program_start',
  'program',
  'increments',
  'program_define',
  'program_remove',
  'day_exercises',
  'exercise_swap',
  'stretch_routine_remove',
  'cardio_start',
  'food_estimate',
  'session_discard',
};

typedef _Obj = Map<String, Object?>;

String _str(Object? v) => v is String ? v : '';

int _int(Object? v, [int fallback = 0]) => switch (v) {
  int i => i,
  double d when d.isFinite && d == d.truncateToDouble() => d.toInt(),
  _ => fallback,
};

double _num(Object? v) => v is num ? v.toDouble() : 0;

bool _bool(Object? v) => v == true;

Stamp? _time(Object? v) => v is String ? Stamp.tryParse(v) : null;

bool _remap(_Obj o, _Obj r) {
  final from = _str(r['from']);
  final to = _str(r['to']);
  final type = _str(o['type']);
  if ((type == 'exercise_define' || type == 'exercise_meta') &&
      _str(o['exercise']) == from) {
    return false;
  }
  if (_str(o['parent']) == from) o['parent'] = to;
  if (_str(o['exercise']) != from) return true;
  o['exercise'] = to;
  if ((type == 'set' || type == 'one_off') &&
      _bool(r['bodyweight']) &&
      !o.containsKey('added_lb') &&
      !o.containsKey('bodyweight_lb')) {
    if (_int(o['weight']) > 0) o['bodyweight_lb'] = _int(o['weight']);
    o['added_lb'] = 0;
    o['weight'] = 0;
  }
  return true;
}

String _slot(String session, String exercise, String tier) =>
    '$session\x1f$exercise\x1f$tier';

String _setKey(_Obj o) =>
    '${_slot(_str(o['session_id']), _str(o['exercise']), _str(o['tier']))}'
    '\x1f${_int(o['set_index'])}';

List<_Obj> _objects(String text) {
  final lines = text.split('\n')..removeLast();
  final objects = <_Obj>[];
  for (final line in lines) {
    if (line.trim().isEmpty) continue;
    final Object? o;
    try {
      o = jsonDecode(line);
    } on FormatException {
      continue;
    }
    if (o is! _Obj || _int(o['v']) != 2) continue;
    if (!readTypes.contains(_str(o['type']))) continue;
    objects.add(o);
  }
  final indexed = objects.indexed.toList()
    ..sort((a, b) {
      final c = _int(a.$2['seq']).compareTo(_int(b.$2['seq']));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final (_, o) in indexed) o];
}

/// Reads the log's [text]: the last split piece is an append in progress
/// and is dropped, each remap rewrites only the lines before it, and a line
/// whose time cannot be read is skipped.
DeskLog parseLog(String text) {
  var objects = _objects(text);
  for (var i = 0; i < objects.length; i++) {
    if (objects[i]['type'] != 'exercise_remap') continue;
    final r = objects[i];
    final kept = [
      for (var j = 0; j < objects.length; j++)
        if (j >= i || _remap(objects[j], r)) objects[j],
    ];
    i -= objects.length - kept.length;
    objects = kept;
  }

  final log = DeskLog()
    ..builtins = Builtins.of([
      for (final o in objects)
        if (o['type'] == 'exercise_define') _str(o['exercise']),
    ]);
  final sets = <String, DeskSet>{};
  final loggedSlots = <String>{};
  final weighIns = <String, _Obj>{};
  final ended = <String, DeskSession>{};
  final quick = <String>{};
  final cardio = <String, CardioEntry>{};
  final water = <String, WaterEntry>{};
  final stretches = <String, StretchEntry>{};
  final oneOffs = <String, ({Stamp start, Map<int, DeskSet> sets})>{};

  for (final o in objects) {
    switch (_str(o['type'])) {
      case 'exercise_define':
        log.names[_str(o['exercise'])] = _str(o['name']);
      case 'exercise_meta':
        log.meta[_str(o['exercise'])] = (
          factor: o.containsKey('bodyweight_factor')
              ? _num(o['bodyweight_factor'])
              : -1.0,
          parent: _str(o['parent']),
        );
      case 'set':
        final key = _setKey(o);
        final session = _str(o['session_id']);
        final exercise = _str(o['exercise']);
        final tier = _str(o['tier']);
        loggedSlots.add(_slot(session, exercise, tier));
        final previous = sets[key];
        final ts = previous?.ts ?? _time(o['ts']);
        if (ts == null) continue;
        sets[key] = DeskSet(
          session: session,
          exercise: exercise,
          tier: tier,
          index: _int(o['set_index']),
          reps: log.builtins.hold(exercise) ? 0 : _int(o['actual_reps']),
          weight: _int(o['weight']),
          amrap: _bool(o['amrap']),
          rest: _int(o['rest_sec'], -1),
          restTarget: _int(o['rest_target_sec'], -1),
          rpe: _num(o['rpe']),
          addedLb: o.containsKey('added_lb') ? _num(o['added_lb']) : null,
          bodyweightLb: o.containsKey('bodyweight_lb')
              ? _num(o['bodyweight_lb'])
              : null,
          ts: ts,
          order: previous?.order ?? _int(o['seq']),
        );
      case 'set_clear':
        sets.remove(_setKey(o));
      case 'one_off':
        final id = _str(o['id']);
        final entry = oneOffs[id];
        final start = entry?.start ?? _time(o['ts']);
        if (start == null) continue;
        final exercise = _str(o['exercise']);
        final index = _int(o['set_index']);
        final entrySets = entry?.sets ?? {};
        entrySets[index] = DeskSet(
          session: id,
          exercise: exercise,
          tier: 'custom',
          index: index,
          reps: log.builtins.hold(exercise) ? 0 : _int(o['actual_reps']),
          weight: _int(o['weight']),
          amrap: false,
          rest: -1,
          restTarget: -1,
          rpe: 0,
          addedLb: o.containsKey('added_lb') ? _num(o['added_lb']) : null,
          bodyweightLb: o.containsKey('bodyweight_lb')
              ? _num(o['bodyweight_lb'])
              : null,
          ts: start,
          order: entrySets[index]?.order ?? _int(o['seq']),
        );
        oneOffs[id] = (start: start, sets: entrySets);
      case 'one_off_clear':
        oneOffs.remove(_str(o['id']));
      case 'session_start':
        if (o['mode'] == 'quick') quick.add(_str(o['session_id']));
      case 'session_end':
        final id = _str(o['session_id']);
        final start = _time(o['started_at']);
        if (start == null) continue;
        ended[id] = DeskSession(
          id,
          _str(o['program']),
          start,
          _int(o['duration_sec']),
          quick.contains(id),
        );
      case 'session_edit':
        final s = ended[_str(o['session_id'])];
        if (s == null) continue;
        s.durationSec = _int(o['duration_sec']);
        if (o.containsKey('started_at')) {
          s.start = _time(o['started_at']) ?? s.start;
        }
      case 'progression':
        final ts = _time(o['ts']);
        if (ts == null) continue;
        log.events.add((
          session: _str(o['session_id']),
          exercise: _str(o['exercise']),
          tier: _str(o['tier']),
          kind: _str(o['kind']),
          fromStage: _str(o['from_stage']),
          toStage: _str(o['to_stage']),
          fromWeight: _int(o['from_weight']),
          toWeight: _int(o['to_weight']),
          ts: ts,
        ));
      case 'body_weight':
        weighIns[_str(o['entry_id'])] = o;
      case 'body_weight_clear':
        weighIns.remove(_str(o['entry_id']));
      case 'cardio':
        final id = _str(o['entry_id']);
        final start = _time(o['started_at']);
        if (start == null) continue;
        cardio[id] = (
          id: id,
          activity: _str(o['activity']),
          name: _str(o['name']),
          start: start,
          durationSec: _int(o['duration_sec']),
          distanceM: _int(o['distance_m']),
        );
      case 'cardio_clear':
        cardio.remove(_str(o['entry_id']));
      case 'water':
        final id = _str(o['id']);
        final at = _time(o['at']);
        if (at == null) continue;
        water[id] = (id: id, at: at, ml: _int(o['ml']));
      case 'water_clear':
        water.remove(_str(o['id']));
      case 'stretch':
        final id = _str(o['id']);
        final at = _time(o['at']);
        if (at == null) continue;
        stretches[id] = (
          id: id,
          routine: _str(o['routine']),
          at: at,
          durationSec: _int(o['duration_sec']),
        );
      case 'stretch_clear':
        stretches.remove(_str(o['id']));
      case 'stretch_routine_define':
        log.routineNames[_str(o['routine'])] = _str(o['name']);
    }
  }

  for (final MapEntry(:key, :value) in oneOffs.entries) {
    ended[key] = DeskSession(key, '', value.start, 0, true);
    for (final s in value.sets.values) {
      sets['one_off\x1f$key\x1f${s.index}'] = s;
    }
  }

  for (final s in sets.values) {
    final session = ended[s.session];
    if (session == null) continue;
    log.sets.add(s);
    session.sets++;
  }
  log.sets.sort((a, b) => a.order.compareTo(b.order));

  final leftSlots = {
    for (final s in log.sets) _slot(s.session, s.exercise, s.tier),
  };
  log.events.removeWhere((e) {
    final k = _slot(e.session, e.exercise, e.tier);
    return e.session.isNotEmpty &&
        loggedSlots.contains(k) &&
        !leftSlots.contains(k);
  });

  int byTime(Stamp a, Stamp b) => a.epochSecond.compareTo(b.epochSecond);
  log.sessions.addAll(
    ended.values.toList()..sort((a, b) => byTime(a.start, b.start)),
  );
  log.cardio.addAll(
    cardio.values.toList()..sort((a, b) => byTime(a.start, b.start)),
  );
  log.water.addAll(water.values.toList()..sort((a, b) => byTime(a.at, b.at)));
  log.stretches.addAll(
    stretches.values.toList()..sort((a, b) => byTime(a.at, b.at)),
  );

  final earliest = <Day, Stamp>{};
  final dayWeight = <Day, double>{};
  for (final o in weighIns.values) {
    final at = _time(o['at']);
    if (at == null) continue;
    final seen = earliest[at.date];
    if (seen == null || at.epochSecond < seen.epochSecond) {
      earliest[at.date] = at;
      dayWeight[at.date] = _num(o['weight']);
    }
  }
  log.bodyWeight.addAll(
    [
      for (final MapEntry(:key, :value) in dayWeight.entries)
        (day: key, weight: value),
    ]..sort((a, b) => a.day.compareTo(b.day)),
  );
  return log;
}
