import '../log/builtins.dart';
import '../log/kotlin.dart' show toFloat;
import '../log/muscles.dart';
import 'focus.dart';
import 'motion.dart';
import 'motions.dart';
import 'rig.dart';

/// The muscles a move works, lit on its figure in the accent: what it trains
/// at full strength, what helps at [helps].
abstract final class Worked {
  /// How strongly a muscle that only helps lights.
  static const helps = 0.4;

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

  static Spot _s(Bone b, double x, double y, double z, double r) =>
      Spot(b, V(x, y, z), r);

  /// Where each muscle sits on the figure's left, each spot fading out over
  /// its own reach in metres.
  static final Map<Muscle, List<Spot>> spotsOf = {
    for (final m in Muscle.values)
      m: switch (m) {
        Muscle.chest => [
          _s(Bone.chest, 0.08, 0.17, 0.1, 0.15),
          _s(Bone.chest, 0.12, 0.2, 0.08, 0.1),
        ],
        Muscle.shoulders => [_s(Bone.armL, 0.02, 0.05, 0.03, 0.11)],
        Muscle.rearDelts => [_s(Bone.armL, 0.0, 0.05, -0.04, 0.1)],
        Muscle.biceps => [
          _s(Bone.armL, 0.0, 0.13, 0.045, 0.09),
          _s(Bone.armL, 0.0, 0.21, 0.04, 0.09),
        ],
        Muscle.triceps => [
          _s(Bone.armL, 0.0, 0.12, -0.045, 0.09),
          _s(Bone.armL, 0.0, 0.21, -0.04, 0.09),
        ],
        Muscle.forearms => [
          _s(Bone.forearmL, 0.0, 0.06, 0.0, 0.1),
          _s(Bone.forearmL, 0.0, 0.14, 0.0, 0.09),
        ],
        Muscle.abs => [
          _s(Bone.waist, 0.0, 0.05, 0.1, 0.11),
          _s(Bone.waist, 0.0, 0.15, 0.1, 0.11),
          _s(Bone.chest, 0.0, 0.05, 0.1, 0.09),
        ],
        Muscle.obliques => [
          _s(Bone.waist, 0.13, 0.07, 0.02, 0.12),
          _s(Bone.waist, 0.13, 0.17, 0.02, 0.11),
        ],
        Muscle.traps => [
          _s(Bone.chest, 0.07, 0.27, -0.05, 0.11),
          _s(Bone.neck, 0.0, 0.0, -0.05, 0.07),
        ],
        Muscle.upperBack => [
          _s(Bone.chest, 0.08, 0.16, -0.1, 0.14),
          _s(Bone.chest, 0.13, 0.07, -0.06, 0.12),
        ],
        Muscle.lowerBack => [_s(Bone.waist, 0.04, 0.08, -0.1, 0.11)],
        Muscle.glutes => [_s(Bone.pelvis, 0.08, -0.03, -0.11, 0.14)],
        Muscle.quads => [
          _s(Bone.thighL, 0.0, 0.12, 0.07, 0.11),
          _s(Bone.thighL, 0.0, 0.25, 0.06, 0.1),
          _s(Bone.thighL, 0.0, 0.35, 0.05, 0.08),
        ],
        Muscle.hamstrings => [
          _s(Bone.thighL, 0.0, 0.14, -0.07, 0.11),
          _s(Bone.thighL, 0.0, 0.27, -0.06, 0.1),
        ],
        Muscle.adductors => [
          _s(Bone.thighL, 0.07, 0.08, 0.0, 0.1),
          _s(Bone.thighL, 0.06, 0.2, 0.0, 0.09),
        ],
        Muscle.calves => [
          _s(Bone.shinL, 0.0, 0.11, -0.05, 0.1),
          _s(Bone.shinL, 0.0, 0.2, -0.04, 0.09),
        ],
      },
  };

  /// The muscles down the middle of the trunk, lit on both sides even when
  /// one side works.
  static const midline = {Muscle.abs, Muscle.lowerBack};

  /// [muscles] lit at [weight]: on both sides, or for a move that works one
  /// [side] on that side alone but the [midline].
  static List<Spot> spots(
    Iterable<Muscle> muscles,
    double weight, [
    int side = 0,
  ]) => [
    for (final m in muscles)
      for (final it in spotsOf[m]!)
        for (final s
            in side == 0 || midline.contains(m)
                ? [it, it.mirrored()]
                : [side == l ? it : it.mirrored()])
          Spot(s.bone, s.at, s.reach, weight),
  ];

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
    final primary = t.primary.toSet();
    return Focus(
      0.1,
      [
        ...spots(t.primary, 1.0, side),
        ...spots(t.secondary.where((m) => !primary.contains(m)), helps, side),
      ],
      worked: true,
      held: const Builtins().hold(id),
    );
  });
}
