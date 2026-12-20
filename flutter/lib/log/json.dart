import 'dart:math' as math;
import 'dart:typed_data';

import 'kotlin.dart';

sealed class Json {}

final class JsonObject extends Json {
  JsonObject(this.fields);

  final Map<String, Json> fields;
}

final class JsonArray extends Json {
  JsonArray(this.items);

  final List<Json> items;
}

sealed class JsonPrimitive extends Json {
  String get content;
}

final class JsonLiteral extends JsonPrimitive {
  JsonLiteral(this.content, {required this.isString});

  @override
  final String content;
  final bool isString;
}

final class JsonNull extends JsonPrimitive {
  @override
  String get content => 'null';
}

final class JsonReject implements Exception {
  const JsonReject(this.message);

  final String message;

  @override
  String toString() => 'JsonReject: $message';
}

Never _fail(String message) => throw JsonReject(message);

const _other = 0;
const _string = 1;
const _escape = 2;
const _space = 3;
const _comma = 4;
const _colon = 5;
const _beginObj = 6;
const _endObj = 7;
const _beginList = 8;
const _endList = 9;
const _eof = 10;
const _invalid = 127;

int _tokenClass(int c) {
  if (c >= 0x7e) return _other;
  return switch (c) {
    0x09 || 0x0a || 0x0d || 0x20 => _space,
    < 0x20 => _invalid,
    0x2c => _comma,
    0x3a => _colon,
    0x7b => _beginObj,
    0x7d => _endObj,
    0x5b => _beginList,
    0x5d => _endList,
    0x22 => _string,
    0x5c => _escape,
    _ => _other,
  };
}

bool _isWs(int c) => c == 0x20 || c == 0x0a || c == 0x0d || c == 0x09;

final class _Lexer {
  _Lexer(this.source);

  final String source;
  int pos = 0;

  int get length => source.length;

  int skipWhitespaces() {
    while (pos < length && _isWs(source.codeUnitAt(pos))) {
      pos++;
    }
    return pos;
  }

  int consumeNextToken() {
    while (pos < length) {
      final c = source.codeUnitAt(pos++);
      if (_isWs(c)) continue;
      return _tokenClass(c);
    }
    pos = length;
    return _eof;
  }

  int peekNextToken() {
    skipWhitespaces();
    return pos < length ? _tokenClass(source.codeUnitAt(pos)) : _eof;
  }

  bool canConsumeValue() {
    skipWhitespaces();
    if (pos >= length) return false;
    final c = source.codeUnitAt(pos);
    return c != 0x7d && c != 0x5d && c != 0x3a && c != 0x2c;
  }

  void expect(int token) {
    if (consumeNextToken() != token) _fail('Expected token $token');
  }

  void expectQuote() {
    while (pos < length) {
      final c = source.codeUnitAt(pos++);
      if (_isWs(c)) continue;
      if (c == 0x22) return;
      _fail('Expected quotation mark');
    }
    _fail('Expected quotation mark, got EOF');
  }

  String consumeString() {
    expectQuote();
    final start = pos;
    final close = source.indexOf('"', start);
    if (close < 0) _fail('Unterminated string');
    for (var i = start; i < close; i++) {
      if (source.codeUnitAt(i) == 0x5c) return _slowString(start, i);
    }
    pos = close + 1;
    return source.substring(start, close);
  }

  String _slowString(int start, int at) {
    final out = StringBuffer();
    var last = start;
    var current = at;
    while (source.codeUnitAt(current) != 0x22) {
      if (source.codeUnitAt(current) == 0x5c) {
        out.write(source.substring(last, current));
        current = _escapeAt(current + 1, out);
        if (current >= length) _fail('Unexpected EOF');
        last = current;
      } else if (++current >= length) {
        _fail('Unexpected EOF');
      }
    }
    out.write(source.substring(last, current));
    pos = current + 1;
    return out.toString();
  }

