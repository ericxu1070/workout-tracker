import 'dart:io';

import '../log/digest.dart';

import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

const fixtures = 'test/fixtures/logs';

final _kotlin = File('$fixtures/golden-log.digest.txt');
final _changed = File('$fixtures/golden-log.changed-digest.txt');

/// The golden log's digest in Dart: Kotlin's, or where the port changes it
/// on purpose, `golden-log.changed-digest.txt`.
String goldenDigest() =>
    (_changed.existsSync() ? _changed : _kotlin).readAsStringSync();

const _changedIds = {'inverted_row', 'bulgarian_split_squat'};

int _indent(String line) => line.length - line.trimLeft().length;

Iterable<String> _withParents(List<String> lines, int i) sync* {
  var depth = _indent(lines[i]);
  yield lines[i];
  for (var j = i - 1; j >= 0 && depth > 0; j--) {
    if (_indent(lines[j]) < depth) {
      depth = _indent(lines[j]);
      yield lines[j];
    }
  }
}

List<String> drift(List<String> kotlin, List<String> dart) => [
  if (kotlin.length != dart.length)
    'lines: ${kotlin.length} in Kotlin, ${dart.length} in Dart',
  for (final (i, k) in kotlin.indexed)
    if (i < dart.length &&
        k != dart[i] &&
        !_withParents(
          kotlin,
          i,
        ).any((l) => _changedIds.any((id) => l.contains('"$id"'))))
      '${i + 1}: $k',
];

void main() {
  test('the golden log folds to its digest, byte for byte', () {
    final lines = logLines(
      File('$fixtures/golden-log.jsonl').readAsBytesSync(),
    );
    expect(digest(lines, Day(2030, 3, 15)), goldenDigest());
  });

  test('the changed digest differs from Kotlin only on the inverted row and '
      'the Bulgarian split squat', () {
    if (!_changed.existsSync()) return;
    expect(drift(_kotlin.readAsLinesSync(), _changed.readAsLinesSync()), []);
  });

  test('a changed line of any other exercise is drift', () {
    const kotlin = ['lifts', ' lift "squat"', '  now weight=100'];
    expect(drift(kotlin, ['lifts', ' lift "squat"', '  now weight=90']), [
      '3:   now weight=100',
    ]);
    expect(
      drift(
        [' lift "inverted_row"', '  now weight=85'],
        [' lift "inverted_row"', '  now weight=119'],
      ),
      [],
    );
  });
}
