import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/classifier.dart';
import 'package:repsilon/food/nutrition.dart';

const _assets = '../app/src/main/assets/food';

List<Map<String, Object?>> _cases(String name) =>
    (jsonDecode(File('../oracle/cases/$name.json').readAsStringSync()) as List)
        .cast<Map<String, Object?>>();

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

/// The cosine a photo's embedding must keep against its pin. On the machine
/// that pinned it, LiteRT's built-in kernels against XNNPACK keep 0.976 or
/// more on these photos, while two different photos give 0.908 at most. A
/// BGR or transposed input keeps 0.995 or more, so only the tensor digests
/// catch those.
const _sameLook = 0.95;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'every synthetic photo becomes the tensor Kotlin feeds the model',
    () async {
      final cases = _cases('classifier');
      expect(cases, hasLength(50));
      final differ = <String>[];
      for (final c in cases) {
        final input = c['in'] as Map<String, Object?>;
        final out = c['out'] as Map<String, Object?>;
        final bytes = File('../oracle/cases/${input['file']}')
            .readAsBytesSync();
        expect(fnv(bytes), input['jpegFnv'], reason: '${input['file']}');
        final w = input['w'] as int;
        final h = input['h'] as int;
        final upright = await downscale(
          bytes,
          shortSide: (inputSize * math.max(w, h) / math.min(w, h)).ceil(),
        );
        final sq = await square(bytes);
        final got = sq == null ? null : fnv(tensorOf(sq).buffer.asUint8List());
        if (got != out['tensorFnv'] ||
            upright == null ||
            [upright.width, upright.height].join() !=
                (out['upright'] as List).join()) {
          differ.add('${input['file']}');
        }
      }
      expect(differ, isEmpty);
    },
  );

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

  test('on the host runtime the model sees each photo as it did when pinned', () async {
    final model = File('$_assets/model.tflite').readAsBytesSync();
    final classifier = Classifier(
      await Classifier.interpreter(model),
      _labels(),
    );
    final pin = File('test/food/fixtures/classifier_host.json');
    final got = <String, Float32List>{};
    for (final c in _cases('classifier')) {
      final file = (c['in'] as Map<String, Object?>)['file'] as String;
      final bytes = File('../oracle/cases/$file').readAsBytesSync();
      got[file] = (await classifier.embedSquare((await square(bytes))!))!;
    }
    await classifier.close();
    if (Platform.environment['GZCLP_UPDATE_PIN'] != null) {
      pin.writeAsStringSync(
        '${const JsonEncoder.withIndent(' ').convert({for (final MapEntry(:key, :value) in got.entries) key: base64.encode(value.buffer.asUint8List())})}\n',
      );
    }
    final want = jsonDecode(pin.readAsStringSync()) as Map<String, Object?>;
    expect(want.keys, got.keys);
    final differ = <String>[];
    var least = 1.0;
    for (final MapEntry(:key, :value) in want.entries) {
      final w = base64.decode(value! as String).buffer.asFloat32List();
      final g = got[key]!;
      var cos = 0.0;
      for (var i = 0; i < embeddingSize; i++) {
        cos += w[i] * g[i];
      }
      least = math.min(least, cos);
      if (cos < _sameLook) differ.add('$key ${cos.toStringAsFixed(4)}');
    }
    stdout.writeln('least cosine to the pin: ${least.toStringAsFixed(6)}');
    expect(differ, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