  int _escapeAt(int at, StringBuffer out) {
    if (at >= length) _fail('Expected escape sequence to continue, got EOF');
    final c = source.codeUnitAt(at);
    if (c == 0x75) {
      final start = at + 1;
      if (start + 4 >= length) _fail('Unexpected EOF during unicode escape');
      var v = 0;
      for (var i = start; i < start + 4; i++) {
        v = v * 16 + _hex(source.codeUnitAt(i));
      }
      out.writeCharCode(v);
      return start + 4;
    }
    final mapped = switch (c) {
      0x62 => 0x08,
      0x74 => 0x09,
      0x6e => 0x0a,
      0x66 => 0x0c,
      0x72 => 0x0d,
      0x2f || 0x22 || 0x5c => c,
      _ => _fail('Invalid escaped char'),
    };
    out.writeCharCode(mapped);
    return at + 1;
  }

  int _hex(int c) => switch (c) {
    >= 0x30 && <= 0x39 => c - 0x30,
    >= 0x61 && <= 0x66 => c - 0x61 + 10,
    >= 0x41 && <= 0x46 => c - 0x41 + 10,
    _ => _fail('Invalid hex char'),
  };

  String consumeUnquoted() {
    skipWhitespaces();
    if (pos >= length) _fail('EOF');
    if (_tokenClass(source.codeUnitAt(pos)) != _other) {
      _fail('Expected beginning of the string');
    }
    final start = pos;
    while (pos < length && _tokenClass(source.codeUnitAt(pos)) == _other) {
      pos++;
    }
    return source.substring(start, pos);
  }

  Json read() => switch (peekNextToken()) {
    _string => JsonLiteral(consumeString(), isString: true),
    _other => _unquoted(consumeUnquoted()),
    _beginObj => _readObject(),
    _beginList => _readArray(),
    _ => _fail('Cannot read Json element'),
  };

  Json _unquoted(String s) =>
      s == 'null' ? JsonNull() : JsonLiteral(s, isString: false);

  JsonObject _readObject() {
    var last = consumeNextToken();
    if (last != _beginObj) _fail('Expected {');
    if (peekNextToken() == _comma) _fail('Unexpected leading comma');
    final fields = <String, Json>{};
    while (canConsumeValue()) {
      final key = consumeString();
      expect(_colon);
      fields[key] = read();
      last = consumeNextToken();
      if (last == _comma) continue;
      if (last == _endObj) break;
      _fail('Expected end of the object or comma');
    }
    if (last == _beginObj) {
      expect(_endObj);
    } else if (last == _comma) {
      _fail('Trailing comma');
    }
    return JsonObject(fields);
  }

  JsonArray _readArray() {
    var last = consumeNextToken();
    if (peekNextToken() == _comma) _fail('Unexpected leading comma');
    final items = <Json>[];
    while (canConsumeValue()) {
      items.add(read());
      last = consumeNextToken();
      if (last != _comma && last != _endList) {
        _fail('Expected end of the array or comma');
      }
    }
    if (last == _beginList) {
      expect(_endList);
    } else if (last == _comma) {
      _fail('Trailing comma');
    }
    return JsonArray(items);
  }

