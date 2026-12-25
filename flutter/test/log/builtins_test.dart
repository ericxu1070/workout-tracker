import 'dart:io';

import 'package:repsilon/log/app_state.dart';

import '../log/digest.dart';

import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';
import 'package:flutter_test/flutter_test.dart';

const fixtures = 'test/fixtures/logs';

List<String> _lines() =>
    logLines(File('$fixtures/builtins-log.jsonl').readAsBytesSync());

SetLogged _plank(AppState s) => s.oneOffs.values
    .expand((r) => r.sets)
    .firstWhere((x) => x.exercise == 'high_plank');

void main() {
  test('a log that defines the new moves itself folds to the Kotlin '
      'digest, byte for byte', () {
    expect(
      digest(_lines(), Day(2030, 3, 15)),
      File('$fixtures/builtins-log.digest.txt').readAsStringSync(),
    );
  });

  test('the new moves fill in only for ids the log never defined', () {
    final entries = [for (final l in _lines()) ?LogCodec.decode(l)];
    final own = AppState.fold(entries);
    final builtIn = AppState.fold([
      for (final e in entries)
        if (e.event is! ExerciseDefine) e,
    ]);
    final reps = _plank(own).actualReps;
    expect((_plank(own).seconds, reps > 0), (null, true));
    expect((_plank(builtIn).seconds, _plank(builtIn).actualReps), (reps, 0));
    expect(
      [own.builtins.factor('crunch'), own.builtins.factor('weighted_bird_dog')],
      [null, null],
    );
    expect(
      [
        builtIn.builtins.factor('crunch'),
        builtIn.builtins.factor('weighted_bird_dog'),
      ],
      [0.3, 0.3],
    );
  });

  test('only builtins.dart reads the catalog tables, and the log reads '
      'them through the state', () {
    final raw = RegExp(
      r'Catalog\.(hold|oneSided|barbell)\b|Muscles\.of\(|'
      r'\b(defaultBodyweightFactor|equipmentOf)\(',
    );
    final offenders = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final (i, line) in f.readAsLinesSync().indexed)
            if ((raw.hasMatch(line) &&
                    !f.path.endsWith('log/builtins.dart') &&
                    !f.path.endsWith('log/load.dart')) ||
                (line.contains('const Builtins()') &&
                    f.path.contains('lib/log/') &&
                    !f.path.endsWith('log/builtins.dart') &&
                    !f.path.endsWith('log/app_state.dart')))
              '${f.path}:${i + 1}',
    ];
    expect(offenders, isEmpty);
  });
}
