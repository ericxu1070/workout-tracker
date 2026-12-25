import 'dart:typed_data';

import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/day_mix.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/streak.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/week.dart';

/// The oracle's text for a log, by the rules in test/fixtures/README.md
/// ("Log digest"), byte for byte what the Kotlin app's Digest.kt printed.
String digest(List<String> lines, Day today) {
  final kept = [
    for (final l in lines)
      if (!isBlank(l)) l,
  ];
  final entries = [for (final l in kept) ?LogCodec.decode(l)];
  final head =
      'lines=${kept.length} decoded=${entries.length} '
      'undecodable=${kept.length - entries.length}\n';
  try {
    final p = _Printer();
    final counts = <String, int>{};
    for (final e in entries) {
      counts.update(e.event.type, (n) => n + 1, ifAbsent: () => 1);
    }
    for (final type in counts.keys.toList()..sort()) {
      p.line('event ${q(type)}=${counts[type]}');
    }
    p.state(AppState.fold(entries), today);
    return head + p.text;
  } on Object {
    return '${head}threw\n';
  }
}

/// [digest]'s part for [state] alone, or `threw` where it cannot be printed.
String stateDigest(AppState state, Day today) {
  try {
    return (_Printer()..state(state, today)).text;
  } on Object {
    return 'threw';
  }
}

String num(double? d) {
  if (d == null) return 'null';
  if (d.isNaN) return 'NaN';
  if (d.isInfinite) return d > 0 ? 'Infinity' : '-Infinity';
  final bits = (ByteData(8)..setFloat64(0, d)).getUint64(0);
  final exponent = bits >> 52 & 0x7ff;
  final fraction = bits & 0xfffffffffffff;
  final mantissa = BigInt.from(
    exponent == 0 ? fraction : fraction | 0x10000000000000,
  );
  final shift = (exponent == 0 ? 1 : exponent) - 1075;
  final million = BigInt.from(1000000);
  BigInt scaled;
  if (shift >= 0) {
    scaled = (mantissa << shift) * million;
  } else {
    final denominator = BigInt.one << -shift;
    final numerator = mantissa * million;
    scaled = numerator ~/ denominator;
    final twice = (numerator - scaled * denominator) * BigInt.two;
    if (twice > denominator || twice == denominator && scaled.isOdd) {
      scaled += BigInt.one;
    }
  }
  if (scaled == BigInt.zero) return '0';
  final digits = scaled.toString().padLeft(7, '0');
  final whole = digits.substring(0, digits.length - 6);
  final part = digits
      .substring(digits.length - 6)
      .replaceFirst(RegExp(r'0+$'), '');
  return '${d < 0 ? '-' : ''}$whole${part.isEmpty ? '' : '.$part'}';
}

String q(String? s) {
  if (s == null) return 'null';
  final b = StringBuffer('"');
  for (final c in s.codeUnits) {
    if (c == 0x22 || c == 0x5c) {
      b
        ..writeCharCode(0x5c)
        ..writeCharCode(c);
    } else if (c >= 0x20 && c <= 0x7e) {
      b.writeCharCode(c);
    } else {
      b.write('\\u${c.toRadixString(16).padLeft(4, '0')}');
    }
  }
  b.write('"');
  return b.toString();
}

String _ts(Stamp t) => t.format();

String _list(Iterable<String> xs) => '[${xs.map(q).join(',')}]';

List<String> _keys(Map<String, Object?> m) => m.keys.toList()..sort();

int _pairs(String a1, String a2, String b1, String b2) {
  final c = a1.compareTo(b1);
  return c != 0 ? c : a2.compareTo(b2);
}

bool _sameMove(Move a, Move? b) =>
    b != null &&
    a.id == b.id &&
    a.name == b.name &&
    a.lower == b.lower &&
    a.equipment == b.equipment &&
    a.oneSided == b.oneSided &&
    a.hold == b.hold;

final class _Printer {
  final _b = StringBuffer();

