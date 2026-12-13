import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/ui/muscle_map.dart';
import 'package:repsilon/ui/muscle_paths.dart';

void main() {
  test('the paths are the Kotlin app\'s', () {
    expect(
      musclePaths,
      File('../app/src/main/resources/dev/gzclp/tracker/ui/muscles.txt')
          .readAsStringSync(),
    );
  });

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
}
