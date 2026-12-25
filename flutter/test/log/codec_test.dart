import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/json.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/streak.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

String _bits(double d) {
  final b = ByteData(8)..setFloat64(0, d);
  return BigInt.from(b.getUint64(0)).toUnsigned(64).toRadixString(16);
}

double _fromBits(String hex) =>
    (ByteData(8)
          ..setUint64(0, BigInt.parse(hex, radix: 16).toSigned(64).toInt()))
        .getFloat64(0);

double _floatFromBits(String hex) =>
    (ByteData(4)..setUint32(0, int.parse(hex, radix: 16))).getFloat32(0);

final _answers = <String, String Function(String)>{
  'decode': (l) {
    final e = LogCodec.decode(l);
    return e == null ? 'null' : LogCodec.encode(e);
  },
  'ts': (s) {
    final t = Stamp.tryParse(s);
    return t == null ? 'ERR' : '$t ${t.format()} ${t.epochSecond}';
  },
  'food': (s) => '${mealTime(s)} ${scanTime(s)}',
  'toint': (s) => '${toIntOrNull(s)}',
  'dparse': (s) {
    final d = parseJavaDouble(s);
    if (d == null) return 'ERR';
    return d.isNaN
        ? '7ff8000000000000 NaN'
        : '${_bits(d)} ${doubleToString(d)}';
  },
  'dstr': (s) => doubleToString(_fromBits(s)),
  'fstr': (s) => floatToString(_floatFromBits(s)),
  'utf8': (h) => readLogText([
    for (var i = 0; i < h.length; i += 2)
      int.parse(h.substring(i, i + 2), radix: 16),
  ]).codeUnits.map((c) => c.toRadixString(16).padLeft(4, '0')).join(' '),
};

void main() {
  final cases = [
    for (final l in File(
      'test/log/fixtures/kotlin-codec.jsonl',
    ).readAsLinesSync())
      (jsonDecode(l) as List).cast<String>(),
  ];

  for (final kind in _answers.keys) {
    test('$kind matches every Kotlin answer', () {
      final mine = [
        for (final c in cases)
          if (c[0] == kind) c,
      ];
      expect(mine, isNotEmpty);
      final wrong = [
        for (final c in mine)
          if (_answers[kind]!(c[1]) case final got when got != c[2])
            '${c[1]}\n  kotlin: ${c[2]}\n  dart:   $got',
      ];
      expect(wrong, isEmpty);
    });
  }

  group('boundaries', () {
    const base =
        '{"v":2,"seq":1,"ts":"2030-03-04T18:00:00-08:00","type":"water",'
        '"id":"w","at":"2030-03-04T18:00:00-08:00","ml":250}';
    String? roundTrip(String line) {
      final e = LogCodec.decode(line);
      return e == null ? null : LogCodec.encode(e);
    }

    test('v is read as an Int, so "2" and 2e0 pass and 2.0 does not', () {
      expect(roundTrip(base.replaceFirst('"v":2', '"v":"2"')), base);
      expect(roundTrip(base.replaceFirst('"v":2', '"v":2e0')), base);
      expect(roundTrip(base.replaceFirst('"v":2', '"v":2.0')), isNull);
    });

    test('an unknown type or field is skipped or ignored', () {
      expect(roundTrip(base.replaceFirst('"water"', '"nope"')), isNull);
      expect(
        roundTrip(base.replaceFirst('"ml":250', '"ml":250,"new":1')),
        base,
      );
    });

    test('a missing optional field takes the Kotlin default', () {
      final start =
          '{"v":2,"seq":3,"ts":"2030-03-04T18:00:00-08:00",'
          '"type":"session_start","session_id":"s","program":"gzclp","day":"A1"}';
      expect(
        roundTrip(start),
        start.replaceFirst(
          '"day":"A1"}',
          '"day":"A1","mode":"program","counts":true}',
        ),
      );
    });

    test('an explicit null on a field with a default rejects the line', () {
      final start =
          '{"v":2,"seq":3,"ts":"2030-03-04T18:00:00-08:00",'
          '"type":"session_start","session_id":"s","program":"gzclp",'
          '"day":"A1","mode":null}';
      expect(roundTrip(start), isNull);
    });

    test('a timestamp clamps the day and rolls 24:00 like java.time', () {
      expect(
        Stamp.tryParse('2030-02-30T10:00:00Z').toString(),
        '2030-02-28T10:00Z',
      );
      expect(
        Stamp.tryParse('2030-03-04T24:00:00-08:00').toString(),
        '2030-03-05T00:00-08:00',
      );
      expect(Stamp.tryParse('2030-03-04T10:00:00+18:01'), isNull);
      expect(
        Stamp.tryParse('2030-03-04T10:00:00-00:00').toString(),
        '2030-03-04T10:00Z',
      );
    });

    test('a lone surrogate escape decodes to one UTF-16 unit', () {
      final e = LogCodec.decode(
        base.replaceFirst('"id":"w"', r'"id":"\uD83D"'),
      );
      expect((e!.event as WaterLogged).id.length, 1);
    });
  });
}
