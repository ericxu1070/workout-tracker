import 'dart:math' as math;
import 'dart:typed_data';

import '../log/muscles.dart';
import 'figure.dart';
import 'motion.dart';
import 'rig.dart';
import 'skin.dart';

/// A point where a stretch is felt: [at] in [bone]'s frame, for the figure
/// standing in the star.
final class Spot {
  const Spot(this.bone, this.at);

  final Bone bone;
  final V at;

  /// The same point on the other half of the body.
  Spot mirrored() => Spot(bone.mirrored, V(-at.x, at.y, at.z));
}

/// The figure with its arms straight out and its legs apart: distances in it
/// run along the body, so a hand resting on a shin sits far from it.
final Poser _star = () {
  final p = Poser()..pelvis(const V(0.0, stand, 0.0));
  for (final s in sides) {
    p
      ..arm(s, raise: 90.0, plane: 0.0)
      ..leg(s, raise: 35.0, plane: 0.0);
  }
  return p;
}();

/// Where a stretch is felt or a move works. A stretch lights each of its
/// [spots] within half of its [reach], fading smoothly to nothing a reach
/// away, and a spot off the midline only on its own side of the body. A move
/// lights the muscles that [works] and that [helps], each with its side, up
/// to their outlines on the [Skin]. Each body's shares are worked out once,
/// at rest or on the star, so they follow the body through any pose.
final class Focus {
  Focus(this.reach, this.spots)
    : works = const {},
      helps = const {},
      held = false;

  Focus.muscles(this.works, this.helps, {this.held = false})
    : reach = 0,
      spots = const [];

  /// The same spot on both sides of the body.
  factory Focus.both(double reach, Spot spot) =>
      Focus(reach, [spot, spot.mirrored()]);

  final double reach;
  final List<Spot> spots;
  final Set<(Muscle, int)> works;
  final Set<(Muscle, int)> helps;
  final bool held;

  /// How strongly a muscle that only helps lights.
  static const half = 0.6;

  /// How far to each side of a muscle's outline its light fades, in units.
  static const soft = 1.1;

  /// How far it fades where each vertex holds a colour of its own: about the
  /// size of a triangle, as less leaves the outline ragged.
  static const _coarse = 7.0;

  /// How strongly a point [a] units deep in what works and [b] in what helps
  /// lights, 0..1, fading over [fade].
  static double share(double a, double b, [double fade = soft]) {
    double inside(double d) {
      final t = clampD((d + fade) / (2 * fade), 0, 1);
      return t * t * (3 - 2 * t);
    }

    final help = half * inside(b);
    return help + (1 - help) * inside(a);
  }

  bool get worked => works.isNotEmpty;

  late final _points = [
    for (final s in spots) _star[s.bone].at(s.at.x, s.at.y, s.at.z),
  ];
  late final _sides = [
    for (final p in _points) p.x.abs() < _midline ? 0.0 : p.x.sign,
  ];
  final _figures = <String, Float32List>{};
  final _depths = <String, (Float32List, Float32List)>{};

  /// How strongly the point [p] of the star feels the stretch, 0..1.
  double at(V p) {
    var most = 0.0;
    for (var i = 0; i < spots.length; i++) {
      final v =
          jerk(2 * (1 - (p - _points[i]).len / reach)) *
          jerk(1 + p.x * _sides[i] / _midline);
      most = i == 0 ? v : math.max(most, v);
    }
    return most;
  }

  /// How deep each vertex of the [Figure] mesh, in the body it wears, is in
  /// what [works] and in what [helps].
  (Float32List, Float32List) get depths => _depths.putIfAbsent(
    Figure.shape,
    () => (Skin.current.depth(works), Skin.current.depth(helps)),
  );

  /// Whether [figure] is worked out on [body], or so quick that it need not
  /// be.
  bool weighed(String body) => worked || _figures.containsKey(body);

  /// Works out [figure] on [body], which must be loaded, in a background
  /// isolate, once, shared by every view of this focus.
  Future<void> weigh(String body) => (_weighing[(this, body)] ??= Figure.shared(
    () => Figure.wearing(body, () => Figure.apart(() => figure)).then((w) {
      _figures[body] = w;
    }),
  )).then((done) => done());

