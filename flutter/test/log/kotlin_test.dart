import 'package:repsilon/log/kotlin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Int math wraps at 32 bits', () {
    expect(i32(2147483647 + 1), -2147483648);
    expect(i32(-2147483648 - 1), 2147483647);
    expect(i32(429496730 * 5), -2147483646);
  });

  test('roundToInt rounds half up and clamps, unlike Dart round', () {
    expect(roundToInt(-2.5), -2);
    expect((-2.5).round(), -3);
    expect(roundToInt(2.5), 3);
    expect(roundToInt(-0.5), 0);
    expect(roundToInt(1e300), 2147483647);
    expect(roundToInt(-1e300), -2147483648);
    expect(() => roundToInt(double.nan), throwsArgumentError);
  });

  test('integer division truncates toward zero, as in Kotlin', () {
    expect(-7 ~/ 2, -3);
    expect((-7).remainder(2), -1);
  });

  test('sortedWith is stable and maxWithOrNull keeps the first maximum', () {
    final xs = [(1, 'a'), (0, 'b'), (1, 'c'), (0, 'd')];
    expect(sortedWith(xs, (a, b) => a.$1.compareTo(b.$1)), [
      (0, 'b'),
      (0, 'd'),
      (1, 'a'),
      (1, 'c'),
    ]);
    expect(maxWithOrNull(xs, (a, b) => a.$1.compareTo(b.$1)), (1, 'a'));
    expect(sortedByDescending(xs, (x) => x.$1).first, (1, 'a'));
  });

  test('Kotlin whitespace, trim and lowercase', () {
    expect(isBlank(' \u001c\t'), isTrue);
    expect(isBlank('\u0085'), isFalse);
    expect(trim('  x 　'), 'x');
    expect(lowercase('İ'), 'i̇');
    expect(lowercase('PULL_UP'), 'pull_up');
  });

  test('toIntOrNull takes a plus sign and Unicode digits', () {
    expect(toIntOrNull('+12'), 12);
    expect(toIntOrNull('٣'), 3);
    expect(toIntOrNull('2147483648'), isNull);
    expect(toIntOrNull('-2147483648'), -2147483648);
    expect(toIntOrNull(' 1'), isNull);
  });

  test('doubles and floats print as Java prints them', () {
    expect(doubleToString(170.4), '170.4');
    expect(doubleToString(1e7), '1.0E7');
    expect(doubleToString(9999999.5), '9999999.5');
    expect(doubleToString(0.001), '0.001');
    expect(doubleToString(9.9e-4), '9.9E-4');
    expect(doubleToString(-0.0), '-0.0');
    expect(doubleToString(1e-323), '9.9E-324');
    expect(doubleToString(double.infinity), 'Infinity');
    expect(floatToString(toFloat(0.1)), '0.1');
    expect(floatToString(toFloat(1 / 3)), '0.33333334');
  });

  test('a log keeps a leading byte order mark, as Java reads it', () {
    expect(readLogText([0xef, 0xbb, 0xbf, 0x7b]), '\ufeff{');
    expect(logLines([0xef, 0xbb, 0xbf, 0x0a, 0x7b, 0x0a, 0x20]), [
      '\ufeff',
      '{',
    ]);
  });

  test('a log drops what follows its last newline, an append in progress', () {
    List<String> read(String s) => logLines(s.codeUnits);
    expect(read('{"a":1}\n{"b":'), ['{"a":1}']);
    expect(read('{"a":1}\n{"b":2}\n'), ['{"a":1}', '{"b":2}']);
    expect(read('{"a":1}'), isEmpty);
    expect(read('a\r\nb\rc\n'), ['a', 'b', 'c']);
    expect(read('a\nb\r'), ['a']);
    expect(read(''), isEmpty);
  });

  test('lines splits like Kotlin lines()', () {
    expect(kotlinLines('a\r\nb\rc\n'), ['a', 'b', 'c', '']);
  });
}
