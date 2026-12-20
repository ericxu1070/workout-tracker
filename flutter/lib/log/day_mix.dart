import 'app_state.dart';
import 'kotlin.dart';
import 'time.dart';

enum Kind {
  lift('LIFT', 'Lifting'),
  cardio('CARDIO', 'Cardio'),
  stretch('STRETCH', 'Stretching');

  const Kind(this.constant, this.label);

  final String constant;
  final String label;
}

final class Segment {
  const Segment(this.kind, this.sec, this.share, this.intensity);

  final Kind kind;
  final int sec;
  final double share;
  final double intensity;
}

final class Bout {
  const Bout(this.kind, this.day, this.sec, this.load, {this.oneOff = false});

  final Kind kind;
  final Day day;
  final int sec;
  final double load;
  final bool oneOff;
}

const fullLoad = {
  Kind.lift: 75 * 60.0,
  Kind.cardio: 60 * 60.0 * 7,
  Kind.stretch: 30 * 60.0,
};

const defaultRpe = 6.0;

extension Bouts on AppState {
  List<Bout> bouts() => [
    for (final s in sessions)
      Bout(
        Kind.lift,
        s.startedAt.toLocalDate(),
        s.durationSec,
        s.durationSec.toDouble(),
      ),
    for (final o in oneOffs.values)
      Bout(Kind.lift, o.startedAt.toLocalDate(), 0, 0.0, oneOff: true),
    for (final c in cardio.values)
      Bout(
        Kind.cardio,
        c.startedAt.toLocalDate(),
        c.durationSec,
        c.durationSec * (c.rpe ?? defaultRpe),
      ),
    for (final s in stretches.values)
      if (Stamp.tryParse(s.at) case final at?)
        Bout(
          Kind.stretch,
          at.toLocalDate(),
          s.durationSec,
          s.durationSec.toDouble(),
        ),
  ];
}

Map<Day, List<Segment>> dayMix(List<Bout> bouts) {
  final days = <Day, List<Bout>>{};
  for (final b in bouts) {
    (days[b.day] ??= []).add(b);
  }
  return days.map((day, list) {
    var sum = 0;
    for (final b in list) {
      sum += b.sec;
    }
    final total = longToFloat(sum);
    final kinds = <Kind, List<Bout>>{
      for (final k in Kind.values)
        if (list.where((b) => b.kind == k).toList() case final bs
            when bs.isNotEmpty)
          k: bs,
    };
    return MapEntry(day, [
      for (final MapEntry(key: kind, value: bs) in kinds.entries)
        _segment(kind, bs, total, kinds.length),
    ]);
  });
}

Segment _segment(Kind kind, List<Bout> bs, double total, int kinds) {
  var sec = 0;
  var load = 0.0;
  for (final b in bs) {
    sec += b.sec;
    load += b.load;
  }
  final share = total > 0
      ? toFloat(longToFloat(sec) / total)
      : toFloat(1.0 / toFloat(kinds.toDouble()));
  return Segment(kind, sec, share, toFloat(_coerce01(load / fullLoad[kind]!)));
}

double _coerce01(double x) => x < 0.0
    ? 0.0
    : x > 1.0
    ? 1.0
    : x;

final class MonthStats {
  const MonthStats(
    this.sessions,
    this.perWeek,
    this.liftSec,
    this.cardioSec,
    this.stretchSec,
  );

  final int sessions;
  final double perWeek;
  final int? liftSec;
  final int? cardioSec;
  final int? stretchSec;
}

MonthStats monthStats(List<Bout> bouts, (int, int) month, Day today) {
  int index((int, int) m) => m.$1 * 12 + m.$2 - 1;
  final inMonth = [
    for (final b in bouts)
      if (!b.oneOff && b.day.year == month.$1 && b.day.month == month.$2) b,
  ];
  final at = index(month);
  final now = index((today.year, today.month));
  final days = at < now
      ? Day.lengthOfMonth(month.$1, month.$2)
      : at == now
      ? today.day
      : 0;
  int? avg(Kind kind) {
    final bs = [
      for (final b in inMonth)
        if (b.kind == kind) b,
    ];
    if (bs.isEmpty) return null;
    var sum = 0;
    for (final b in bs) {
      sum += b.sec;
    }
    return sum ~/ bs.length;
  }

  return MonthStats(
    inMonth.length,
    days == 0 ? 0.0 : inMonth.length * 7.0 / days,
    avg(Kind.lift),
    avg(Kind.cardio),
    avg(Kind.stretch),
  );
}
