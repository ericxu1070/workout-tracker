import 'dart:convert';
import 'dart:io';

import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/plates.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/json.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/stretch/stretch_moves.dart';
import 'package:test/test.dart';

typedef Args = Map<String, Object?>;

final epoch = Stamp.parse('1970-01-01T00:00:00Z');

extension on Args {
  String str(String k) => this[k]! as String;
  String? strOrNull(String k) => this[k] as String?;
  int integer(String k) => this[k]! as int;
  int? intOrNull(String k) => this[k] as int?;
  double dbl(String k) => (this[k]! as num).toDouble();
  double? dblOrNull(String k) => (this[k] as num?)?.toDouble();
  Args obj(String k) => this[k]! as Args;
  List<Object?> list(String k) => this[k]! as List<Object?>;
}

Exercise _exercise(Args o) => Exercise(
  o.str('id'),
  o.str('name'),
  Tier.of(o.str('tier'))!,
  Scheme(o.integer('sets'), o.integer('reps'), o['amrap']! as bool),
  o.intOrNull('weight'),
  week: o.intOrNull('week'),
  swappedFrom: o.strOrNull('swappedFrom'),
  wave: o['wave'] == null ? null : _wave(o.obj('wave')),
);

Wave _wave(Args o) =>
    Wave(o.integer('sets'), [for (final r in o.list('reps')) r! as int]);

Map<Tier, int> _rest(Args a) => {
  for (final MapEntry(:key, :value) in a.obj('rest').entries)
    Tier.of(key)!: value! as int,
};

Activity _activity(Args o) => Activity(o.str('id'), o.str('name'));

Deletion _deletion(Args o) => switch (o.str('kind')) {
  'workout' => WorkoutDeletion(o.str('id')),
  'exercise' => ExerciseDeletion(o.str('id'), o.str('exercise'), o.str('tier')),
  'cardio' => CardioDeletion(o.str('id')),
  _ => WeighInDeletion(o.str('id')),
};

Plates _plates(Args? o) => o == null
    ? Plates()
    : Plates(
        bar: o.integer('bar'),
        pairs: {
          for (final MapEntry(:key, :value) in o.obj('pairs').entries)
            double.parse(key): value! as int,
        },
      );

String render(Object? v) => switch (v) {
  null => 'null',
  final String s => quote(s),
  final bool b => '$b',
  final int n => '$n',
  final double x => doubleToString(x),
  final List<Object?> l => '[${l.map(render).join(',')}]',
  final Args m =>
    '{${[for (final MapEntry(:key, :value) in m.entries) '${quote(key)}:${render(value)}'].join(',')}}',
  _ => throw ArgumentError(v),
};

Event _raw(Args o, Stamp at) => LogCodec.decode(
  '{"v":2,"seq":0,"ts":${quote(at.format())},${render(o).substring(1)}',
)!.event;

Args ex(Exercise e) => {
  'id': e.id,
  'name': e.name,
  'tier': e.tier.id,
  'sets': e.scheme.sets,
  'reps': e.scheme.reps,
  'amrap': e.scheme.amrap,
  'weight': e.weight,
  'week': e.week,
  'swappedFrom': e.swappedFrom,
  'wave': e.wave == null ? null : {'sets': e.wave!.sets, 'reps': e.wave!.reps},
};

final class ScriptRunner {
  ScriptRunner([List<int> bytes = const []]) : store = Store(bytes);

  Store store;
  (String, void Function(Stamp))? _undo;

  AppState get state => store.state;

  void restart([List<int>? bytes]) => store = Store(bytes ?? store.bytes);

