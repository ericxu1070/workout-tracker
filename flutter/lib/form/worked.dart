import '../log/builtins.dart';
import '../log/kotlin.dart' show toFloat;
import '../log/muscles.dart';
import 'focus.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';

/// The muscles a move works, lit on its figure in the accent: what it trains
/// at full strength, what helps at [Focus.half].
abstract final class Worked {
  /// How strongly the muscles light at the start of the rep, against the far
  /// end, where they light full.
  static final floor = toFloat(0.6);

  /// How strongly the muscles light [d] of the way through a rep at [tempo]
  /// for a figure that is [moving]: a still figure, a flow and a hold light
  /// full.
  static double strength(Tempo tempo, double d, bool moving) {
    if (!moving || tempo.flows || tempo.out + tempo.back <= 0) return 1.0;
    return toFloat(
      floor + toFloat(toFloat(1 - floor) * clampD(toFloat(d), 0.0, 1.0)),
    );
  }

  /// The muscles down the middle of the trunk, lit on both sides even when
  /// one side works.
  static const midline = {Muscle.abs, Muscle.lowerBack};

  static final _made = <String, Focus?>{};

  /// The side exercise [id]'s figure works when it is done one side at a
  /// time, else 0.
  static int sideOf(String id) => switch (Motions.resolve(id)) {
    final m? => Motions.of(m).side,
    null => 0,
  };

  /// What exercise [id] works as its figure lights it; null for a move that
  /// names no muscle, which draws plain. A hold's is [Focus.held], and a
  /// move done one side at a time lights the side its figure works.
  static Focus? of(String id) => _made.putIfAbsent(id, () {
    final t = const Builtins().targets(id);
    if (t == null || t.primary.isEmpty) return null;
    final side = sideOf(id);
    Set<(Muscle, int)> on(Iterable<Muscle> muscles) => {
      for (final m in muscles)
        for (final s in sides)
          if (side == 0 || side == s || midline.contains(m)) (m, s),
    };
    final works = on(t.primary);
    return Focus.muscles(
      works,
      on(t.secondary).difference(works),
      held: const Builtins().hold(id),
    );
  });
}
