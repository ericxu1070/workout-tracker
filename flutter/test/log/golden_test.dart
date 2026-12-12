import 'dart:io';

import 'package:repsilon/log/digest.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';
import 'package:test/test.dart';

const fixtures = '../app/src/test/resources/fixtures';

void main() {
  test('the golden log folds to the Kotlin digest, byte for byte', () {
    final lines = [
      for (final l in kotlinLines(
        File('$fixtures/golden-log.jsonl').readAsStringSync(),
      ))
        if (!isBlank(l)) l,
    ];
    expect(
      digest(lines, Day(2030, 3, 15)),
      File('$fixtures/golden-log.digest.txt').readAsStringSync(),
    );
  });
}
