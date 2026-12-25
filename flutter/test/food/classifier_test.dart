import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/classifier.dart';
import 'package:repsilon/food/nutrition.dart';

const _assets = 'assets/food';

List<Map<String, Object?>> _cases(String name) => (jsonDecode(
  File('test/fixtures/cases/$name.json').readAsStringSync(),
) as List).cast<Map<String, Object?>>();

String fnv(List<int> bytes) {
  var h = 0xcbf29ce484222325;
  for (final b in bytes) {
    h = (h ^ b) * 0x100000001b3;
  }
  String hex(int v) => v.toUnsigned(32).toRadixString(16).padLeft(8, '0');
  return hex(h >> 32) + hex(h);
}

Labels _labels() => Labels.parse(
  labels: File('$_assets/labels.txt').readAsStringSync(),
  text: File('$_assets/text.bin').readAsBytesSync(),
  calories: File('$_assets/calories.json').readAsStringSync(),
);

Float32List _floats(List<Object?> xs) =>
    Float32List.fromList([for (final x in xs) (x as num).toDouble()]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'what is not a photo gets no tensor, as Kotlin returns no guesses',
    () async {
      expect(
        await square(Uint8List.fromList(utf8.encode('not a jpeg'))),
        isNull,
      );
      expect(await square(Uint8List(0)), isNull);
    },
  );

  test('labels rank as Kotlin ranks them, to the float', () {
    final labels = _labels();
    expect(labels.names, hasLength(312));
    final cases = _cases('classifier_scores');
    final differ = <int>[];
    for (final (i, c) in cases.indexed) {
      final input = c['in'] as Map<String, Object?>;
      final got = labels.scored(
        _floats(input['embedding'] as List),
        input['k'] as int,
      );
      final want = [
        for (final p in (c['out'] as List).cast<Map<String, Object?>>())
          Prediction(
            p['label'] as String,
            _floats([p['score']])[0],
            KcalRange(p['low'] as int, p['high'] as int),
          ),
      ];
      if (got.toString() != want.toString()) differ.add(i);
    }
    expect(cases, hasLength(34));
    expect(differ, isEmpty);
  });

  test('a table the wrong size for the labels ranks nothing', () {
    final labels = Labels.parse(
      labels: 'Tea\r\nPie\n\n',
      text: Uint8List(2 * embeddingSize * 2 - 2),
      calories: '{"Tea": [0, 10]}',
    );
    expect(labels.names, ['Tea', 'Pie']);
    expect(labels.usable, isFalse);
    expect(labels.scored(Float32List(embeddingSize), 3), isEmpty);
  });

  test('an empty embedding is no embedding; any other is made unit', () {
    expect(normalized(Float32List(embeddingSize)), isNull);
    expect(normalized(Float32List(embeddingSize)..[0] = 0.7), isNull);
    final v = normalized(
      Float32List(embeddingSize)
        ..[0] = 3
        ..[1] = 4,
    )!;
    expect(
      [v[0], v[1]],
      [
        _floats([0.6])[0],
        _floats([0.8])[0],
      ],
    );
  });
}