  (String, Object?) run(Args step) {
    final at = Stamp.parse(step.str('at'));
    final a = (step['args'] as Args?) ?? const {};
    final s = state;
    void d(List<Event> Function(AppState) build) => store.dispatch(at, build);
    final cmd = step.str('cmd');
    Object? result;
    switch (cmd) {
      case 'setup':
        d(
          (it) => it.started
              ? const []
              : Commands.setup({
                  for (final MapEntry(:key, :value) in a.obj('fiveRm').entries)
                    Lift.of(key)!: value! as int,
                }, a.str('program')),
        );
      case 'merge':
        d(Commands.merge);
      case 'chooseProgram':
        d((it) => Commands.chooseProgram(it, a.str('id')));
      case 'setIncrements':
        d(
          (it) => Commands.setIncrements(
            it,
            Increments(
              a.integer('upper'),
              a.integer('lower'),
              a.integer('bump'),
            ),
          ),
        );
      case 'startingWeight':
        d(
          (it) => Commands.startingWeight(
            it,
            _exercise(a.obj('ex')),
            a.integer('weight'),
          ),
        );
      case 'start':
        d((it) => Commands.start(it, at));
      case 'startAdapt':
        if (Commands.missingWeight(s) == null) {
          d((st) {
            final adapt = st.adaptSessionStartEvents(st.nextDay);
            return [
              ...adapt,
              ...Commands.start(
                adapt.fold(st, (x, e) => x.apply(Entry(0, at, e))),
                at,
              ),
            ];
          });
        }
      case 'logSet':
        d(
          (it) => Commands.logSet(
            it,
            _exercise(a.obj('ex')),
            a.integer('setIndex'),
            a.integer('reps'),
            a.integer('weight'),
            at,
            _rest(a),
            rpe: a.dblOrNull('rpe'),
            sets: a.intOrNull('sets'),
            right: a.intOrNull('right'),
          ),
        );
      case 'quickLog':
        d(
          (it) => Commands.quickLog(
            it,
            a.str('name'),
            a.integer('sets'),
            a.integer('reps'),
            a.intOrNull('weight'),
            at,
            right: a.intOrNull('right'),
          ),
        );
      case 'clearSet':
        final e = _exercise(a.obj('ex'));
        final i = a.integer('setIndex');
        final saved =
            s.active?.sets[(exercise: e.id, tier: e.tier, setIndex: i)];
        d((it) => Commands.clearSet(it, e, i));
        if (saved != null) {
          _undo = ('restoreSet', (_) => store.restoreSet(saved));
        }
      case 'delete':
        final t = _deletion(a);
        final run = t is CardioDeletion ? s.cardio[t.id] : null;
        final before = t is WeighInDeletion ? s.bodyWeights[t.id] : null;
        d((it) => Commands.delete(it, t));
        if (run != null) {
          _undo = (
            'restoreCardio',
            (now) =>
                store.dispatch(now, (it) => Commands.restoreCardio(it, run)),
          );
        }
        if (before != null) {
          _undo = (
            'undoBodyWeight',
            (now) => store.dispatch(
              now,
              (it) => Commands.undoBodyWeight(it, before.id, before),
            ),
          );
        }
      case 'editWeight':
        d(
          (it) => Commands.editWeight(
            it,
            _exercise(a.obj('ex')),
            a.integer('weight'),
          ),
        );
      case 'end':
        d((it) => Commands.end(it, at, a.intOrNull('newFiveRm')));
      case 'startTop':
        d((it) => Commands.startTop(it, at));
      case 'endTop':
        d((it) => Commands.endTop(it, at, a.integer('durationSec')));
      case 'editSession':
        final started = a.strOrNull('startedAt');
        d(
          (it) => Commands.editSession(
            it,
            a.str('id'),
            a.integer('durationSec'),
            started == null ? null : Stamp.parse(started),
          ),
        );
      case 'addExercise':
        d((st) {
          final day = st.program.day(a.str('day'));
          return day == null
              ? const []
              : Commands.addExercise(st, st.program, day, a.str('name'));
        });
      case 'swap':
        d((it) => Commands.swap(it, _exercise(a.obj('ex')), a.str('name')));
      case 'removeExercise':
        d((st) {
          final day = st.program.day(a.str('day'));
          return day == null
              ? const []
              : Commands.removeExercise(st, st.program, day, a.str('id'));
        });
      case 'copySplit':
        d((it) => Commands.copySplit(it, a.str('from'), a.str('name')));
      case 'deleteSplit':
        d((it) => Commands.deleteSplit(it, a.str('id')));
      case 'renameSplit':
        d((it) => Commands.renameSplit(it, a.str('id'), a.str('name')));
      case 'addDay':
        d((it) => Commands.addDay(it, a.str('id'), a.str('title')));
      case 'renameDay':
        d(
          (it) =>
              Commands.renameDay(it, a.str('id'), a.str('day'), a.str('title')),
        );
      case 'removeDay':
        d((it) => Commands.removeDay(it, a.str('id'), a.str('day')));
      case 'moveDay':
        d(
          (it) => Commands.moveDay(
            it,
            a.str('id'),
            a.integer('from'),
            a.integer('to'),
          ),
        );
      case 'addSplitExercise':
        d(
          (it) => Commands.addSplitExercise(
            it,
            a.str('id'),
            a.str('day'),
            a.str('name'),
          ),
        );
      case 'removeSplitExercise':
        d(
          (it) => Commands.removeSplitExercise(
            it,
            a.str('id'),
            a.str('day'),
            a.str('ex'),
          ),
        );
      case 'moveSplitExercise':
        d(
          (it) => Commands.moveSplitExercise(
            it,
            a.str('id'),
            a.str('day'),
            a.integer('from'),
            a.integer('to'),
          ),
        );
      case 'setWave':
        d(
          (it) => Commands.setWave(
            it,
            a.str('id'),
            a.str('day'),
            a.str('ex'),
            _wave(a.obj('wave')),
          ),
        );
      case 'setAll':
        d((it) => Commands.setAll(it, a.str('id'), _wave(a.obj('wave'))));
      case 'newStretchRoutine':
        d(
          (st) => Commands.newStretchRoutine(st, a.str('name'), [
            for (final m in a.list('moves').cast<Args>())
              StretchMoves.of(m.str('move'))!
                  .copyWith(holdSec: m.integer('holdSec')),
          ]),
        );
      case 'renameStretchRoutine':
        d(
          (it) => Commands.renameStretchRoutine(it, a.str('id'), a.str('name')),
        );
      case 'addStretchMove':
        d((it) => Commands.addStretchMove(it, a.str('id'), a.str('move')));
      case 'removeStretchMove':
        d(
          (it) =>
              Commands.removeStretchMove(it, a.str('id'), a.integer('index')),
        );
      case 'moveStretchMove':
        d(
          (it) => Commands.moveStretchMove(
            it,
            a.str('id'),
            a.integer('from'),
            a.integer('to'),
          ),
        );
      case 'setStretchHold':
        d(
          (it) => Commands.setStretchHold(
            it,
            a.str('id'),
            a.integer('index'),
            a.integer('sec'),
          ),
        );
      case 'deleteStretchRoutine':
        d((it) => Commands.deleteStretchRoutine(it, a.str('id')));
      case 'logBodyWeight':
        d((st) {
          final events = Commands.logBodyWeight(
            st,
            a.strOrNull('id'),
            Stamp.parse(a.str('at')),
            a.dbl('lb'),
          );
          final w = events.whereType<BodyWeightLogged>().firstOrNull;
          if (w != null) {
            final before = st.bodyWeights[w.entryId];
            _undo = (
              'undoBodyWeight',
              (now) => store.dispatch(
                now,
                (it) => Commands.undoBodyWeight(it, w.entryId, before),
              ),
            );
          }
          return events;
        });
      case 'clearBodyWeight':
        final id = a.str('id');
        final before = s.bodyWeights[id];
        if (before != null) {
          d((it) => Commands.clearBodyWeight(it, id));
          _undo = (
            'undoBodyWeight',
            (now) => store.dispatch(
              now,
              (it) => Commands.undoBodyWeight(it, id, before),
            ),
          );
        }
      case 'startCardio':
        d((it) => Commands.startCardio(it, _activity(a.obj('activity')), at));
      case 'stopCardio':
        d(
          (it) => Commands.stopCardio(
            it,
            at,
            a.integer('durationSec'),
            a.intOrNull('distanceM'),
            a.dblOrNull('rpe'),
            a.strOrNull('notes'),
          ),
        );
      case 'logCardio':
        d(
          (it) => Commands.logCardio(
            it,
            a.strOrNull('id'),
            _activity(a.obj('activity')),
            Stamp.parse(a.str('startedAt')),
            a.integer('durationSec'),
            a.intOrNull('distanceM'),
            a.dblOrNull('rpe'),
            a.strOrNull('notes'),
            at,
          ),
        );
      case 'clearCardio':
        d((it) => Commands.clearCardio(it, a.str('id')));
      case 'undoBodyWeight':
        final b = a['before'] as Args?;
        d(
          (st) => Commands.undoBodyWeight(
            st,
            a.str('id'),
            b == null
                ? null
                : BodyWeight(
                    a.str('id'),
                    Stamp.parse(b.str('at')),
                    b.dbl('lb'),
                  ),
          ),
        );
      case 'restoreCardio':
        final act = a.obj('activity');
        d(
          (it) => Commands.restoreCardio(
            it,
            Cardio(
              a.str('id'),
              act.str('id'),
              act.str('name'),
              Stamp.parse(a.str('startedAt')),
              a.integer('durationSec'),
              distanceM: a.intOrNull('distanceM'),
              rpe: a.dblOrNull('rpe'),
              notes: a.strOrNull('notes'),
            ),
          ),
        );
      case 'undo':
        _undo?.$2(at);
      case 'event':
        d((_) => [_raw(a.obj('event'), at)]);
      case 'missingWeight':
        result = _exOrNull(Commands.missingWeight(s));
      case 'restSec':
        result = Commands.restSec(
          Tier.of(a.str('tier'))!,
          a.integer('reps'),
          _rest(a),
        );
      case 'setWeight':
        result = Commands.setWeight(
          s,
          _exercise(a.obj('ex')),
          a.integer('setIndex'),
        );
      case 'reps':
        result = Commands.reps(s, _exercise(a.obj('ex')));
      case 'pendingFiveRm':
        result = _exOrNull(Commands.pendingFiveRm(s));
      case 'lastTop':
        final top = Commands.lastTop(s, a.str('exercise'));
        result = top == null ? null : LogCodec.encode(Entry(0, epoch, top));
      case 'topDurationSec':
        result = Commands.topDurationSec(
          s.active?.sets.values.map((l) => l.event) ?? const [],
        );
      case 'suggestWeight':
        result = Commands.suggestWeight(
          s,
          a.str('exercise'),
          a.integer('reps'),
        );
      case 'upcoming':
        result = [
          for (final (day, list) in Commands.upcoming(s, a.integer('n')))
            {'day': day.id, 'exercises': list.map(ex).toList()},
        ];
      case 'dayList':
        final p = s.programOf(a.str('program'));
        final day = p.day(a.str('day'));
        result = day == null ? null : Commands.dayList(s, p, day);
      case 'estimate':
        result = Commands.estimate(
          s,
          _exercise(a.obj('ex')),
          _plates(a['plates'] as Args?),
        );
      case 'recentActivities':
        result = [
          for (final x in Commands.recentActivities(s, a.integer('n')))
            {'id': x.id, 'name': x.name},
        ];
      default:
        throw ArgumentError('unknown command $cmd');
    }
    if (cmd != 'undo') return (cmd, result);
    final name = _undo?.$1 ?? 'undo';
    _undo = null;
    return (name, result);
  }