  void line(String s) => _b.write('$s\n');

  String get text => _b.toString();

  void state(AppState s, Day today) {
    line('started=${s.started} program=${q(s.programId)} lastSeq=${s.lastSeq}');
    final next = s.nextDay;
    line('nextDay ${q(next.id)} title=${q(next.title)}');
    for (final k in _keys(s.fiveRm)) {
      line('fiveRm ${q(k)}=${s.fiveRm[k]}');
    }
    final inc = s.increments;
    line(
      'increments upper=${inc.upperStep} lower=${inc.lowerStep} '
      'bump=${inc.cycleBump}',
    );
    final catalog = {for (final m in Catalog.original) m.id: m};
    final added = Set<Move>.identity()..addAll(Catalog.added);
    for (final m in sortedWith(
      s.moves.values.where(
        (m) => !added.contains(m) && !_sameMove(m, catalog[m.id]),
      ),
      (a, b) => a.id.compareTo(b.id),
    )) {
      line(
        'move ${q(m.id)} name=${q(m.name)} lower=${m.lower} '
        'equipment=${q(m.equipment?.label)} oneSided=${m.oneSided} '
        'hold=${m.hold}',
      );
    }
    for (final MapEntry(key: (ex, tier), :value) in sortedWith(
      s.gz.entries,
      (a, b) => _pairs(a.key.$1, a.key.$2.id, b.key.$1, b.key.$2.id),
    )) {
      line(
        'gz ${q(ex)} ${q(tier.id)} weight=${value.weight} '
        'stage=${value.stage} cycleStart=${value.cycleStart}',
      );
    }
    for (final k in _keys(s.cycle)) {
      line('cycle ${q(k)} base=${s.cycle[k]!.base} week=${s.cycle[k]!.week}');
    }
    for (final MapEntry(key: (ex, scheme), :value) in sortedWith(
      s.custom.entries,
      (a, b) => _pairs(a.key.$1, a.key.$2, b.key.$1, b.key.$2),
    )) {
      line(
        'custom ${q(ex)} ${q(scheme)} base=${value.base} week=${value.week}',
      );
    }
    for (final p in s.customPrograms.values) {
      line('program ${q(p.id)} name=${q(p.name)} from=${q(p.from)}');
      for (final d in p.days) {
        line(' day ${q(d.id)} title=${q(d.title)}');
        for (final slot in d.slots) {
          final w = slot.wave;
          line(
            '  slot ${q(slot.ex)} ${q(slot.tier.id)} wave='
            '${w == null ? 'null' : '${w.sets}x[${w.reps.join(',')}]'}',
          );
        }
      }
    }
    for (final MapEntry(key: (program, day), :value) in sortedWith(
      s.dayLists.entries,
      (a, b) => _pairs(a.key.$1, a.key.$2, b.key.$1, b.key.$2),
    )) {
      line('dayList ${q(program)} ${q(day)} ${_list(value)}');
    }
    for (final k in _keys(s.next)) {
      line('next ${q(k)}=${q(s.next[k])}');
    }
    final a = s.active;
    if (a == null) {
      line('active=null');
    } else {
      line(
        'active ${q(a.id)} program=${q(a.program.id)} day=${q(a.day.id)} '
        'title=${q(a.day.title)} started=${_ts(a.startedAt)} clock=${a.clock}',
      );
      for (final MapEntry(key: (ex, tier), :value) in sortedWith(
        a.swaps.entries,
        (x, y) => _pairs(x.key.$1, x.key.$2.id, y.key.$1, y.key.$2.id),
      )) {
        line(' swap ${q(ex)} ${q(tier.id)}=${q(value)}');
      }
      for (final x in a.sets.values) {
        line(' ${_set(x.event)} at=${_ts(x.ts)}');
      }
    }
    for (final r in s.sessions) {
      _record('session', r);
    }
    for (final r in s.oneOffs.values) {
      _record('oneOff', r);
    }
    for (final r in s.records) {
      line('record ${q(r.id)}');
    }
    for (final w in sortedWith(
      s.bodyWeights.values,
      (a, b) => a.id.compareTo(b.id),
    )) {
      line('bodyWeight ${q(w.id)} at=${_ts(w.at)} lb=${num(w.lb)}');
    }
    for (final c in sortedWith(
      s.cardio.values,
      (a, b) => a.id.compareTo(b.id),
    )) {
      line(
        'cardio ${q(c.id)} activity=${q(c.activity)} name=${q(c.name)} '
        'started=${_ts(c.startedAt)} durationSec=${c.durationSec} '
        'distanceM=${c.distanceM} rpe=${num(c.rpe)} notes=${q(c.notes)}',
      );
    }
    final c = s.cardioActive;
    line(
      c == null
          ? 'cardioActive=null'
          : 'cardioActive ${q(c.id)} activity=${q(c.activity)} '
                'name=${q(c.name)} started=${_ts(c.startedAt)}',
    );
    for (final m in sortedWith(
      s.exerciseMeta.values,
      (a, b) => a.exercise.compareTo(b.exercise),
    )) {
      line(
        'meta ${q(m.exercise)} bodyweightFactor=${num(m.bodyweightFactor)} '
        'parent=${q(m.parent)} parentRatio=${num(m.parentRatio)}',
      );
    }
    for (final x in sortedWith(
      s.stretches.values,
      (a, b) => a.id.compareTo(b.id),
    )) {
      line(
        'stretch ${q(x.id)} at=${q(x.at)} routine=${q(x.routine)} '
        'durationSec=${x.durationSec} moves=${_list(x.moves)}',
      );
    }
    for (final r in s.customStretches.values) {
      line('stretchRoutine ${q(r.id)} name=${q(r.name)} custom=${r.custom}');
      for (final m in r.moves) {
        line(' move ${q(m.id)} holdSec=${m.holdSec}');
      }
    }
    for (final w in sortedWith(
      s.water.values,
      (a, b) => a.id.compareTo(b.id),
    )) {
      line('water ${q(w.id)} at=${q(w.at)} ml=${w.ml}');
    }
    for (final f in sortedWith(
      s.foodEstimates.values,
      (a, b) => a.meal.compareTo(b.meal),
    )) {
      line(
        'food ${q(f.meal)} label=${q(f.label)} kcalLow=${f.kcalLow} '
        'kcalHigh=${f.kcalHigh} confirmed=${f.confirmed} '
        'barcode=${q(f.barcode)} brand=${q(f.brand)} '
        'servings=${num(f.servings)}',
      );
    }
    final estimates = s.strength.estimates;
    for (final k in _keys(estimates)) {
      line('estimate ${q(k)}=${num(estimates[k])}');
    }
    final margins = s.strength.margins;
    for (final ex in _keys(margins)) {
      for (final tier in _keys(margins[ex]!)) {
        line('margin ${q(ex)} ${q(tier)}=${num(margins[ex]![tier])}');
      }
    }
    line('remappedFrom ${_list(s.remappedFrom.toList()..sort())}');
    for (final (name, from) in [
      ('muscles1', today),
      ('muscles7', today.minusDays(6)),
      ('musclesAll', const Day(-999999999, 1, 1)),
    ]) {
      final work = s.muscleWork(from, today);
      for (final m in sortedWith(
        work.keys,
        (a, b) => a.constant.compareTo(b.constant),
      )) {
        line(
          '$name ${m.constant} sets=${work[m]!.sets} '
          'load=${num(work[m]!.load)}',
        );
      }
    }
    final mix = dayMix(s.bouts());
    for (final d in mix.keys.toList()..sort()) {
      for (final g in mix[d]!) {
        line('dayMix $d ${_segment(g)}');
      }
    }
    final st = streak(s, const [], today);
    final n = st.today;
    line(
      'streak days=${st.days} ended=${st.ended} meal=${n.meal} '
      'water=${n.water} weighIn=${n.weighIn} workout=${n.workout}',
    );
    var m = mondayOf(s.firstDay() ?? today);
    while (!m.isAfter(today)) {
      _week(s, m);
      m = m.plusDays(7);
    }
  }

