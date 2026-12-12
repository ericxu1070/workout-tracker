import 'dart:io';

import 'package:repsilon/log/digest.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';
import 'package:test/test.dart';

const _traps = 'test/log/fixtures/traps';

void main() {
  final logs =
      Directory(_traps)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.jsonl'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('every trap log is here', () => expect(logs.length, 14));

  for (final log in logs) {
    final name = log.uri.pathSegments.last.replaceAll('.jsonl', '');
    test(name.replaceAll('_', ' '), () {
      final lines = logLines(log.readAsBytesSync());
      final expected = File('$_traps/$name.kotlin-digest').readAsStringSync();
      if (expected.startsWith('threw DateTimeParseException')) {
        expect(
          () => digest(lines, Day(2030, 3, 15)),
          throwsA(isA<FormatException>()),
        );
      } else {
        expect(digest(lines, Day(2030, 3, 15)), expected);
      }
    });
  }
}