  int consumeNumericLiteral() {
    var current = skipWhitespaces();
    if (current >= length) _fail('EOF');
    final hasQuotation = source.codeUnitAt(current) == 0x22;
    if (hasQuotation && ++current == length) _fail('EOF');
    var accumulator = 0;
    var exponentAccumulator = 0;
    var isNegative = false;
    var isExponentPositive = false;
    var hasExponent = false;
    final start = current;
    while (current != length) {
      final ch = source.codeUnitAt(current);
      if ((ch == 0x65 || ch == 0x45) && !hasExponent) {
        if (current == start) _fail('Unexpected symbol in numeric literal');
        isExponentPositive = true;
        hasExponent = true;
        ++current;
        continue;
      }
      if (ch == 0x2d && hasExponent) {
        if (current == start) _fail('Unexpected symbol in numeric literal');
        isExponentPositive = false;
        ++current;
        continue;
      }
      if (ch == 0x2b && hasExponent) {
        if (current == start) _fail('Unexpected symbol in numeric literal');
        isExponentPositive = true;
        ++current;
        continue;
      }
      if (ch == 0x2d) {
        if (current != start) _fail('Unexpected symbol in numeric literal');
        isNegative = true;
        ++current;
        continue;
      }
      if (_tokenClass(ch) != _other) break;
      ++current;
      final digit = ch - 0x30;
      if (digit < 0 || digit > 9) _fail('Unexpected symbol in numeric literal');
      if (hasExponent) {
        exponentAccumulator = exponentAccumulator * 10 + digit;
        continue;
      }
      accumulator = accumulator * 10 - digit;
      if (accumulator > 0) _fail('Numeric value overflow');
    }
    final hasChars = current != start;
    if (start == current || (isNegative && start == current - 1)) {
      _fail('Expected numeric literal');
    }
    if (hasQuotation) {
      if (!hasChars || current >= length) _fail('EOF');
      if (source.codeUnitAt(current) != 0x22) {
        _fail('Expected closing quotation mark');
      }
      ++current;
    }
    pos = current;
    if (hasExponent) {
      final e = exponentAccumulator.toDouble();
      final d =
          accumulator.toDouble() *
          math.pow(10.0, isExponentPositive ? e : -e).toDouble();
      if (d > 9223372036854775807.0 || d < -9223372036854775808.0) {
        _fail('Numeric value overflow');
      }
      if (d.floorToDouble() != d) _fail('Not an integer');
      accumulator = d.toInt();
    }
    if (isNegative) return accumulator;
    if (accumulator != -0x8000000000000000) return -accumulator;
    _fail('Numeric value overflow');
  }
}

Json parseJson(String source) {
  final lexer = _Lexer(source);
  final result = lexer.read();
  if (lexer.consumeNextToken() != _eof) _fail('Expected EOF');
  return result;
}

int parseLong(String content) {
  final lexer = _Lexer(content);
  final result = lexer.consumeNumericLiteral();
  if (lexer.consumeNextToken() != _eof) _fail('Expected a single number');
  return result;
}

int parseInt(String content) {
  final v = parseLong(content);
  if (v != i32(v)) _fail('Not an Int');
  return v;
}

bool? parseBoolean(String content) {
  if (_equalsIgnoreCase(content, 'true')) return true;
  if (_equalsIgnoreCase(content, 'false')) return false;
  return null;
}

bool _equalsIgnoreCase(String s, String lower) {
  if (s.length != lower.length) return false;
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    final x = lower.codeUnitAt(i);
    if (c != x && c != x - 0x20 && !(x == 0x73 && c == 0x17f)) return false;
  }
  return true;
}

String _javaTrim(String s) {
  var start = 0;
  var end = s.length;
  while (start < end && s.codeUnitAt(start) <= 0x20) {
    start++;
  }
  while (end > start && s.codeUnitAt(end - 1) <= 0x20) {
    end--;
  }
  return s.substring(start, end);
}

final _hexFloat = RegExp(
  r'^([-+])?0[xX](?:([0-9a-fA-F]+)\.?|([0-9a-fA-F]*)\.([0-9a-fA-F]+))[pP]([-+])?([0-9]+)[fFdD]?$',
);