  void _record(String kind, SessionRecord r) {
    line(
      '$kind ${q(r.id)} program=${q(r.program.id)} '
      'programName=${q(r.program.name)} day=${q(r.day.id)} '
      'title=${q(r.title)} started=${_ts(r.startedAt)} '
      'durationSec=${r.durationSec} clock=${r.clock} top=${r.top} '
      'quick=${r.quick} afterLastSet=${r.afterLastSet}',
    );
    final gaps = r.setGaps;
    for (final (i, x) in r.sets.indexed) {
      final at = i < r.setTimes.length ? _ts(r.setTimes[i]) : 'null';
      line(' ${_set(x)} at=$at gap=${gaps[(x.exercise, x.tier, x.setIndex)]}');
    }
  }

  String _set(SetLogged x) {
    final b = StringBuffer(
      'set ${q(x.exercise)} ${q(x.tier)} ${q(x.stage)} #${x.setIndex} '
      'reps=${x.actualReps}/${x.targetReps} '
      'weight=${x.weight}/${x.targetWeight} amrap=${x.amrap}',
    );
    if (x.restSec != null || x.restTargetSec != null) {
      b.write(' rest=${x.restSec}/${x.restTargetSec}');
    }
    if (x.rpe != null) b.write(' rpe=${num(x.rpe)}');
    if (x.addedLb != null) b.write(' added=${num(x.addedLb)}');
    if (x.bodyweightLb != null) b.write(' bw=${num(x.bodyweightLb)}');
    if (x.sets != null) b.write(' sets=${x.sets}');
    if (x.left != null || x.right != null) {
      b.write(' sides=${x.left}/${x.right}');
    }
    if (x.seconds != null || x.targetSeconds != null) {
      b.write(' seconds=${x.seconds}/${x.targetSeconds}');
    }
    return b.toString();
  }