  static Args? _exOrNull(Exercise? e) => e == null ? null : ex(e);
}

const queries = {
  'missingWeight',
  'restSec',
  'setWeight',
  'reps',
  'pendingFiveRm',
  'lastTop',
  'topDurationSec',
  'suggestWeight',
  'upcoming',
  'dayList',
  'estimate',
  'recentActivities',
};

List<Args> steps(File script) =>
    ((jsonDecode(script.readAsStringSync()) as Args)['steps']! as List<Object?>)
        .cast<Args>();

/// Plays [script] and returns what differs from the Kotlin run: each step's
/// line count and query result, then the log bytes, first line first.
/// [restartAt] reloads the store from its bytes; [kotlinAt] reloads it from
/// the Kotlin log's lines up to that step instead. A [restarted] Kotlin log is
/// what Kotlin wrote restarted there, when that is not [kotlin].
List<String> play(
  File script,
  List<int> kotlin, {
  int restartAt = -1,
  int kotlinAt = -1,
  List<int>? restarted,
  void Function(List<int>)? write,
  Map<int, Object?> expect = const {},
  Map<int, Object?>? got,
}) {
  final all = steps(script);
  final runner = ScriptRunner();
  final wrong = <String>[];
  var lines = 0;
  for (final (i, step) in all.indexed) {
    if (i == restartAt) runner.restart();
    if (i == kotlinAt) runner.restart(_prefix(kotlin, lines));
    final before = runner.state.lastSeq;
    final (_, result) = runner.run(step);
    final cmd = step['cmd']! as String;
    if (restarted != null && i >= restartAt && i >= kotlinAt) {
      continue;
    } else if (queries.contains(cmd)) {
      got?[i] = result;
      final want = expect.containsKey(i) ? expect[i] : step['expect'];
      if (jsonEncode(result) != jsonEncode(want)) {
        wrong.add('step $i $cmd: ${jsonEncode(result)}');
      }
    } else {
      final n = runner.state.lastSeq - before;
      if (n != step['n']) wrong.add('step $i $cmd wrote $n, not ${step['n']}');
      lines += n;
    }
    if (wrong.length > 3) break;
  }
  final mine = runner.store.bytes;
  write?.call(mine);
  kotlin = restarted ?? kotlin;
  final a = const LineSplitter().convert(
    utf8.decode(mine, allowMalformed: true),
  );
  final b = const LineSplitter().convert(
    utf8.decode(kotlin, allowMalformed: true),
  );
  for (var i = 0; i < a.length || i < b.length; i++) {
    final x = i < a.length ? a[i] : '<none>';
    final y = i < b.length ? b[i] : '<none>';
    if (x != y) {
      wrong.add('line ${i + 1}\n  dart:   $x\n  kotlin: $y');
      break;
    }
  }
  if (wrong.isEmpty && !_same(mine, kotlin)) wrong.add('bytes differ');
  return wrong;
}