  /// Each vertex's share, 0..1, of the [Figure] mesh in the body it wears.
  Float32List get figure => _figures.putIfAbsent(Figure.shape, () {
    final n = Figure.mesh.verts;
    if (worked) {
      final (a, b) = depths;
      return Float32List.fromList([
        for (var i = 0; i < n; i++) share(a[i], b[i], _coarse),
      ]);
    }
    final pos = Float32List(n * 3);
    Figure.pose(_star, pos);
    return Float32List.fromList([
      for (var i = 0; i < n; i++)
        at(V(pos[i * 3], pos[i * 3 + 1], pos[i * 3 + 2])),
    ]);
  });
}

final _weighing = <(Focus, String), Future<void Function()>>{};

/// How far across the midline a spot to one side of it fades out, in metres.
const _midline = 0.02;

const _adductors = Spot(Bone.thighL, V(0.07, 0.16, 0.0));

/// Where each stretch is felt, by stretch id; a one-sided stretch shows its
/// first side, mostly the left.
final Map<String, Focus> stretchFocus = {
  'hips_pigeon': Focus(0.34, const [Spot(Bone.pelvis, V(0.08, -0.03, -0.11))]),
  'hips_butterfly': Focus.both(0.3, const Spot(Bone.thighL, V(0.05, 0.1, 0.0))),
  'hips_lizard': Focus(0.3, const [Spot(Bone.thighR, V(0.0, 0.04, 0.07))]),
  'hamstrings_standing_fold': Focus.both(
    0.36,
    const Spot(Bone.thighL, V(0.0, 0.22, -0.07)),
  ),
  'hamstrings_seated_single': Focus(0.36, const [
    Spot(Bone.thighL, V(0.0, 0.22, -0.07)),
  ]),
  'hamstrings_downward_dog': Focus.both(
    0.42,
    const Spot(Bone.thighL, V(0.0, 0.36, -0.06)),
  ),
  'quads_standing': Focus(0.36, const [Spot(Bone.thighL, V(0.0, 0.22, 0.08))]),
  'quads_couch': Focus(0.38, const [Spot(Bone.thighL, V(0.0, 0.12, 0.08))]),
  'quads_kneeling_lean': Focus.both(
    0.36,
    const Spot(Bone.thighL, V(0.0, 0.22, 0.08)),
  ),
  'calves_wall_drive': Focus(0.3, const [
    Spot(Bone.shinL, V(0.0, 0.14, -0.05)),
  ]),
  'calves_heel_drop': Focus(0.3, const [Spot(Bone.shinL, V(0.0, 0.16, -0.05))]),
  'ankles_kneeling_dorsi': Focus(0.26, const [
    Spot(Bone.shinL, V(0.0, 0.36, -0.04)),
  ]),
  'ankles_plantar_sit': Focus.both(
    0.24,
    const Spot(Bone.footL, V(0.0, 0.04, 0.0)),
  ),
  'upper_back_thread_needle': Focus(0.24, const [
    Spot(Bone.chest, V(0.1, 0.18, -0.1)),
  ]),
  'upper_back_cat': Focus(0.36, const [Spot(Bone.chest, V(0.0, 0.15, -0.11))]),
  'upper_back_eagle': Focus(0.34, const [
    Spot(Bone.chest, V(0.0, 0.18, -0.11)),
  ]),
  'chest_doorway': Focus(0.22, const [Spot(Bone.chest, V(0.12, 0.17, 0.09))]),
  'chest_behind_back_clasp': Focus.both(
    0.3,
    const Spot(Bone.chest, V(0.09, 0.17, 0.1)),
  ),
  'shoulders_cross_body': Focus(0.26, const [
    Spot(Bone.armL, V(0.0, 0.04, -0.04)),
  ]),
  'shoulders_overhead_triceps': Focus(0.26, const [
    Spot(Bone.armL, V(0.0, 0.16, -0.04)),
  ]),
  'shoulders_sleeper': Focus(0.24, const [
    Spot(Bone.armL, V(0.0, 0.03, -0.04)),
  ]),
  'lats_childs_pose': Focus(0.28, const [
    Spot(Bone.chest, V(0.13, 0.08, -0.05)),
  ]),
  'lats_side_bend': Focus(0.28, const [Spot(Bone.chest, V(0.13, 0.08, -0.05))]),
  'spine_supine_twist': Focus(0.36, const [
    Spot(Bone.waist, V(0.05, 0.08, -0.1)),
  ]),
  'spine_cobra': Focus(0.36, const [Spot(Bone.waist, V(0.0, 0.12, 0.0))]),
  'spine_seated_twist': Focus(0.36, const [
    Spot(Bone.waist, V(0.0, 0.16, -0.08)),
  ]),
  'hamstrings_legs_up_wall': Focus.both(
    0.32,
    const Spot(Bone.thighL, V(0.0, 0.24, -0.07)),
  ),
  'shoulders_backbend': Focus.both(
    0.26,
    const Spot(Bone.armL, V(0.0, 0.06, -0.04)),
  ),
  'spine_standing_backbend': Focus(0.34, const [
    Spot(Bone.chest, V(0.0, 0.1, 0.11)),
  ]),
  'shoulders_rear_hand_clasp': Focus(0.26, const [
    Spot(Bone.armL, V(0.0, 0.05, 0.05)),
  ]),
  'shoulders_wall_wrist_biceps': Focus(0.28, const [
    Spot(Bone.armL, V(0.0, 0.2, 0.05)),
  ]),
  'hamstrings_one_leg_pike': Focus(0.36, const [
    Spot(Bone.thighL, V(0.0, 0.22, -0.07)),
  ]),
  'hips_kneeling_lunge': Focus(0.3, const [
    Spot(Bone.thighR, V(0.0, 0.04, 0.07)),
  ]),
  'hamstrings_pancake': Focus.both(
    0.34,
    const Spot(Bone.thighL, V(0.0, 0.2, -0.07)),
  ),
  'spine_sun_salutation_a': Focus(0.4, const [
    Spot(Bone.chest, V(0.0, 0.1, -0.1)),
  ]),
  'upper_back_foam_roll': Focus(0.3, const [
    Spot(Bone.chest, V(0.0, 0.12, -0.1)),
  ]),
  'shoulders_foam_roll_rear': Focus(0.26, const [
    Spot(Bone.armL, V(0.0, 0.05, -0.04)),
  ]),
  'shoulders_capsule': Focus(0.26, const [
    Spot(Bone.armL, V(0.0, 0.04, -0.04)),
  ]),
  'chest_band_pec': Focus(0.3, const [Spot(Bone.chest, V(0.1, 0.18, 0.1))]),
  'lats_rack_lean': Focus(0.32, const [Spot(Bone.chest, V(0.11, 0.08, -0.05))]),
  'shoulders_band_dislocates': Focus.both(
    0.26,
    const Spot(Bone.armL, V(0.0, 0.05, 0.0)),
  ),
  'hips_foam_roll_it_band': Focus(0.3, const [
    Spot(Bone.thighL, V(0.07, 0.2, 0.0)),
  ]),
  'hips_foam_roll_adductors': Focus(0.16, const [_adductors]),
  'hips_glute_ball': Focus(0.3, const [
    Spot(Bone.pelvis, V(0.08, -0.03, -0.11)),
  ]),
  'spine_iron_cross': Focus.both(
    0.34,
    const Spot(Bone.waist, V(0.1, 0.05, 0.0)),
  ),
  'hamstrings_rollover_v_sit': Focus.both(
    0.4,
    const Spot(Bone.thighL, V(0.0, 0.22, -0.07)),
  ),
  'hips_rocking_frog': Focus.both(0.16, _adductors),
  'hips_fire_hydrant_circles': Focus(0.3, const [
    Spot(Bone.pelvis, V(0.1, 0.0, -0.05)),
  ]),
  'hips_mountain_climber': Focus.both(
    0.34,
    const Spot(Bone.thighL, V(0.0, 0.1, 0.06)),
  ),
  'hips_cossack_squat': Focus.both(0.16, _adductors),
  'hips_seated_piriformis': Focus(0.3, const [
    Spot(Bone.pelvis, V(0.08, -0.03, -0.11)),
  ]),
  'hips_rfe_hip_flexor': Focus(0.3, const [
    Spot(Bone.thighL, V(0.0, 0.08, 0.06)),
  ]),
};
