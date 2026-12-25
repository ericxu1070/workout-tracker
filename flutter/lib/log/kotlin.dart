import 'dart:convert';
import 'dart:typed_data';

int i32(int x) => x.toSigned(32);

int roundToInt(double x) {
  if (x.isNaN) throw ArgumentError('Cannot round NaN value.');
  if (x > 2147483647) return 2147483647;
  if (x < -2147483648) return -2147483648;
  return _roundHalfUp(x);
}

int mathRound(double x) {
  if (x.isNaN) return 0;
  if (x >= 9223372036854775807.0) return 0x7fffffffffffffff;
  if (x <= -9223372036854775808.0) return -0x8000000000000000;
  return _roundHalfUp(x);
}

int doubleToInt(double x) {
  if (x.isNaN) return 0;
  if (x >= 2147483647) return 2147483647;
  if (x <= -2147483648) return -2147483648;
  return x.toInt();
}

int _roundHalfUp(double x) {
  final f = x.floorToDouble();
  return (x - f >= 0.5 ? f + 1 : f).toInt();
}

final _float = Float32List(1);

/// [x] rounded to the nearest float, as Kotlin's `toFloat` and its `Float`
/// hold it.
double toFloat(double x) {
  _float[0] = x;
  return _float[0];
}

double longToFloat(int x) {
  if (x.abs() < (1 << 53) || x == -0x8000000000000000) {
    return toFloat(x.toDouble());
  }
  final neg = x < 0;
  var m = neg ? -x : x;
  var shift = 0;
  var sticky = 0;
  while (m >= (1 << 53)) {
    sticky |= m & 1;
    m >>= 1;
    shift++;
  }
  final v = toFloat((m | sticky).toDouble() * _pow2(shift));
  return neg ? -v : v;
}

double _pow2(int n) =>
    (ByteData(8)..setUint64(0, (1023 + n) << 52)).getFloat64(0);

List<T> sortedWith<T>(Iterable<T> xs, int Function(T a, T b) compare) {
  final indexed = xs.indexed.toList();
  indexed.sort((a, b) {
    final c = compare(a.$2, b.$2);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final p in indexed) p.$2];
}

List<T> sortedBy<T, K extends Comparable<Object>>(
  Iterable<T> xs,
  K? Function(T) key,
) => sortedWith(xs, (a, b) => compareValues(key(a), key(b)));

List<T> sortedByDescending<T, K extends Comparable<Object>>(
  Iterable<T> xs,
  K? Function(T) key,
) => sortedWith(xs, (a, b) => compareValues(key(b), key(a)));

int compareValues<K extends Comparable<Object>>(K? a, K? b) {
  if (identical(a, b)) return 0;
  if (a == null) return -1;
  if (b == null) return 1;
  return a.compareTo(b);
}

int Function(T, T) compareBy<T>(List<Comparable<Object>? Function(T)> keys) =>
    (a, b) {
      for (final k in keys) {
        final c = compareValues(k(a), k(b));
        if (c != 0) return c;
      }
      return 0;
    };

T? maxWithOrNull<T>(Iterable<T> xs, int Function(T, T) compare) {
  final it = xs.iterator;
  if (!it.moveNext()) return null;
  var max = it.current;
  while (it.moveNext()) {
    if (compare(max, it.current) < 0) max = it.current;
  }
  return max;
}

T? minWithOrNull<T>(Iterable<T> xs, int Function(T, T) compare) =>
    maxWithOrNull(xs, (a, b) => compare(b, a));

double? maxOfDoubleOrNull(Iterable<double> xs) {
  final it = xs.iterator;
  if (!it.moveNext()) return null;
  var max = it.current;
  while (it.moveNext()) {
    max = _javaMax(max, it.current);
  }
  return max;
}

double _javaMax(double a, double b) {
  if (a.isNaN) return a;
  if (b.isNaN) return b;
  if (a == 0 && b == 0) return a.isNegative ? b : a;
  return a >= b ? a : b;
}

double average(Iterable<double> xs) {
  var sum = 0.0;
  var count = 0;
  for (final x in xs) {
    sum += x;
    count++;
  }
  return count == 0 ? double.nan : sum / count;
}

const _whitespace = {
  0x09,
  0x0a,
  0x0b,
  0x0c,
  0x0d,
  0x1c,
  0x1d,
  0x1e,
  0x1f,
  0x20,
  0xa0,
  0x1680,
  0x2000,
  0x2001,
  0x2002,
  0x2003,
  0x2004,
  0x2005,
  0x2006,
  0x2007,
  0x2008,
  0x2009,
  0x200a,
  0x2028,
  0x2029,
  0x202f,
  0x205f,
  0x3000,
};

bool isWhitespace(int codeUnit) => _whitespace.contains(codeUnit);

bool isBlank(String s) => s.codeUnits.every(isWhitespace);