/// The rules a script the port changes on purpose may be changed by
/// (ADR 60).
const rules = {'gzclp_total_reps', 'one_sided_hold'};

/// A script the port changes on purpose (ADR 60), from
/// `changed/NNNN.json` beside it: the [rules] that change it, and the lines
/// (1-based) and query results Dart writes in place of Kotlin's.
typedef Changed = ({
  List<String> rules,
  Map<int, String> lines,
  Map<int, Object?> steps,
});

File _changedFile(File script) =>
    File('${script.parent.path}/changed/${script.uri.pathSegments.last}');

Changed? changedOf(File script) {
  final f = _changedFile(script);
  if (!f.existsSync()) return null;
  final j = jsonDecode(f.readAsStringSync()) as Args;
  return (
    rules: j.list('rules').cast<String>(),
    lines: {
      for (final MapEntry(:key, :value) in j.obj('lines').entries)
        int.parse(key): value! as String,
    },
    steps: {
      for (final MapEntry(:key, :value) in j.obj('steps').entries)
        int.parse(key): value,
    },
  );
}

/// [kotlin] with [changed]'s lines in place of Kotlin's.
List<int> patched(List<int> kotlin, Changed? changed) {
  if (changed == null || changed.lines.isEmpty) return kotlin;
  final out = <int>[];
  var start = 0;
  for (var n = 1; start < kotlin.length; n++) {
    final end = kotlin.indexOf(0x0a, start);
    final stop = end < 0 ? kotlin.length : end + 1;
    final line = changed.lines[n];
    out.addAll(
      line == null ? kotlin.sublist(start, stop) : utf8.encode('$line\n'),
    );
    start = stop;
  }
  return out;
}

