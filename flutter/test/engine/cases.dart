import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';

typedef Input = Map<String, Object?>;

/// Replays `oracle/cases/[name].json`: [run] must give each case's Kotlin
/// output. Integers, strings and booleans match exactly; a double matches
/// within [tolerance] of the larger magnitude, and NaN matches NaN.
void replay(String name, double tolerance, Object? Function(Input) run) {
  test('$name matches the Kotlin cases', () {
    final cases = jsonDecode(
      File('../oracle/cases/$name.json').readAsStringSync(),
    ) as List<Object?>;
    final failed = [
      for (final (i, c) in cases.cast<Map<String, Object?>>().indexed)
        if (_outcome(() => run(c['in'] as Input)) case final got
            when !_same(got, c['out'], tolerance))
          '#$i ${jsonEncode(c['in'])}: got $got, want ${jsonEncode(c['out'])}',
    ];
    expect(cases, isNotEmpty);
    expect(
      failed.take(5),
      isEmpty,
      reason: '${failed.length} of ${cases.length} differ',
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