String trim(String s) {
  var start = 0;
  var end = s.length;
  while (start < end && isWhitespace(s.codeUnitAt(start))) {
    start++;
  }
  while (end > start && isWhitespace(s.codeUnitAt(end - 1))) {
    end--;
  }
  return s.substring(start, end);
}

String lowercase(String s) => s.replaceAll('\u0130', 'i\u0307').toLowerCase();

String readLogText(List<int> bytes) {
  final bom =
      bytes.length >= 3 &&
      bytes[0] == 0xef &&
      bytes[1] == 0xbb &&
      bytes[2] == 0xbf;
  final text = utf8.decode(_javaSurrogates(bytes), allowMalformed: true);
  return bom ? '\ufeff$text' : text;
}

List<int> _javaSurrogates(List<int> bytes) {
  if (!bytes.contains(0xed)) return bytes;
  final out = <int>[];
  for (var i = 0; i < bytes.length; i++) {
    final next = i + 1 < bytes.length ? bytes[i + 1] : 0;
    if (bytes[i] == 0xed && next >= 0xa0 && next <= 0xbf) {
      out.addAll(const [0xef, 0xbf, 0xbd]);
      i += i + 2 < bytes.length && bytes[i + 2] & 0xc0 == 0x80 ? 2 : 1;
    } else {
      out.add(bytes[i]);
    }
  }
  return out;
}

List<String> logLines(List<int> bytes) => [
  for (final l in kotlinLines(
    readLogText(bytes.sublist(0, bytes.lastIndexOf(0x0a) + 1)),
  ))
    if (!isBlank(l)) l,
];

List<String> kotlinLines(String text) =>
    text.split(text.contains('\r') ? RegExp('\r\n|\n|\r') : '\n');

String removePrefix(String s, String prefix) =>
    s.startsWith(prefix) ? s.substring(prefix.length) : s;

String removeSuffix(String s, String suffix) =>
    s.endsWith(suffix) ? s.substring(0, s.length - suffix.length) : s;

String substringBefore(String s, String delimiter) {
  final i = s.indexOf(delimiter);
  return i < 0 ? s : s.substring(0, i);
}

String substringAfter(String s, String delimiter, [String? missing]) {
  final i = s.indexOf(delimiter);
  return i < 0 ? (missing ?? s) : s.substring(i + delimiter.length);
}

const _digitZeros = [
  0x30,
  0x660,
  0x6f0,
  0x7c0,
  0x966,
  0x9e6,
  0xa66,
  0xae6,
  0xb66,
  0xbe6,
  0xc66,
  0xce6,
  0xd66,
  0xde6,
  0xe50,
  0xed0,
  0xf20,
  0x1040,
  0x1090,
  0x17e0,
  0x1810,
  0x1946,
  0x19d0,
  0x1a80,
  0x1a90,
  0x1b50,
  0x1bb0,
  0x1c40,
  0x1c50,
  0xa620,
  0xa8d0,
  0xa900,
  0xa9d0,
  0xa9f0,
  0xaa50,
  0xabf0,
  0xff10,
];

int _digitOf(int c) {
  for (final z in _digitZeros) {
    if (c >= z && c <= z + 9) return c - z;
  }
  return -1;
}

int? toIntOrNull(String s) {
  if (s.isEmpty) return null;
  final first = s.codeUnitAt(0);
  var start = 0;
  var negative = false;
  var limit = -2147483647;
  if (first < 0x30) {
    if (s.length == 1) return null;
    start = 1;
    if (first == 0x2d) {
      negative = true;
      limit = -2147483648;
    } else if (first != 0x2b) {
      return null;
    }
  }
  const limitForMaxRadix = -2147483647 ~/ 36;
  var limitBeforeMul = limitForMaxRadix;
  var result = 0;
  for (var i = start; i < s.length; i++) {
    final digit = _digitOf(s.codeUnitAt(i));
    if (digit < 0) return null;
    if (result < limitBeforeMul) {
      if (limitBeforeMul != limitForMaxRadix) return null;
      limitBeforeMul = limit ~/ 10;
      if (result < limitBeforeMul) return null;
    }
    result *= 10;
    if (result < limit + digit) return null;
    result -= digit;
  }
  return negative ? result : -result;
}

String doubleToString(double d) {
  if (d.isNaN) return 'NaN';
  if (d.isInfinite) return d > 0 ? 'Infinity' : '-Infinity';
  if (d == 0) return d.isNegative ? '-0.0' : '0.0';
  final exp = d.abs().toStringAsExponential();
  final e = exp.indexOf('e');
  final digits = exp.substring(0, e).replaceAll('.', '');
  final decimal = digits.length == 1
      ? _shortest(d.abs(), 53, -1074)
      : (digits, int.parse(exp.substring(e + 1)));
  return (d < 0 ? '-' : '') + _javaFormat(decimal.$1, decimal.$2);
}

String floatToString(double f) {
  if (f.isNaN) return 'NaN';
  if (f.isInfinite) return f > 0 ? 'Infinity' : '-Infinity';
  if (f == 0) return f.isNegative ? '-0.0' : '0.0';
  final decimal = _shortest(f.abs(), 24, -149);
  return (f < 0 ? '-' : '') + _javaFormat(decimal.$1, decimal.$2);
}