/// Why [dart] may stand in for [kotlin] at the same place in [log] under
/// [rules]; null when no rule explains it. A progression after one the rule
/// changed for the same exercise, in [moved], starts from another
/// prescription or strength estimate, so it may differ too.
String? explained(
  Args dart,
  Args kotlin,
  List<String> rules,
  List<Args> log,
  Set<Object?> moved,
) {
  if (dart['type'] != kotlin['type']) return null;
  switch (dart.str('type')) {
    case 'progression'
        when rules.contains('gzclp_total_reps') &&
            dart['exercise'] == kotlin['exercise'] &&
            dart['tier'] == kotlin['tier'] &&
            moved.contains(dart['exercise']):
      return 'gzclp_total_reps';
    case 'progression' when rules.contains('gzclp_total_reps'):
      final same = ['exercise', 'tier', 'from_stage', 'from_weight'];
      if (same.any((k) => dart[k] != kotlin[k]) ||
          !{'stage_change', 'reset'}.contains(kotlin['kind']) ||
          dart['kind'] != 'weight_increase') {
        return null;
      }
      final stage = dart.str('from_stage');
      final [sets, reps] = stage
          .replaceAll('+', '')
          .split('x')
          .map(int.parse)
          .toList();
      final done = <int, int>{
        for (final l in log)
          if (l['type'] == 'set' &&
              l['session_id'] == dart['session_id'] &&
              l['exercise'] == dart['exercise'] &&
              l['tier'] == dart['tier'] &&
              l.integer('set_index') <= sets)
            l.integer('set_index'): l.integer('actual_reps'),
      };
      final total = done.values.fold(0, (a, b) => a + b);
      final short = done.length < sets || done.values.any((r) => r < reps);
      return total >= sets * reps && short ? 'gzclp_total_reps' : null;
    case 'stretch_routine_define' when rules.contains('one_sided_hold'):
      final a = dart.list('moves').cast<Args>();
      final b = kotlin.list('moves').cast<Args>();
      if (jsonEncode({...dart, 'moves': null}) !=
              jsonEncode({...kotlin, 'moves': null}) ||
          a.length != b.length) {
        return null;
      }
      for (final (i, m) in a.indexed) {
        if (m['move'] != b[i]['move']) return null;
        if (m['hold_sec'] == b[i]['hold_sec']) continue;
        final move = StretchMoves.of(m.str('move'));
        if (move == null ||
            !move.isUnilateral ||
            m['hold_sec'] != move.holdSec ||
            move.holdSec != 60) {
          return null;
        }
      }
      return 'one_sided_hold';
  }
  return null;
}

