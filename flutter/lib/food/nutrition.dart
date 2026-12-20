import 'dart:convert';

/// A per-serving calorie bucket; never a single exact number.
final class KcalRange {
  KcalRange(this.low, this.high) {
    if (low < 0) throw ArgumentError('kcal low must not be negative: $low');
    if (low >= high) {
      throw ArgumentError(
        'kcal range must be a range (low < high), got $low..$high',
      );
    }
  }

  final int low;
  final int high;

  String get formatted => '$low–$high kcal';

  @override
  String toString() => formatted;

  @override
  bool operator ==(Object other) =>
      other is KcalRange && other.low == low && other.high == high;

  @override
  int get hashCode => Object.hash(low, high);
}

/// Labels missing from the table share this bucket, the one most labels fell into.
final kcalDefault = KcalRange(400, 650);

/// The ranges in `calories.json` by label; empty when it does not parse.
Map<String, KcalRange> kcalTable(String json) {
  try {
    return (jsonDecode(json) as Map<String, Object?>).map((label, v) {
      final [low, high, ...] = v as List<Object?>;
      return MapEntry(label, KcalRange(_int(low), _int(high)));
    });
  } on Object {
    return {};
  }
}

int _int(Object? v) => int.parse('$v');

KcalRange kcalRange(String label, Map<String, KcalRange> table) =>
    table[label] ?? kcalDefault;
