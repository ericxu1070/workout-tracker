import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every corner on the phone comes from Radii (ADR 42)', () {
    final literal = RegExp(r'Radius\.circular\(\s*[\d.]');
    final found = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('ui/theme.dart') &&
            !f.path.contains('/desktop/'))
          for (final (i, line) in f.readAsLinesSync().indexed)
            if (literal.hasMatch(line)) '${f.path}:${i + 1}: ${line.trim()}',
    ];
    expect(found, isEmpty);
  });
}
