import 'dart:math' as math;

/// A point of a vessel's outline, as fractions of its drawing square.
typedef CupPoint = ({double x, double y});

/// The five vessels' cup sizes, in the order of [keyframes].
const keyframeSizes = [100, 325, 550, 775, 1000];

/// Espresso cup, tumbler, tall glass, bottle and jug, each 20 points on the
/// same landmarks, so they morph point by point.
const keyframes = <List<CupPoint>>[
  [
    (x: 0.28, y: 0.50),
    (x: 0.38, y: 0.50),
    (x: 0.50, y: 0.50),
    (x: 0.62, y: 0.50),
    (x: 0.72, y: 0.50),
    (x: 0.71, y: 0.55),
    (x: 0.85, y: 0.58),
    (x: 0.92, y: 0.67),
    (x: 0.85, y: 0.76),
    (x: 0.67, y: 0.78),
    (x: 0.66, y: 0.82),
    (x: 0.64, y: 0.86),
    (x: 0.62, y: 0.90),
    (x: 0.54, y: 0.90),
    (x: 0.46, y: 0.90),
    (x: 0.38, y: 0.90),
    (x: 0.36, y: 0.86),
    (x: 0.34, y: 0.82),
    (x: 0.31, y: 0.68),
    (x: 0.28, y: 0.55),
  ],
  [
    (x: 0.25, y: 0.35),
    (x: 0.37, y: 0.35),
    (x: 0.50, y: 0.35),
    (x: 0.63, y: 0.35),
    (x: 0.75, y: 0.35),
    (x: 0.7389, y: 0.44),
    (x: 0.7279, y: 0.53),
    (x: 0.7168, y: 0.62),
    (x: 0.7058, y: 0.71),
    (x: 0.6947, y: 0.80),
    (x: 0.6886, y: 0.85),
    (x: 0.6849, y: 0.88),
    (x: 0.68, y: 0.92),
    (x: 0.56, y: 0.92),
    (x: 0.44, y: 0.92),
    (x: 0.32, y: 0.92),
    (x: 0.3151, y: 0.88),
    (x: 0.3114, y: 0.85),
    (x: 0.2905, y: 0.68),
    (x: 0.2709, y: 0.52),
  ],
  [
    (x: 0.28, y: 0.15),
    (x: 0.39, y: 0.15),
    (x: 0.50, y: 0.15),
    (x: 0.61, y: 0.15),
    (x: 0.72, y: 0.15),
    (x: 0.7089, y: 0.28),
    (x: 0.6977, y: 0.41),
    (x: 0.6866, y: 0.54),
    (x: 0.6754, y: 0.67),
    (x: 0.6643, y: 0.80),
    (x: 0.66, y: 0.85),
    (x: 0.655, y: 0.90),
    (x: 0.65, y: 0.94),
    (x: 0.55, y: 0.94),
    (x: 0.45, y: 0.94),
    (x: 0.35, y: 0.94),
    (x: 0.345, y: 0.90),
    (x: 0.34, y: 0.85),
    (x: 0.32, y: 0.61),
    (x: 0.30, y: 0.38),
  ],
  [
    (x: 0.44, y: 0.08),
    (x: 0.47, y: 0.08),
    (x: 0.50, y: 0.08),
    (x: 0.53, y: 0.08),
    (x: 0.56, y: 0.08),
    (x: 0.56, y: 0.22),
    (x: 0.62, y: 0.30),
    (x: 0.70, y: 0.38),
    (x: 0.72, y: 0.48),
    (x: 0.72, y: 0.62),
    (x: 0.72, y: 0.76),
    (x: 0.71, y: 0.88),
    (x: 0.70, y: 0.94),
    (x: 0.57, y: 0.94),
    (x: 0.43, y: 0.94),
    (x: 0.30, y: 0.94),
    (x: 0.29, y: 0.88),
    (x: 0.28, y: 0.76),
    (x: 0.28, y: 0.48),
    (x: 0.44, y: 0.22),
  ],
  [
    (x: 0.15, y: 0.12),
    (x: 0.28, y: 0.16),
    (x: 0.42, y: 0.19),
    (x: 0.56, y: 0.21),
    (x: 0.68, y: 0.22),
    (x: 0.70, y: 0.28),
    (x: 0.86, y: 0.36),
    (x: 0.95, y: 0.50),
    (x: 0.88, y: 0.66),
    (x: 0.76, y: 0.72),
    (x: 0.78, y: 0.78),
    (x: 0.76, y: 0.86),
    (x: 0.74, y: 0.92),
    (x: 0.58, y: 0.92),
    (x: 0.42, y: 0.92),
    (x: 0.26, y: 0.92),
    (x: 0.24, y: 0.86),
    (x: 0.22, y: 0.74),
    (x: 0.18, y: 0.48),
    (x: 0.14, y: 0.26),
  ],
];

/// The espresso cup's walls as (points, rim, base): the handle and the wall
/// under it on the right, the rounded base on the left. Each folds onto the
/// straight line from its rim to its base by halfway to the tumbler, so no
/// cup between them shows a half-folded handle.
const _walls = [
  (first: 5, last: 11, rim: 4, base: 12),
  (first: 16, last: 19, rim: 0, base: 15),
];

CupPoint _lerp(CupPoint a, CupPoint b, double f) =>
    (x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f);

/// The outline of the vessel for [cupMl], 20 points, morphed between the two
/// keyframes around it.
List<CupPoint> interpolatePoints(num cupMl) {
  final size = cupMl.clamp(100, 1000);
  for (var i = 0; i < keyframeSizes.length - 1; i++) {
    final s0 = keyframeSizes[i];
    final s1 = keyframeSizes[i + 1];
    if (size < s0 || size > s1) continue;
    final t = (size - s0) / (s1 - s0);
    if (t <= 0) return keyframes[i];
    if (t >= 1) return keyframes[i + 1];
    final k0 = keyframes[i];
    final k1 = keyframes[i + 1];
    return [
      for (var idx = 0; idx < k0.length; idx++)
        switch (_walls
            .where((w) => i == 0 && idx >= w.first && idx <= w.last)
            .firstOrNull) {
          final w? => _lerp(
            k0[idx],
            _lerp(
              _lerp(k0[w.rim], k1[w.rim], t),
              _lerp(k0[w.base], k1[w.base], t),
              (k1[idx].y - k1[w.rim].y) / (k1[w.base].y - k1[w.rim].y),
            ),
            math.min(t * 2, 1),
          ),
          null => _lerp(k0[idx], k1[idx], t),
        },
    ];
  }
  return keyframes.last;
}

const _names = ['Espresso cup', 'Tumbler', 'Tall glass', 'Bottle', 'Jug'];

int _vessel(int cupMl) => cupMl <= 175
    ? 0
    : cupMl <= 425
    ? 1
    : cupMl <= 650
    ? 2
    : cupMl <= 875
    ? 3
    : 4;

String vesselName(int cupMl) => _names[_vessel(cupMl)];

/// The size of the [keyframes] vessel that [cupMl] is named after.
int vesselSize(int cupMl) => keyframeSizes[_vessel(cupMl)];
