import 'package:repsilon/exercises/lift_math.dart';
import 'package:repsilon/strength_ui/rated.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/day_mix.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/week.dart';
import 'package:repsilon/workout/pickers.dart' show matches;

import '../engine/cases.dart';

final _today = Day(2030, 3, 15);

List<Object?> _best(SessionBest b) => [
  b.at.format(),
  b.topWeight,
  b.topReps,
  b.e1rm,
  b.topOnly,
  b.hold,
];

Object? _history(Input i) {
  final state = AppState.fold([
    for (final l in (i['lines'] as List<Object?>).cast<String>())
      if (!isBlank(l)) ?LogCodec.decode(l),
  ]);
  final daily = state.dailyBodyWeight();
  final logs = [
    for (final log in state.exerciseLogs())
      () {
        final bests = recentBests(log.bests);
        return {
          'id': log.id,
          'bests': log.bests.map(_best).toList(),
          'recent': bests.map(_best).toList(),
          'holds': log.holds().map(_best).toList(),
          'bestSet': switch (log.recentBestSet()) {
            null => null,
            final s => [s.at.format(), s.lb, s.text],
          },
          'singles': [
            for (final s in singles(log)) [s.at.format(), s.lb],
          ],
          'tested': switch (testedMax(log)) {
            null => null,
            final s => [s.at.format(), s.lb],
          },
          'testedMaxes': [
            for (final s in testedMaxes(log, [for (final b in bests) b.at]))
              [s.at.format(), s.lb],
          ],
          'rated': switch (rated(log)) {
            null => null,
            final r => [r.lb, r.from == null, r.what],
          },
          'ratios': [
            for (final r in ratios(bests, daily))
              [r.at.format(), r.e1rm, r.bodyWeight, r.ratio],
          ],
          'nextTime': [
            for (final (k, v) in nextTime(state, log.id)) [k, v],
          ],
        };
      }(),
  ];
  final weeks = <Object?>[];
  for (
    var m = (state.firstDay() ?? _today).monday;
    !m.isAfter(_today);
    m = m.plusDays(7)
  ) {
    final counts = weeklyMuscleGroupSets(state, m);
    final shown = [
      for (final g in MuscleGroup.values)
        if (counts[g]! > 0) g,
    ];
    final bars = volumeBars({for (final g in shown) g: counts[g]!});
    weeks.add([
      '$m',
      [for (final g in MuscleGroup.values) counts[g]],
      [
        for (final g in shown) [_constant(g), bars[g]!.$1, bars[g]!.$2],
      ],
    ]);
  }
  final bouts = state.bouts();
  final months = {for (final b in bouts) (b.day.year, b.day.month)}.toList()
    ..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  final oneOffs = oneOffLines(state);
  final mix = dayMix(bouts);
  return {
    'logs': logs,
    'ratedLifts': [
      for (final MapEntry(key: l, value: r) in ratedLifts(
        state,
      ).entries.toList()..sort((a, b) => a.key.id.compareTo(b.key.id)))
        [l.id, r.lb, r.from == null],
    ],
    'weeks': weeks,
    'months': [
      for (final ym in months)
        () {
          final s = monthStats(bouts, ym, _today);
          return [
            '${ym.$1.toString().padLeft(4, '0')}-${ym.$2.toString().padLeft(2, '0')}',
            s.sessions,
            s.perWeek,
            s.liftSec,
            s.cardioSec,
            s.stretchSec,
          ];
        }(),
    ],
    'setsLines': [
      for (final s in [...state.sessions, ...state.oneOffs.values])
        [s.id, setsLine(state, s)],
    ],
    'oneOffLines': [
      for (final d in oneOffs.keys.toList()..sort()) ['$d', oneOffs[d]],
    ],
    'dayLabels': [
      for (final d in mix.keys.toList()..sort())
        ['$d', dayLabel(mix[d]!), dayLabel(mix[d]!, oneOffs[d])],
    ],
  };
}

String _constant(MuscleGroup g) =>
    g.name[0].toUpperCase() + g.name.substring(1);

Kind _kind(String name) => Kind.values.firstWhere((k) => k.constant == name);

String _withUnit(String v, String unit) =>
    unit.trim().isNotEmpty && v.endsWith(unit.trim()) ? v : v + unit;

Object? _fn(Input i) => switch (i['fn']) {
  'decimals' => decimals(num_(i['step'])),
  'signedMinutes' => signedMinutes(i['sec'] as int),
  'dotSize' => dotSize(i['sec'] as int),
  'ordinal' => ordinal(i['n'] as int),
  'dayLabel' => dayLabel([
    for (final s in i['segments'] as List<Object?>)
      Segment(_kind((s as List<Object?>)[0] as String), s[1] as int, 0, 0),
  ], i['oneOffs'] as String?),
  'matches' => matches(
    i['query'] as String,
    i['name'] as String,
    i['id'] as String,
  ),
  'primaryMuscles' => primaryMuscles(i['id'] as String),
  'filterChoices' => () {
    final (muscles, gear) = filterChoices(
      (i['ids'] as List<Object?>).cast<String>(),
    );
    return [
      [for (final m in muscles) m.constant],
      [for (final e in gear) e.label],
    ];
  }(),
  'nearestPoint' => () {
    final xs = [for (final x in i['xs'] as List<Object?>) num_(x)];
    return nearestPoint(
      num_(i['x']),
      xs.length,
      (k) => xs[k],
      reach: numOrNull(i['reach']) ?? double.infinity,
    );
  }(),
  'stepPick' => stepPick(i['i'] as int?, i['count'] as int, i['by'] as int),
  'lineSummary' => lineSummary(
    i['title'] as String,
    [
      for (final s in i['series'] as List<Object?>)
        (
          (s as List<Object?>)[0] as String,
          [
            for (final p in s[1] as List<Object?>)
              Pt(Stamp.parse((p as List<Object?>)[0] as String), num_(p[1])),
          ],
        ),
    ],
    (v) => _withUnit(
      i['tenths'] == true ? tenths(v) : mathRoundText(v),
      i['unit'] as String,
    ),
    Day(2030, 12, 31),
  ),
  'barSummary' => barSummary(
    '${i['n']} workouts',
    Stamp.parse(i['first'] as String).date,
    Stamp.parse(i['last'] as String).date,
    (i['secs'] as List<Object?>).cast<int>(),
    Day(2030, 12, 31),
  ),
  'tenths' => tenths(num_(i['v'])),
  'ratio' => ratioText(num_(i['v'])),
  _ => throw ArgumentError(i['fn']),
};

String mathRoundText(double v) {
  final f = v.floorToDouble();
  final d = v - f;
  final r = d < 0.5 || (d == 0.5 && f % 2 == 0) ? f : f + 1;
  return '${r.toInt()}';
}

/// [o] without the weeks, which draw differently here, and without the
/// sentence that says where an estimate is from.
Object? _view(Object? o) => o is! Map<String, Object?>
    ? o
    : ({
        ...o,
        'logs': [
          for (final l in (o['logs'] as List<Object?>).cast<Input>())
            {...l, 'rated': (l['rated'] as List<Object?>?)?.take(2).toList()},
        ],
      }..remove('weeks'));

void main() {
  replay('history', 1e-6, _history, view: _view);
  replay('history_fns', 1e-6, _fn);
}
