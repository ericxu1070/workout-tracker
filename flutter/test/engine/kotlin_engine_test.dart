import 'dart:io';

import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/ladders.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/strength.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/load.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/strength_state.dart';
import 'package:test/test.dart';

String _d(double? x) => x == null ? 'null' : doubleToString(x);

double? _dn(String s) => s == 'null' ? null : double.parse(s);

List<int?> _reps(String s) => s.isEmpty
    ? []
    : [for (final x in s.split(',')) x == 'n' ? null : int.parse(x)];

String _list(List<Object?>? xs) => xs == null ? 'null' : '[${xs.join(', ')}]';

Object? _run(List<String> a) {
  final i = int.parse;
  final b = bool.parse;
  switch (a[0]) {
    case 'round5':
      return round5(double.parse(a[1]));
    case 'e1rm':
      return _d(e1rm(double.parse(a[1]), i(a[2]), double.parse(a[3])));
    case 'suggestLoad':
      return suggestLoad(double.parse(a[1]), i(a[2]), double.parse(a[3]));
    case 'updateEma':
      return _d(
        updateEma(
          _dn(a[1]),
          double.parse(a[2]),
          double.parse(a[3]),
          double.parse(a[4]),
        ),
      );
    case 'rirForSet':
      return _d(rirForSet(_dn(a[1]), b(a[2]), b(a[3])));
    case 'progress':
      final o = Progression.progress(
        Tier.of(a[1])!,
        LiftState(i(a[2]), i(a[3]), i(a[4])),
        _reps(a[5]),
        i(a[6]),
        i(a[7]),
      );
      return switch (o) {
        Change(:final kind, :final to) =>
          '${kind.id} ${to.weight} ${to.stage} ${to.cycleStart}',
        Unchanged() => 'Unchanged',
        NeedsFiveRm() => 'NeedsFiveRm',
      };
    case 'manualEdit':
      final s = Progression.manualEdit(
        LiftState(i(a[1]), i(a[2]), i(a[3])),
        i(a[4]),
      );
      return '${s.weight} ${s.stage} ${s.cycleStart}';
    case 'fiveRm':
      final f = i(a[1]);
      final r = Progression.t1Reset(f);
      return '${Progression.t1FromFiveRm(f)} ${Progression.t2FromFiveRm(f)} '
          '${Cycle.baseFromFiveRm(f)} ${r.weight}/${r.stage}/${r.cycleStart}';
    case 'cycleWeight':
      return Cycle.weight(CycleState(i(a[1]), i(a[2])), i(a[3]));
    case 'advance':
      final r = Cycle.advance(
        CycleState(i(a[1]), i(a[2])),
        _reps(a[3]),
        i(a[4]),
        Wave.of(a[5])?.weeks ?? Cycle.weeks,
      );
      return r == null ? null : '${r.$1.id} ${r.$2.base} ${r.$2.week}';
    case 'cycleEdit':
      final c = Cycle.manualEdit(
        CycleState(i(a[1]), i(a[2])),
        i(a[3]),
        i(a[4]),
      );
      return '${c.base} ${c.week}';
    case 'wave':
      final w = Wave.of(a[1]);
      return w == null
          ? null
          : '${w.key} ${w.display} ${w.valid} '
                '${_list([for (final s in w.weeks) s.label])}';
    case 'restSec':
      return Wave.restSec(i(a[1]));
    case 'stageIndex':
      return Schemes.stageIndex(Tier.of(a[1])!, a[2]);
    case 'id':
      final id = a[1];
      final t = Muscles.of(id);
      return [
        Ladders.step(id),
        _list(Ladders.of(id)),
        Ladders.next(id),
        _d(defaultBodyweightFactor(id)),
        isCalisthenics(id),
        equipmentOf(id).label,
        t == null
            ? null
            : _list([for (final m in t.primary) m.constant]) +
                  _list([for (final m in t.secondary) m.constant]),
        harderVariation(id),
        isAssisted(id),
      ].join(' ');
    case 'epley':
      return '${epley(double.parse(a[1]), i(a[2]))} '
          '${_d(epleyLoad(i(a[2]), i(a[3])))}';
    case 'load':
      final id = a[1];
      final w = double.parse(a[2]);
      final bw = _dn(a[4]);
      final meta = b(a[7])
          ? ExerciseMeta(
              exercise: id,
              bodyweightFactor: _dn(a[5]),
              parent: a[6] == 'null' ? null : a[6],
            )
          : null;
      return '${_d(effectiveLoad(id, w, _dn(a[3]), bw, meta))} '
          '${weightFieldFor(id, w, bw, meta)} '
          '${_d(bodyweightFactor(id, meta))} ${_d(signedAdded(id, w, meta))}';
    case 'prescribed':
      return StrengthState.parsePrescribedReps(a[1], a[2] == 'N' ? null : a[2]);
  }
  throw StateError('unknown case ${a[0]}');
}

void main() {
  final cases = File('test/engine/fixtures/kotlin-engine.txt')
      .readAsLinesSync()
      .map((l) => l.split('|'))
      .toList();

  test('every Kotlin engine answer is reproduced', () {
    final wrong = <String>[];
    for (final c in cases) {
      final args = c.sublist(0, c.length - 1);
      final expected = c.last;
      String got;
      try {
        got = '${_run(args)}';
      } on Object {
        got = 'THROW';
      }
      if (got != expected) wrong.add('${c.join('|')} got $got');
    }
    expect(wrong, isEmpty);
    expect(cases.length, greaterThan(2000));
  });
}
