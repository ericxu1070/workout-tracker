/// A barbell and the plates on hand, in lb. [pairs] maps each plate size in
/// [Plates.sizes] to how many pairs you have.
final class Plates {
  Plates({this.bar = 45, Map<double, int>? pairs}) : pairs = pairs ?? defaults;

  final int bar;
  final Map<double, int> pairs;

  static const sizes = [55.0, 45.0, 35.0, 25.0, 15.0, 10.0, 5.0, 2.5];
  static final defaults = <double, int>{
    55.0: 0,
    45.0: 4,
    35.0: 1,
    25.0: 1,
    15.0: 0,
    10.0: 2,
    5.0: 1,
    2.5: 1,
  };

  late final Map<int, List<double>> _loads = () {
    var best = <int, List<double>>{bar: const []};
    for (final size in sizes) {
      for (var n = 0; n < (pairs[size] ?? 0); n++) {
        final next = {...best};
        for (final MapEntry(key: total, value: side) in best.entries) {
          final t = total + (size * 2).round();
          final load = [...side, size];
          final have = next[t];
          if (have == null ||
              load.length < have.length ||
              load.length == have.length && _heavier(load, have)) {
            next[t] = load;
          }
        }
        best = next;
      }
    }
    return best;
  }();

  /// The loadable total nearest [target]; a tie goes to the lighter one.
  int round(int target) => _loads.keys.reduce((a, b) {
    final (da, db) = ((a - target).abs(), (b - target).abs());
    return da < db || da == db && a <= b ? a : b;
  });

  /// Plates for one side, heaviest first, or null when [total] can't be loaded.
  List<double>? perSide(int total) => _loads[total];

  static String label(double size) =>
      size % 1.0 == 0.0 ? size.toInt().toString() : size.toString();

  static bool _heavier(List<double> a, List<double> b) {
    for (var i = 0; i < a.length && i < b.length; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }
}
