import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/classifier.dart';
import 'package:repsilon/food/food_memory.dart';
import 'package:repsilon/food/nutrition.dart';
import 'package:repsilon/log/kotlin.dart';

Float32List _dense(Map<String, Object?> sparse) {
  final bytes = ByteData(4);
  final v = Float32List(embeddingSize);
  for (final MapEntry(:key, :value) in sparse.entries) {
    v[int.parse(key)] = (bytes..setInt32(0, value! as int)).getFloat32(0);
  }
  return v;
}

Map<String, int> _sparse(Float32List v) {
  final bytes = ByteData(4);
  return {
    for (final (i, x) in v.indexed)
      if (x.isNaN)
        '$i': 0x7fc00000
      else if ((bytes..setFloat32(0, x)).getInt32(0) case final bits
          when bits != 0)
        '$i': bits,
  };
}

List<Map<String, Object?>> _entries(FoodMemory m) => [
  for (final e in m.entries())
    {
      'photo': e.photo,
      'label': e.label,
      'low': e.kcalLow,
      'high': e.kcalHigh,
      'embedding': _sparse(e.embedding),
    },
];

void _remember(FoodMemory m, Map<String, Object?> op) => m.remember(
  op['photo']! as String,
  op['label']! as String,
  op['low']! as int,
  op['high']! as int,
  _dense(op['embedding']! as Map<String, Object?>),
);

final _model = [
  Prediction('Chicken rice bowl', toFloat(0.4), KcalRange(550, 750)),
  Prediction('Burrito bowl', toFloat(0.3), KcalRange(650, 900)),
  Prediction('Poke bowl', toFloat(0.2), KcalRange(450, 650)),
];

/// A file that notes, when it is renamed, whether its bytes were on the disk.
class _Disk extends Fake implements File {
  _Disk(this.path, this.renamed);

  @override
  final String path;
  final List<bool> renamed;
  var _safe = false;

  @override
  void writeAsBytesSync(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) => _safe = flush;

  @override
  File renameSync(String newPath) {
    renamed.add(_safe);
    return this;
  }
}

Object? _run(Map<String, Object?> input, Directory dir) {
  final file = File('${dir.path}/food-memory.bin');
  try {
    switch (input['kind']) {
      case 'write':
        final m = FoodMemory(file, cap: input['cap']! as int);
        for (final op in (input['ops']! as List).cast<Map<String, Object?>>()) {
          if (op['op'] == 'remember') {
            _remember(m, op);
          } else {
            m.forget((op['photos']! as List).cast<String>());
          }
        }
        return {
          'file': base64.encode(file.readAsBytesSync()),
          'entries': _entries(FoodMemory(file)),
        };
      case 'read':
        file.writeAsBytesSync(base64.decode(input['file']! as String));
        return {
          'entries': _entries(FoodMemory(file)),
          'setAside': File('${file.path}.old').existsSync(),
          'fileLeft': file.existsSync(),
        };
      default:
        final m = FoodMemory(file);
        for (final e in (input['entries']! as List)) {
          _remember(m, e as Map<String, Object?>);
        }
        final s = m.suggest(_dense(input['query']! as Map<String, Object?>));
        return {
          'suggest': s == null
              ? null
              : {
                  'label': s.label,
                  'score': s.score,
                  'low': s.kcalRange.low,
                  'high': s.kcalRange.high,
                  'why': s.why,
                },
          'merged': [for (final p in FoodMemory.merge(s, _model)) p.label],
          'merged1': [for (final p in FoodMemory.merge(s, _model, 1)) p.label],
        };
    }
  } on Object {
    return 'throws';
  }
}

Object? _floatScores(Object? out) {
  if (out case {'suggest': final Map<String, Object?> s}) {
    s['score'] = toFloat((s['score']! as num).toDouble());
  }
  return out;
}

void main() {
  test('food memory writes, reads and recalls as the Kotlin app does', () {
    final cases = (jsonDecode(
      File('test/fixtures/cases/food_memory.json').readAsStringSync(),
    ) as List).cast<Map<String, Object?>>();
    expect(cases, hasLength(94));
    final differ = <int>[];
    for (final (i, c) in cases.indexed) {
      final dir = Directory.systemTemp.createTempSync('memory');
      final got = _run(c['in']! as Map<String, Object?>, dir);
      dir.deleteSync(recursive: true);
      if (jsonEncode(got) != jsonEncode(_floatScores(c['out']))) differ.add(i);
    }
    expect(differ, isEmpty);
  });

  test('the threshold is the float 0.7, not the double', () {
    expect(FoodMemory.threshold, 0.699999988079071);
  });

  test('a label matches whatever its case, one UTF-16 unit at a time', () {
    expect(equalsIgnoreCase('Burrito bowl', 'burrito BOWL'), isTrue);
    expect(equalsIgnoreCase('Straße', 'STRASSE'), isFalse);
    expect(equalsIgnoreCase('İskender', 'i̇skender'), isFalse);
    expect(equalsIgnoreCase('ǅ', 'ǆ'), isTrue);
  });

  test('a photo stored again replaces what it had', () {
    final dir = Directory.systemTemp.createTempSync('memory');
    addTearDown(() => dir.deleteSync(recursive: true));
    final m = FoodMemory(File('${dir.path}/food-memory.bin'));
    final e = Float32List(embeddingSize)..[0] = 1;
    m
      ..remember('a.jpg', 'Pho', 400, 600, e)
      ..remember('a.jpg', 'Ramen', 500, 700, e);
    expect([for (final x in m.entries()) x.label], ['Ramen']);
    expect(m.has('a.jpg'), isTrue);
    expect(
      () => m.remember('b.jpg', 'Pho', 1, 2, Float32List(3)),
      throwsArgumentError,
    );
  });

  test('a save is on the disk before it replaces the old memory', () {
    final dir = Directory.systemTemp.createTempSync('memory');
    addTearDown(() => dir.deleteSync(recursive: true));
    final m = FoodMemory(File('${dir.path}/food-memory.bin'));
    final renamed = <bool>[];
    IOOverrides.runZoned(
      () => m.remember('a.jpg', 'Pho', 400, 600, Float32List(embeddingSize)),
      createFile: (path) => _Disk(path, renamed),
    );
    expect(renamed, [true]);
  });
}
