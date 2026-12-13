import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/ui/muscle_map.dart';
import 'package:repsilon/ui/muscle_paths.dart';

import '../kotlin_app.dart';

void main() {
  test('the paths are the Kotlin app\'s', () {
    expect(
      musclePaths,
      File('$kotlinApp/src/main/resources/dev/gzclp/tracker/ui/muscles.txt')
          .readAsStringSync(),
    );
  }, skip: withoutKotlin);

  test('every view keeps every region, each inside its box', () {
    final lines = musclePaths.split('\n').where((l) => l.isNotEmpty);
    for (final MapEntry(key: id, value: v) in bodyViews.entries) {
      final regions = lines.where((l) => l.startsWith('$id ')).length;
      expect(v.parts.length + 1, regions, reason: id);
      for (final (_, path) in [...v.parts, (null, v.outline)]) {
        final b = path.getBounds();
        expect(b.isEmpty, isFalse, reason: id);
        expect(v.box.inflate(1).contains(b.topLeft), isTrue, reason: id);
        expect(v.box.inflate(1).contains(b.bottomRight), isTrue, reason: id);
      }
    }
    expect(bodyViews.keys, unorderedEquals(['mf', 'mb', 'ff', 'fb']));
  });

  test('each body shows every muscle on its front or its rear', () {
    for (final g in ['m', 'f']) {
      final shown = {
        for (final side in ['f', 'b'])
          for (final (m, _) in bodyViews['$g$side']!.parts) ?m,
      };
      expect(shown, Muscle.values.toSet(), reason: g);
    }
  });

  test('muscleAt picks what Kotlin picks at every sampled point, with no '
      'slop and with a finger\'s', () {
    final cases = jsonDecode(
      File('../oracle/cases/muscle_at.json').readAsStringSync(),
    ) as List<Object?>;
    var points = 0;
    final wrong = <String>[];
    for (final c in cases.cast<Map<String, Object?>>()) {
      final input = c['in']! as Map<String, Object?>;
      final view = bodyViews[input['view']! as String]!;
      final slop = (input['slop']! as num).toDouble();
      for (final [x as num, y as num, name]
          in (c['out']! as List<Object?>).cast<List<Object?>>()) {
        points++;
        final got = muscleAt(view, Offset(x.toDouble(), y.toDouble()), slop);
        if (got?.constant != name) {
          wrong.add('${input['view']} $slop $x,$y: $got, Kotlin $name');
        }
      }
    }
    expect(points, 11269);
    expect(wrong, isEmpty);
  });
}
