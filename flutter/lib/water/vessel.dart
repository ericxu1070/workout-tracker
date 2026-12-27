import 'dart:math' as math;

/// A corner of an outline as fractions of its drawing square, and how far
/// along each edge its rounding starts.
typedef Corner = ({double x, double y, double cut});

/// The five vessels' cup sizes, in the order of [keyframes].
const keyframeSizes = [100, 325, 550, 775, 1000];

/// Both sides from the right one's rim, neck, shoulder, belly and foot, each
/// as (half the width, y, cut).
List<Corner> _even(List<(double, double, double)> side) => [
  (x: 0.5 - side[0].$1, y: side[0].$2, cut: side[0].$3),
  for (final (w, y, cut) in side) (x: 0.5 + w, y: y, cut: cut),
  for (final (w, y, cut) in side.reversed.take(4)) (x: 0.5 - w, y: y, cut: cut),
];

/// Straight walls from half the width [w0] at [y0] to [w1] at [y1].
List<Corner> _glass(double w0, double y0, double w1, double y1) => _even([
  (w0, y0, 0.012),
  for (final f in [0.15, 0.35, 0.6])
    (w0 + (w1 - w0) * f, y0 + (y1 - y0) * f, 0.05),
  (w1, y1, 0.05),
]);

/// Espresso cup, tumbler, tall glass, bottle and jug without their handles,
/// each 10 corners on the same landmarks, clockwise from the rim's left, so
/// they morph corner by corner.
final keyframes = <List<Corner>>[
  _even([
    (0.22, 0.50, 0.012),
    (0.218, 0.57, 0.03),
    (0.212, 0.66, 0.05),
    (0.19, 0.80, 0.08),
    (0.11, 0.90, 0.05),
  ]),
  _glass(0.25, 0.35, 0.18, 0.92),
  _glass(0.22, 0.15, 0.15, 0.94),
  _even([
    (0.065, 0.08, 0.012),
    (0.065, 0.20, 0.09),
    (0.22, 0.345, 0.12),
    (0.22, 0.64, 0.10),
    (0.22, 0.94, 0.05),
  ]),
  const [
    (x: 0.10, y: 0.12, cut: 0.02),
    (x: 0.64, y: 0.12, cut: 0.012),
    (x: 0.645, y: 0.24, cut: 0.06),
    (x: 0.66, y: 0.42, cut: 0.08),
    (x: 0.675, y: 0.62, cut: 0.10),
    (x: 0.69, y: 0.92, cut: 0.07),
    (x: 0.17, y: 0.92, cut: 0.07),
    (x: 0.185, y: 0.62, cut: 0.10),
    (x: 0.20, y: 0.42, cut: 0.08),
    (x: 0.215, y: 0.25, cut: 0.09),
  ],
];

/// A handle's outer and inner edge, each as its two round corners from the
/// body's right shoulder.
typedef _Handle = List<(Corner, Corner)>;

const _Handle _cupHandle = [
  ((x: 0.18, y: -0.10, cut: 0.10), (x: 0.16, y: 0.12, cut: 0.12)),
  ((x: 0.13, y: -0.053, cut: 0.06), (x: 0.115, y: 0.073, cut: 0.075)),
];
const _Handle _jugHandle = [
  ((x: 0.28, y: -0.20, cut: 0.17), (x: 0.26, y: 0.28, cut: 0.24)),
  ((x: 0.217, y: -0.137, cut: 0.115), (x: 0.198, y: 0.217, cut: 0.17)),
];

/// The keyframe at or under [cupMl], and how far it is to the next one.
(int, double) _between(num cupMl) {
  final at = (cupMl.clamp(100, 1000) - 100) / 225;
  final i = math.min(at.floor(), keyframes.length - 2);
  return (i, at - i);
}

double _mix(double a, double b, double t) => a + (b - a) * t;

/// The outline of the vessel for [cupMl] without its handle, 10 corners,
/// morphed between the two keyframes around it.
List<Corner> interpolatePoints(num cupMl) {
  final (i, t) = _between(cupMl);
  if (t == 0) return keyframes[i];
  if (t == 1) return keyframes[i + 1];
  return [
    for (final (n, a) in keyframes[i].indexed)
      switch (keyframes[i + 1][n]) {
        final b => (
          x: _mix(a.x, b.x, t),
          y: _mix(a.y, b.y, t),
          cut: _mix(a.cut, b.cut, t),
        ),
      },
  ];
}

/// The outer and inner edge of the handle for [cupMl], or none. The espresso
/// cup's shrinks into its wall towards the tumbler, and the jug's grows out
/// of the bottle's. Both edges start inside the body, which covers them.
List<List<Corner>> handleAt(num cupMl) {
  final (i, t) = _between(cupMl);
  final (handle, size) = switch (i) {
    0 => (_cupHandle, 1 - t),
    3 => (_jugHandle, t),
    _ => (_cupHandle, 0.0),
  };
  // Smaller than this it is hidden by the outline.
  if (size < 0.02) return const [];
  final wall = interpolatePoints(cupMl)[3];
  final root = wall.x - 0.12;
  return [
    for (final (a, b) in handle)
      [
        (x: root, y: wall.y + a.y * size, cut: 0),
        for (final c in [a, b])
          (x: wall.x + c.x * size, y: wall.y + c.y * size, cut: c.cut * size),
        (x: root, y: wall.y + b.y * size, cut: 0),
      ],
  ];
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
