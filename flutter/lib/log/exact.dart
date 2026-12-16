import 'kotlin.dart';

/// A number held as an exact fraction, so a value worked out from the
/// decimals the app reads (a weigh-in in tenths, a factor in hundredths, a
/// kJ count) rounds the way those decimals do, not the way their nearest
/// doubles do (ADR 77).
final class Exact {
  Exact._(BigInt n, BigInt d) : _n = d.isNegative ? -n : n, _d = d.abs();

  Exact.int(int n) : this._(BigInt.from(n), BigInt.one);

  /// The decimal Kotlin prints for the finite [v]: its shortest digits.
  factory Exact.of(double v) {
    if (!v.isFinite) throw ArgumentError.value(v, 'v', 'not finite');
    if (v == v.truncateToDouble() && v.abs() <= 9007199254740992) {
      return Exact._(BigInt.from(v), BigInt.one);
    }
    final s = doubleToString(v);
    final e = s.indexOf('E');
    final mantissa = e < 0 ? s : s.substring(0, e);
    final exp = e < 0 ? 0 : int.parse(s.substring(e + 1));
    final places = mantissa.length - mantissa.indexOf('.') - 1 - exp;
    final units = BigInt.parse(mantissa.replaceAll('.', ''));
    return places >= 0
        ? Exact._(units, _ten.pow(places))
        : Exact._(units * _ten.pow(-places), BigInt.one);
  }

  static final _ten = BigInt.from(10);
  static final _two = BigInt.two;
  static final _intMin = BigInt.from(-2147483648);
  static final _intMax = BigInt.from(2147483647);

  final BigInt _n;
  final BigInt _d;

  Exact operator +(Exact o) => _d == o._d
      ? Exact._(_n + o._n, _d)
      : Exact._reduced(_n * o._d + o._n * _d, _d * o._d);

  Exact operator -(Exact o) => this + -o;

  static Exact _reduced(BigInt n, BigInt d) {
    final g = n.gcd(d);
    return g > BigInt.one ? Exact._(n ~/ g, d ~/ g) : Exact._(n, d);
  }

  Exact operator *(Exact o) => Exact._(_n * o._n, _d * o._d);

  Exact operator /(Exact o) => Exact._(_n * o._d, _d * o._n);

  Exact operator -() => Exact._(-_n, _d);

  /// The nearest whole number, a tie rounding up, clamped to an `Int` as
  /// Kotlin's `roundToInt` is.
  int round() {
    final top = _n * _two + _d;
    final bottom = _d * _two;
    final q = top ~/ bottom;
    final floor = q * bottom > top ? q - BigInt.one : q;
    return floor < _intMin
        ? -2147483648
        : floor > _intMax
        ? 2147483647
        : floor.toInt();
  }

  /// [places] decimals, a tie rounding away from zero, as Java's `%.Nf`.
  String fixed(int places) {
    final whole = (_n.abs() * _ten.pow(places) * _two + _d) ~/ (_d * _two);
    final text = whole.toString().padLeft(places + 1, '0');
    final cut = text.length - places;
    final body = places == 0
        ? text
        : '${text.substring(0, cut)}.${text.substring(cut)}';
    return _n.isNegative ? '-$body' : body;
  }

  /// The double nearest this value.
  double toDouble() {
    if (_n.bitLength <= 53 && _d.bitLength <= 53) {
      return _n.toDouble() / _d.toDouble();
    }
    final k = 40 + _d.toString().length - _n.abs().toString().length;
    final shift = k < 0 ? 0 : k;
    return double.parse('${_n * _ten.pow(shift) ~/ _d}e-$shift');
  }
}

/// The mean of [xs] worked out exactly, as the nearest double: 180.1 and
/// 180.2 give 180.15, where summing doubles gives 180.14999999999998.
double exactMean(List<double> xs) =>
    xs.isNotEmpty && xs.every((x) => x.isFinite)
    ? (xs.map(Exact.of).reduce((a, b) => a + b) / Exact.int(xs.length))
          .toDouble()
    : average(xs);

/// [a] less [b] worked out exactly, as the nearest double: 180.15 less
/// 180.0 is 0.15.
double exactMinus(double a, double b) =>
    a.isFinite && b.isFinite ? (Exact.of(a) - Exact.of(b)).toDouble() : a - b;

/// The decimal a chart's float [f] stands for, its shortest float digits,
/// as a double: 180.15 stored as a float reads 180.15, not 180.1499939.
double floatDecimal(double f) =>
    f.isFinite ? double.parse(floatToString(f)) : f;
