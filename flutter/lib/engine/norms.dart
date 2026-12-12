import 'dart:math';

import 'strength_norms.dart';

/// The lifts the norms cover: the three competition lifts and their sum.
/// [id] is the exercise id for the first three.
enum NormLift {
  squat('squat', 'Squat'),
  bench('bench', 'Bench press'),
  deadlift('deadlift', 'Deadlift'),
  total('total', 'Total');

  const NormLift(this.id, this.label);

  final String id;
  final String label;

  static const lifts = [squat, bench, deadlift];

  static NormLift? of(String exercise) =>
      lifts.where((l) => l.id == exercise).firstOrNull;
}

/// Who a lift is compared with: lifters of this sex, body weight and age.
/// With no age it is the prime years, 24 to 34.
typedef Peer = ({bool female, double bodyKg, double? age});

/// One sex and lift from strength-norms.txt: ln(lift kg) = m(body weight) +
/// a(age) + c(age, body weight) + s(age) × z, with z's quantiles [_q] at
/// [_probs].
final class Norm {
  Norm._(
    this._bw,
    this._m,
    this._ages,
    this._a,
    this._s,
    this._cAges,
    this._cBw,
    this._c,
    this._probs,
    this._q,
  );

  final List<double> _bw, _m, _ages, _a, _s, _cAges, _cBw, _probs, _q;
  final List<List<double>> _c;

  static const primeAge = 29.0;

  double _center(Peer peer) {
    final age = peer.age ?? primeAge;
    final cAt = [
      for (var j = 0; j < _cBw.length; j++)
        at(age, _cAges, [for (final row in _c) row[j]]),
    ];
    return at(peer.bodyKg, _bw, _m) +
        at(age, _ages, _a) +
        at(peer.bodyKg, _cBw, cAt);
  }

  double _scale(Peer peer) => at(peer.age ?? primeAge, _ages, _s);

  /// The share of [peer]s who lift less than [liftKg], from 0.001 to 0.999.
  double percentile(double liftKg, Peer peer) => liftKg <= 0
      ? _probs.first
      : at((log(liftKg) - _center(peer)) / _scale(peer), _q, _probs);

  /// The lift, in kg, that the share [p] of [peer]s stay under.
  double liftAt(double p, Peer peer) =>
      exp(_center(peer) + _scale(peer) * at(p, _probs, _q));

  /// How thick the peers are around [liftKg]: the share per kg, averaged over
  /// 0.3 of their spread each side.
  double density(double liftKg, Peer peer) {
    if (liftKg <= 0) return 0;
    final h = 0.3 * _scale(peer);
    final (lo, hi) = (liftKg * exp(-h), liftKg * exp(h));
    return (percentile(hi, peer) - percentile(lo, peer)) / (hi - lo);
  }

  /// [ys] read at [x] between its [xs] knots, held flat past the ends. A NaN
  /// [x] throws a [RangeError], as the Kotlin app's index does.
  static double at(double x, List<double> xs, List<double> ys) {
    if (x <= xs.first) return ys.first;
    if (x >= xs.last) return ys.last;
    final i = xs.indexWhere((k) => k > x);
    final t = (x - xs[i - 1]) / (xs[i] - xs[i - 1]);
    return ys[i - 1] + t * (ys[i] - ys[i - 1]);
  }
}

/// The norms the app ships, read once from strength-norms.txt.
abstract final class Norms {
  static const kgPerLb = 0.45359237;

  /// The meets counted run from [fromYear] to [toYear], one per lifter:
  /// [lifters] in all.
  static int get fromYear => _table.fromYear;
  static int get toYear => _table.toYear;
  static int get lifters => _table.lifters;

  static Norm of(bool female, NormLift lift) => _table.norms[(female, lift)]!;
}

final _table = () {
  final lines = strengthNorms
      .split('\n')
      .where((l) => l.trim().isNotEmpty && !l.startsWith('#'))
      .toList();
  List<double> nums(String line, String key) {
    if (!line.startsWith('$key ')) {
      throw StateError('strength-norms.txt: expected $key, got $line');
    }
    return line.substring(key.length + 1).split(' ').map(double.parse).toList();
  }

  final meta = nums(lines[0], 'meta');
  final probs = nums(lines[1], 'p');
  final norms = <(bool, NormLift), Norm>{};
  var i = 2;
  while (i < lines.length) {
    final [sex, lift] = lines[i].split(' ').take(2).toList();
    final cAges = nums(lines[i + 6], 'cage');
    norms[(
      sex == 'F',
      NormLift.values.firstWhere((l) => l.id == lift),
    )] = Norm._(
      nums(lines[i + 1], 'bw'),
      nums(lines[i + 2], 'm'),
      nums(lines[i + 3], 'age'),
      nums(lines[i + 4], 'a'),
      nums(lines[i + 5], 's'),
      cAges,
      nums(lines[i + 7], 'cbw'),
      [for (var k = 0; k < cAges.length; k++) nums(lines[i + 8 + k], 'c')],
      probs,
      nums(lines[i + 8 + cAges.length], 'q'),
    );
    i += 9 + cAges.length;
  }
  return (
    fromYear: meta[0].toInt(),
    toYear: meta[1].toInt(),
    lifters: meta[2].toInt(),
    norms: norms,
  );
}();