String _javaFormat(String digits, int sciExp) {
  if (sciExp >= 0 && sciExp < 7) {
    final whole = digits.padRight(sciExp + 1, '0');
    final intPart = whole.substring(0, sciExp + 1);
    final frac = whole.substring(sciExp + 1);
    return '$intPart.${frac.isEmpty ? '0' : frac}';
  }
  if (sciExp >= -3 && sciExp < 0) {
    return '0.${'0' * (-sciExp - 1)}$digits';
  }
  final frac = digits.substring(1);
  return '${digits[0]}.${frac.isEmpty ? '0' : frac}E$sciExp';
}

(String, int) _shortest(double v, int precision, int minQ) {
  final bits = ByteData(8)..setFloat64(0, v);
  final raw = bits.getUint64(0);
  final biased = (raw >> 52) & 0x7ff;
  final fraction = raw & 0xfffffffffffff;
  var c = biased == 0 ? fraction : fraction | (1 << 52);
  var q = (biased == 0 ? 1 : biased) - 1075;
  while (c & 1 == 0) {
    c >>= 1;
    q++;
  }
  while (c < (1 << (precision - 1)) && q > minQ) {
    c <<= 1;
    q--;
  }
  final atBinadeStart = c == 1 << (precision - 1) && q > minQ;
  final cb = BigInt.from(c);
  final scale = 2;
  final num = cb << (scale + (q > 0 ? q : 0));
  final den = BigInt.one << (scale + (q < 0 ? -q : 0));
  final hiGap = BigInt.one << (scale - 1 + (q > 0 ? q : 0));
  final loGap = atBinadeStart ? hiGap >> 1 : hiGap;
  final lo = num - loGap;
  final hi = num + hiGap;
  final inclusive = c.isEven;
  var e = (v.abs() == 0 ? 0 : _log10Floor(v)) + 1;
  while (true) {
    final range = _inRange(lo, hi, den, e, inclusive);
    if (range != null) {
      var k = _closest(num, den, e, range);
      var exponent = e;
      if (k.toString().length == 1) {
        final fine = e - 2;
        final step = _step(den, fine);
        final n = _scaled(num, fine);
        BigInt? best;
        for (final at in [e - 1, fine]) {
          final r = _inRange(lo, hi, den, at, inclusive);
          if (r == null || r.$1 > BigInt.from(99)) continue;
          final top = r.$2 > BigInt.from(99) ? BigInt.from(99) : r.$2;
          final scale = BigInt.from(10).pow(at - fine);
          final candidate = _closest(num, den, at, (r.$1, top)) * scale;
          if (best == null) {
            best = candidate;
            continue;
          }
          final d = (candidate * step - n).abs();
          final b = (best * step - n).abs();
          if (d < b || (d == b && candidate.isEven)) best = candidate;
        }
        k = best!;
        exponent = fine;
      }
      var s = k.toString();
      final sciExp = exponent + s.length - 1;
      s = s.replaceFirst(RegExp(r'0+$'), '');
      return (s, sciExp);
    }
    e--;
  }
}

BigInt _step(BigInt den, int e) => e >= 0 ? den * BigInt.from(10).pow(e) : den;

BigInt _scaled(BigInt x, int e) => e >= 0 ? x : x * BigInt.from(10).pow(-e);

int _log10Floor(double v) {
  var e = (v.abs()).toStringAsExponential(0);
  return int.parse(e.substring(e.indexOf('e') + 1));
}

(BigInt, BigInt)? _inRange(
  BigInt lo,
  BigInt hi,
  BigInt den,
  int e,
  bool inclusive,
) {
  final step = _step(den, e);
  final loN = _scaled(lo, e);
  final hiN = _scaled(hi, e);
  var kMin = _ceilDiv(loN, step);
  var kMax = hiN ~/ step;
  if (!inclusive) {
    if (kMin * step == loN) kMin += BigInt.one;
    if (kMax * step == hiN) kMax -= BigInt.one;
  }
  return kMin <= kMax ? (kMin, kMax) : null;
}

BigInt _ceilDiv(BigInt a, BigInt b) {
  final q = a ~/ b;
  return q * b == a ? q : q + BigInt.one;
}

BigInt _closest(BigInt num, BigInt den, int e, (BigInt, BigInt) range) {
  final step = _step(den, e);
  final n = _scaled(num, e);
  final down = n ~/ step;
  final twice = (n - down * step) * BigInt.two;
  var k = twice < step
      ? down
      : twice > step
      ? down + BigInt.one
      : (down.isEven ? down : down + BigInt.one);
  if (k < range.$1) k = range.$1;
  if (k > range.$2) k = range.$2;
  return k;
}

/// [n] with a comma between each group of three digits.
String thousands(int n) {
  final s = n.abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}