List<int> _prefix(List<int> bytes, int lines) {
  var end = 0;
  for (var n = 0; n < lines; n++) {
    end = bytes.indexOf(0x0a, end) + 1;
  }
  return bytes.sublist(0, end);
}

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

void main() {
  final full = Platform.environment['ORACLE_SCRIPTS'];
  final dir = Directory(full ?? '../oracle/scripts');
  final scripts = [
    for (final f in dir.listSync().whereType<File>())
      if (f.path.endsWith('.json')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));

  List<int> kotlinOnly(File script) =>
      File('${script.path}l').readAsBytesSync();
  List<int> kotlin(File script) =>
      patched(kotlinOnly(script), changedOf(script));

  if (Platform.environment['CHANGED_SCRIPTS'] == 'write') {
    for (final s in scripts) {
      final c = changedOf(s);
      if (c == null) continue;
      late List<int> mine;
      final got = <int, Object?>{};
      play(s, kotlinOnly(s), write: (b) => mine = b, got: got);
      final a = logLines(mine);
      final b = logLines(kotlinOnly(s));
      final all = steps(s);
      _changedFile(s).writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert({
          'rules': c.rules,
          'lines': {for (var i = 0; i < a.length; i++)
            if (i >= b.length || a[i] != b[i]) '${i + 1}': a[i]},
          'steps': {for (final MapEntry(:key, :value) in got.entries)
            if (jsonEncode(value) != jsonEncode(all[key]['expect'])) '$key': value},
        })}\n',
      );
    }
  }

  test('the sample is all here', () {
    expect(scripts.length, full == null ? 200 : greaterThan(0));
  });

  test('a torn last line is dropped, and a log no line of which decodes '
      'starts over', () {
    final log = kotlin(scripts.first);
    final torn = Store([...log, ...utf8.encode('{"v":2,"seq":')]);
    expect(torn.bytes, log);
    expect(torn.state.lastSeq, Store(log).state.lastSeq);
    final junk = Store(utf8.encode('not json\n{"v":2}\n'));
    expect(junk.bytes, isEmpty);
    junk.dispatch(epoch, (s) => Commands.logBodyWeight(s, null, epoch, 180));
    expect(
      utf8.decode(junk.bytes),
      '{"v":2,"seq":1,"ts":"1970-01-01T00:00:00Z","type":"body_weight",'
      '"entry_id":"w0","at":"1970-01-01T00:00:00Z","weight":180.0}\n',
    );
  });

  test('every Kotlin line encodes back to itself', () {
    final wrong = <String>[];
    for (final s in scripts) {
      for (final line in logLines(kotlin(s))) {
        final e = LogCodec.decode(line);
        if (e == null || LogCodec.encode(e) != line) wrong.add(line);
      }
    }
    expect(wrong, isEmpty);
  });

  test('each script writes the bytes Kotlin wrote', () {
    final wrong = <String, List<String>>{};
    for (final s in scripts) {
      final w = play(
        s,
        kotlin(s),
        expect: changedOf(s)?.steps ?? const {},
        write: full == null
            ? null
            : (b) => File('${dir.path}/dart/${s.uri.pathSegments.last}l')
                ..parent.createSync()
                ..writeAsBytesSync(b),
      );
      if (w.isNotEmpty) wrong[s.path] = w;
    }
    expect(wrong, isEmpty);
  });

  test('each script changed on purpose has a Kotlin script, names its '
      'rules, and every line it changes is one of them (ADR 60)', () {
    final wrong = <String>[];
    final changed = [
      for (final s in scripts)
        if (changedOf(s) case final c?) (s, c),
    ];
    final dir = Directory('${scripts.first.parent.path}/changed');
    expect(
      dir.listSync().whereType<File>().length,
      changed.length,
      reason: 'a changed script with no Kotlin script',
    );
    for (final (s, c) in changed) {
      final name = s.uri.pathSegments.last;
      if (c.rules.isEmpty || !rules.containsAll(c.rules)) {
        wrong.add('$name: rules ${c.rules}');
      }
      if (c.lines.isEmpty) wrong.add('$name: changes no line');
      final log = [for (final l in logLines(kotlin(s))) jsonDecode(l) as Args];
      final k = logLines(kotlinOnly(s));
      final used = <String>{};
      final moved = <Object?>{};
      for (final n in c.lines.keys.toList()..sort()) {
        final line = jsonDecode(c.lines[n]!) as Args;
        final why = n <= k.length
            ? explained(line, jsonDecode(k[n - 1]) as Args, c.rules, log, moved)
            : null;
        if (why == null) {
          wrong.add('$name line $n: no rule explains it');
        } else {
          used.add(why);
          if (line['type'] == 'progression') {
            moved.add(line['exercise']);
          }
        }
      }
      if (used.length != c.rules.length) {
        wrong.add('$name: rules ${c.rules}, used $used');
      }
      if (c.steps.isNotEmpty && !c.rules.contains('gzclp_total_reps')) {
        wrong.add('$name: query results change with no progression change');
      }
    }
    expect(wrong, isEmpty);
  });

  test('a restart, or a switch to the Kotlin log, writes what Kotlin writes restarted', () {
    final wrong = <String, List<String>>{};
    for (final s in scripts) {
      final k = steps(s).length ~/ 3;
      final restart = File('${dir.path}/restart/${s.uri.pathSegments.last}l');
      for (final (restartAt, kotlinAt) in [(k, -1), (-1, k)]) {
        final w = play(
          s,
          kotlin(s),
          restartAt: restartAt,
          kotlinAt: kotlinAt,
          restarted: restart.existsSync() ? restart.readAsBytesSync() : null,
          expect: changedOf(s)?.steps ?? const {},
        );
        if (w.isNotEmpty) wrong['${s.path} at $restartAt/$kotlinAt'] = w;
      }
    }
    expect(wrong, isEmpty);
  });
}
