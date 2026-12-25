import 'dart:io';

import '../log/digest.dart';

import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

const _traps = 'test/log/fixtures/traps';

void main() {
  final logs =
      Directory(_traps)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.jsonl'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('every trap log is here', () => expect(logs.length, 17));

  for (final log in logs) {
    final name = log.uri.pathSegments.last.replaceAll('.jsonl', '');
    test(name.replaceAll('_', ' '), () {
      final lines = logLines(log.readAsBytesSync());
      final changed = File('$_traps/$name.changed-digest');
      final kotlin = File('$_traps/$name.kotlin-digest');
      expect(kotlin.existsSync(), isTrue);
      final expected = (changed.existsSync() ? changed : kotlin)
          .readAsStringSync();
      expect(digest(lines, Day(2030, 3, 15)), expected);
    });
  }
}