double? parseJavaDouble(String content) {
  final s = _javaTrim(content);
  if (s.isEmpty) return null;
  var i = 0;
  var negative = false;
  if (s[0] == '-' || s[0] == '+') {
    negative = s[0] == '-';
    i = 1;
  }
  if (i >= s.length) return null;
  final c = s[i];
  if (c == 'N') return s.substring(i) == 'NaN' ? double.nan : null;
  if (c == 'I') {
    if (s.substring(i) != 'Infinity') return null;
    return negative ? double.negativeInfinity : double.infinity;
  }
  if (c == '0' && i + 1 < s.length && (s[i + 1] == 'x' || s[i + 1] == 'X')) {
    return _hexDouble(s);
  }
  final m = RegExp(r'^(\d*)(?:\.(\d*))?(?:[eE]([-+]?)(\d+))?[fFdD]?$')
      .firstMatch(s.substring(i));
  if (m == null) return null;
  final whole = m[1]!;
  final frac = m[2] ?? '';
  if (whole.isEmpty && frac.isEmpty) return null;
  final digits = (whole + frac).replaceFirst(RegExp('^0+'), '');
  final significant = digits.replaceFirst(RegExp(r'0+$'), '');
  if (significant.isEmpty) return negative ? -0.0 : 0.0;
  var exp = 0;
  if (m[4] != null) {
    final limit = 324 + digits.length;
    final big = BigInt.parse(m[4]!);
    if (big > BigInt.from(limit)) return _signed(negative, up: m[3] != '-');
    exp = m[3] == '-' ? -big.toInt() : big.toInt();
  }
  final v = double.parse('${whole.isEmpty ? '0' : whole}.${frac}0e$exp');
  return negative ? -v : v;
}

double _signed(bool negative, {required bool up}) => up
    ? (negative ? double.negativeInfinity : double.infinity)
    : (negative ? -0.0 : 0.0);

double? _hexDouble(String s) {
  final m = _hexFloat.firstMatch(s);
  if (m == null) return null;
  final fracDigits = m[4] ?? '';
  final sig = BigInt.parse('0${m[2] ?? m[3] ?? ''}$fracDigits', radix: 16);
  final negative = m[1] == '-';
  if (sig == BigInt.zero) return negative ? -0.0 : 0.0;
  final up = m[5] != '-';
  final exp = BigInt.parse(m[6]!);
  if (exp > BigInt.from(0x7fffffff)) return _signed(negative, up: up);
  final e2 = (up ? exp.toInt() : -exp.toInt()) - 4 * fracDigits.length;
  final v = _roundBinary(sig, e2);
  return negative ? -v : v;
}

double _roundBinary(BigInt sig, int e2) {
  final n = sig.bitLength;
  final top = n - 1 + e2;
  if (top > 1023) return double.infinity;
  final keep = top >= -1022 ? 53 : top + 1075;
  if (keep < 0) return 0.0;
  final shift = n - keep;
  var rounded = sig;
  if (shift > 0) {
    rounded = sig >> shift;
    final rem = sig - (rounded << shift);
    final half = BigInt.one << (shift - 1);
    if (rem > half || (rem == half && rounded.isOdd)) rounded += BigInt.one;
  }
  final scale = e2 + (shift > 0 ? shift : 0);
  if (rounded == BigInt.zero) return 0.0;
  if (rounded.bitLength - 1 + scale > 1023) return double.infinity;
  return rounded.toDouble() * _pow2(scale ~/ 2) * _pow2(scale - scale ~/ 2);
}

double _pow2(int n) =>
    (ByteData(8)..setUint64(0, (1023 + n) << 52)).getFloat64(0);

double parseDoubleContent(String content) {
  final v = parseJavaDouble(content);
  if (v == null) _fail('Not a double');
  if (!v.isFinite) _fail('Special floating point value');
  return v;
}

String quote(String value) {
  final out = StringBuffer('"');
  for (final c in value.codeUnits) {
    switch (c) {
      case 0x22:
        out.write(r'\"');
      case 0x5c:
        out.write(r'\\');
      case 0x09:
        out.write(r'\t');
      case 0x08:
        out.write(r'\b');
      case 0x0a:
        out.write(r'\n');
      case 0x0d:
        out.write(r'\r');
      case 0x0c:
        out.write(r'\f');
      case < 0x20:
        out.write('\\u${c.toRadixString(16).padLeft(4, '0')}');
      default:
        out.writeCharCode(c);
    }
  }
  out.write('"');
  return out.toString();
}