  String _segment(Segment g) =>
      '${g.kind.constant} sec=${g.sec} share=${num(g.share)} '
      'intensity=${num(g.intensity)}';

  String _best(SessionBest b) =>
      'at=${_ts(b.at)} weight=${b.topWeight} reps=${b.topReps} '
      'e1rm=${b.e1rm} topOnly=${b.topOnly} sides=${b.left}/${b.right} '
      'hold=${b.hold}';

  void _week(AppState s, Day monday) {
    final w = s.week(monday);
    line(
      'week ${w.monday} gymSec=${w.gymSec}/${w.prevGymSec} '
      'workouts=${w.workouts} cardioSec=${w.cardioSec}/${w.prevCardioSec} '
      'cardioSessions=${w.cardioSessions} '
      'stretchSec=${w.stretchSec}/${w.prevStretchSec} '
      'stretches=${w.stretches} '
      'bodyWeight=${num(w.bodyWeight)}/${num(w.prevBodyWeight)} '
      'days=${w.days.length} lifts=${w.lifts.length}',
    );
    for (final t in w.byActivity) {
      line(
        ' activity ${q(t.activity)} name=${q(t.name)} sessions=${t.sessions} '
        'sec=${t.sec} distanceM=${t.distanceM}',
      );
    }
    for (final d in w.days.keys.toList()..sort()) {
      for (final g in w.days[d]!) {
        line(' day $d ${_segment(g)}');
      }
    }
    for (final l in w.lifts) {
      line(
        ' lift ${q(l.exercise)} ${q(l.tier.id)} stage=${q(l.stage)} '
        'first=${l.first}',
      );
      line('  now ${_best(l.now)}');
      line('  prev ${l.prev == null ? 'null' : _best(l.prev!)}');
    }
  }
}
