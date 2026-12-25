import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

typedef Input = Map<String, Object?>;

/// Replays `test/fixtures/cases/[name].json`: [run] must give each case's Kotlin
/// output. Integers, strings and booleans match exactly; a double matches
/// within [tolerance] of the larger magnitude, and NaN matches NaN. A case in
/// `[name]_changed.json`, the port's change on purpose (ADR 59), replaces the
/// Kotlin case with the same input; with CHANGED_CASES=write in the
/// environment each one's output is first written again from Dart. With
/// [view], both sides are compared through it, so a part the port changes
/// on purpose for every case (ADR 60) can be left to other tests.
void replay(
  String name,
  double tolerance,
  Object? Function(Input) run, {
  Object? Function(Object?)? view,
}) {
  final seen = view ?? (Object? o) => o;
  List<Map<String, Object?>> read(File f) =>
      (jsonDecode(f.readAsStringSync()) as List<Object?>)
          .cast<Map<String, Object?>>();
  final changedFile = File('test/fixtures/cases/${name}_changed.json');
  if (changedFile.existsSync() &&
      Platform.environment['CHANGED_CASES'] == 'write') {
    final lines = [
      for (final c in read(changedFile))
        jsonEncode(
          {'in': c['in'], 'out': run(c['in'] as Input)},
          toEncodable: (o) =>
              o is double ? '$o' : throw JsonUnsupportedObjectError(o),
        ),
    ];
    changedFile.writeAsStringSync('[\n${lines.join(',\n')}\n]\n');
  }
  final changed = changedFile.existsSync()
      ? read(changedFile)
      : const <Map<String, Object?>>[];
  final kotlin = read(File('test/fixtures/cases/$name.json'));
  final mine = {for (final c in changed) jsonEncode(c['in'])};
  List<String> failed(Iterable<Map<String, Object?>> cases) => [
    for (final (i, c) in cases.indexed)
      if (_outcome(() => run(c['in'] as Input)) case final got
          when !_same(seen(got), seen(c['out']), tolerance))
        '#$i ${jsonEncode(c['in'])}: got $got, want ${jsonEncode(c['out'])}',
  ];

  test('$name matches the Kotlin cases', () {
    final shown = [
      for (final c in kotlin)
        if (!mine.contains(jsonEncode(c['in']))) c,
    ];
    final differ = failed(shown);
    expect(kotlin, isNotEmpty);
    expect(
      differ.take(5),
      isEmpty,
      reason: '${differ.length} of ${shown.length} differ',
    );
  });
  if (changed.isEmpty) return;
  test('$name: every case changed on purpose replaces a Kotlin one, and '
      'matches', () {
    expect(
      mine.difference({for (final c in kotlin) jsonEncode(c['in'])}),
      isEmpty,
    );
    final differ = failed(changed);
    expect(
      differ.take(5),
      isEmpty,
      reason: '${differ.length} of ${changed.length} differ',
    );
  });
}

Object? _outcome(Object? Function() run) {
  try {
    return run();
  } on RangeError {
    return 'throws';
  }
}

/// A double from the JSON, where a non-finite one is its string.
double num_(Object? v) => switch (v) {
  num n => n.toDouble(),
  String s => double.parse(s),
  _ => throw ArgumentError.value(v),
};

double? numOrNull(Object? v) => v == null ? null : num_(v);

bool _same(Object? got, Object? want, double tolerance) => switch (got) {
  Map<String, Object?> g =>
    want is Map<String, Object?> &&
        g.length == want.length &&
        g.keys.every(
          (k) => want.containsKey(k) && _same(g[k], want[k], tolerance),
        ),
  List<Object?> g =>
    want is List<Object?> &&
        g.length == want.length &&
        g.indexed.every((e) => _same(e.$2, want[e.$1], tolerance)),
  double g when want is num || want is String && want != 'throws' => () {
    final w = num_(want);
    return g == w ||
        g.isNaN && w.isNaN ||
        (g - w).abs() <= tolerance * max(g.abs(), w.abs());
  }(),
  _ => got == want,
};
