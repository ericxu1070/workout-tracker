import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../form/rig.dart' show l, r;
import '../form/worked.dart';
import '../log/muscles.dart';
import 'components.dart';
import 'icons.dart';
import 'muscle_paths.dart';
import 'theme.dart';

/// One drawn side of the body: its view box, each region's muscle (null for
/// skin the map never shades) and path, and the silhouette.
final class BodyView {
  BodyView(this.box, this.parts, this.outline, {required this.front});

  final Rect box;
  final List<(Muscle?, Path)> parts;
  final Path outline;
  final bool front;

  /// The side of the body each of [parts] is on: the front view shows the
  /// body's left on the right.
  late final List<int> sides = [
    for (final (_, path) in parts)
      (path.getBounds().center.dx > box.center.dx) == front ? l : r,
  ];
}

/// The front and rear views of each body, by id: `mf`, `mb`, `ff`, `fb`.
final Map<String, BodyView> bodyViews = () {
  final boxes = <String, Rect>{};
  final parts = <String, List<(Muscle?, Path)>>{};
  final outlines = <String, Path>{};
  for (final line in musclePaths.split('\n')) {
    if (line.trim().isEmpty) continue;
    final f = line.split(' ');
    if (f[0] == 'view') {
      final [x, y, w, h] = [for (final v in f.skip(2)) double.parse(v)];
      boxes[f[1]] = Rect.fromLTWH(x, y, w, h);
      continue;
    }
    final path = svgPath(f.skip(3).join(' '));
    if (f[1] == 'outline') {
      outlines[f[0]] = path;
    } else {
      (parts[f[0]] ??= []).add((muscleOf(f[1], front: f[0][1] == 'f'), path));
    }
  }
  return {
    for (final MapEntry(key: id, value: box) in boxes.entries)
      id: BodyView(box, parts[id]!, outlines[id]!, front: id[1] == 'f'),
  };
}();

Muscle? muscleOf(String slug, {required bool front}) => switch (slug) {
  'chest' => Muscle.chest,
  'deltoids' => front ? Muscle.shoulders : Muscle.rearDelts,
  'biceps' => Muscle.biceps,
  'triceps' => Muscle.triceps,
  'forearm' => Muscle.forearms,
  'abs' => Muscle.abs,
  'obliques' => Muscle.obliques,
  'trapezius' => Muscle.traps,
  'upper-back' => Muscle.upperBack,
  'lower-back' => Muscle.lowerBack,
  'gluteal' => Muscle.glutes,
  'quadriceps' => Muscle.quads,
  'hamstring' => Muscle.hamstrings,
  'adductors' => Muscle.adductors,
  'calves' => Muscle.calves,
  _ => null,
};

/// A muscle's fill at [level], 0 to 1: the base when 0, then from a pale
/// accent tint to the full accent; on the [heat] scale, [heatFill].
Color muscleFill(Palette p, double level, {bool heat = false}) => heat
    ? heatFill(p, level)
    : level <= 0
    ? p.muscle
    : oklabLerp(p.muscle, p.accent, 0.25 + 0.75 * math.min(level, 1.0));

/// Where [Palette.heat]'s stops sit, fresh at 0 to spent at 1: yellow at
/// half, orange at three quarters.
const heatAt = [0.0, 0.5, 0.75, 1.0];

/// The heat scale at [level], 0 to 1, blended in Oklab between its stops.
Color heatFill(Palette p, double level) {
  final l = level.clamp(0.0, 1.0);
  var i = 1;
  while (i < heatAt.length - 1 && l > heatAt[i]) {
    i++;
  }
  final t = (l - heatAt[i - 1]) / (heatAt[i] - heatAt[i - 1]);
  return t <= 0
      ? p.heat[i - 1]
      : t >= 1
      ? p.heat[i]
      : oklabLerp(p.heat[i - 1], p.heat[i], t);
}

/// [colors] eased one by one in Oklab from the colors shown before, over
/// [Motion.recolor], or at once with animations off.
class EaseColors extends StatelessWidget {
  const EaseColors(this.colors, {super.key, required this.builder});

  final List<Color> colors;
  final Widget Function(BuildContext context, List<Color> colors) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<_Colors>(
    tween: _ColorsTween(end: _Colors(colors)),
    duration: Motion.of(context, Motion.recolor),
    curve: Motion.standard,
    builder: (context, c, _) => builder(context, c.colors),
  );
}

final class _Colors {
  const _Colors(this.colors);

  final List<Color> colors;

  @override
  bool operator ==(Object other) =>
      other is _Colors && listEquals(other.colors, colors);

  @override
  int get hashCode => Object.hashAll(colors);
}

class _ColorsTween extends Tween<_Colors> {
  _ColorsTween({super.end});

  @override
  _Colors lerp(double t) {
    final a = begin!.colors, b = end!.colors;
    if (t >= 1 || a.length != b.length) return end!;
    return _Colors([
      for (var i = 0; i < b.length; i++)
        a[i] == b[i] ? b[i] : oklabLerp(a[i], b[i], t),
    ]);
  }
}

/// Side [i] of the chart, 0 the front and 1 the rear, fitted into its half
/// of [size], or all of it for a chart of [n] 1 side: its scale and where
/// its view box's corner lands.
({double s, Offset at}) fitView(BodyView v, int i, Size size, [int n = 2]) {
  final half = (size.width - Space.lg * (n - 1)) / n;
  final s = math.min(half / v.box.width, size.height / v.box.height);
  return (
    s: s,
    at: Offset(
      i * (half + Space.lg) + (half - v.box.width * s) / 2,
      (size.height - v.box.height * s) / 2,
    ),
  );
}

final _near = [
  for (final k in const [0.5, 1.0])
    for (var i = 0; i < 8; i++)
      Offset(k * math.cos(i * math.pi / 4), k * math.sin(i * math.pi / 4)),
];

/// The muscle at [at] in the view's own units, or, where that misses every
/// muscle, the nearest within [slop]: eight directions at half of it, then
/// at all of it, so a forearm or a calf is not a pixel hunt.
Muscle? muscleAt(BodyView v, Offset at, double slop) {
  Muscle? hit(Offset p) {
    for (final (m, path) in v.parts) {
      if (m != null && path.contains(p)) return m;
    }
    return null;
  }

  return hit(at) ?? _near.map((d) => hit(at + d * slop)).nonNulls.firstOrNull;
}

/// What a screen reader hears of a map of [work]: each worked muscle, most
/// sets first, with what [say] gives of its sets, counted as
/// [MuscleWork.load] counts them.
String musclesWorked(
  Map<Muscle, MuscleWork> work,
  String Function(double sets) say,
) {
  final worked = [
    for (final (i, e) in work.entries.indexed)
      if (e.value.load > 0) (i, e.key, e.value.load),
  ]..sort((a, b) => b.$3 != a.$3 ? b.$3.compareTo(a.$3) : a.$1.compareTo(b.$1));
  final said = worked.map((w) => '${w.$2.label} ${say(w.$3)}').join(', ');
  return 'Muscles worked: ${said.isEmpty ? 'none' : said}';
}

/// A tapped muscle, the tap's height and the muscle's left and right edges,
/// in the chart's own pixels.
typedef _Picked = ({Muscle muscle, double y, double left, double right});

/// The flat anatomy chart, front and rear side by side, each muscle filled
/// by its [levels] (0 to 1; a muscle left out is unshaded) on the accent or
/// the [heat] scale, and the [outlined] ones drawn unshaded inside an accent
/// outline; a change of fills eases from the old ones. [label] is what a
/// screen reader hears. With [say], tapping a muscle outlines it and shows
/// its name and what [say] gives beside it, and a tap anywhere else hides
/// them. Without a [height] the chart is as tall as its width allows. A
/// [side] shades only that side of the body, but the [Worked.midline].
/// With [onPick], tapping a muscle hands it over and shows no callout.
class MuscleMap extends StatefulWidget {
  const MuscleMap({
    super.key,
    required this.levels,
    required this.female,
    required this.label,
    this.height,
    this.outlined = const {},
    this.say,
    this.heat = false,
    this.side = 0,
    this.onPick,
    this.only,
  });

  final Map<Muscle, double> levels;
  final bool female;
  final String label;
  final double? height;
  final Set<Muscle> outlined;
  final String Function(Muscle)? say;
  final bool heat;
  final int side;
  final ValueChanged<Muscle>? onPick;

  /// The one view drawn, true the front and false the rear; both when null.
  final bool? only;

  @override
  State<MuscleMap> createState() => _MuscleMapState();
}

class _MuscleMapState extends State<MuscleMap> {
  _Picked? _picked;

  @override
  void didUpdateWidget(MuscleMap old) {
    super.didUpdateWidget(old);
    if (old.female != widget.female) _picked = null;
  }

  void _tap(List<BodyView> views, Size size, Offset tap) =>
      setState(() => _picked = _find(views, size, tap));

  _Picked? _find(List<BodyView> views, Size size, Offset tap) {
    _Picked? picked;
    for (final (i, v) in views.indexed) {
      final f = fitView(v, i, size, views.length);
      final at = (tap - f.at) / f.s + v.box.topLeft;
      final m = muscleAt(v, at, Sizes.hitSlop / f.s);
      if (m == null) continue;
      final edges = [
        for (final (part, path) in v.parts)
          if (part == m) path.getBounds(),
      ];
      double x(double u) => (u - v.box.left) * f.s + f.at.dx;
      picked = (
        muscle: m,
        y: tap.dy,
        left: x(edges.map((b) => b.left).reduce(math.min)),
        right: x(edges.map((b) => b.right).reduce(math.max)),
      );
      break;
    }
    return picked;
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final g = widget.female ? 'f' : 'm';
    final views = [
      if (widget.only != false) bodyViews['${g}f']!,
      if (widget.only != true) bodyViews['${g}b']!,
    ];
    final fills = [
      for (final m in Muscle.values)
        switch (widget.levels[m]) {
          final l? when !widget.outlined.contains(m) => muscleFill(
            p,
            l,
            heat: widget.heat,
          ),
          _ => p.muscle,
        },
    ];
    final say = widget.say;
    final picked = _picked;
    return Semantics(
      label: widget.label,
      image: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final half =
              (box.maxWidth - Space.lg * (views.length - 1)) / views.length;
          final tall = views
              .map((v) => v.box.height / v.box.width)
              .reduce(math.max);
          final size = Size(box.maxWidth, widget.height ?? half * tall);
          final map = EaseColors(
            fills,
            builder: (context, c) => CustomPaint(
              size: size,
              painter: MusclePainter(
                views,
                {for (final (i, m) in Muscle.values.indexed) m: c[i]},
                widget.outlined,
                say == null ? null : picked?.muscle,
                p,
                side: widget.side,
              ),
            ),
          );
          if (widget.onPick case final pick?) {
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                if (_find(views, size, d.localPosition) case final f?) {
                  pick(f.muscle);
                }
              },
              child: map,
            );
          }
          if (say == null) return map;
          return SizedBox.fromSize(
            size: size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _tap(views, size, d.localPosition),
                  child: map,
                ),
                if (picked != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomSingleChildLayout(
                        delegate: _CalloutAt(picked),
                        child: _Callout(
                          picked.muscle.label,
                          say(picked.muscle),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Paints [views] with each muscle in its [fills] color, only on [side] of
/// the body when it is not 0.
class MusclePainter extends CustomPainter {
  MusclePainter(
    this.views,
    this.fills,
    this.outlined,
    this.picked,
    this.p, {
    this.side = 0,
  });

  final List<BodyView> views;
  final Map<Muscle, Color> fills;
  final Set<Muscle> outlined;
  final Muscle? picked;
  final Palette p;
  final int side;

  bool _shades(Muscle? m, int at) =>
      m != null && (side == 0 || at == side || Worked.midline.contains(m));

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, v) in views.indexed) {
      final f = fitView(v, i, size, views.length);
      Paint stroke(Color c, double width) => Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = width / f.s;
      canvas
        ..save()
        ..translate(f.at.dx, f.at.dy)
        ..scale(f.s)
        ..translate(-v.box.left, -v.box.top);
      for (final (i, (m, path)) in v.parts.indexed) {
        canvas.drawPath(
          path,
          Paint()..color = _shades(m, v.sides[i]) ? fills[m]! : p.muscle,
        );
      }
      canvas.drawPath(v.outline, stroke(withAlpha(p.fg, 0.22), Sizes.hairline));
      for (final (i, (m, path)) in v.parts.indexed) {
        if (outlined.contains(m) && _shades(m, v.sides[i])) {
          canvas.drawPath(path, stroke(p.accent, Sizes.helpsStroke));
        }
      }
      for (final (m, path) in v.parts) {
        if (m != null && m == picked) {
          canvas.drawPath(path, stroke(p.fg, Sizes.focusRing));
        }
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(MusclePainter old) =>
      old.p != p ||
      old.picked != picked ||
      old.side != side ||
      !listEquals(old.views, views) ||
      !setEquals(old.outlined, outlined) ||
      !mapEquals(old.fills, fills);
}

/// Places the callout beside the picked muscle, level with the tap: past its
/// right edge, or its left when there is no room; kept inside the chart.
class _CalloutAt extends SingleChildLayoutDelegate {
  _CalloutAt(this.at);

  final _Picked at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final right = at.right + Space.md;
    return Offset(
      right + child.width <= size.width
          ? right
          : math.max(0, at.left - Space.md - child.width),
      (at.y - child.height / 2).clamp(
        0,
        math.max(0, size.height - child.height),
      ),
    );
  }

  @override
  bool shouldRelayout(_CalloutAt old) => old.at != at;
}

class _Callout extends StatelessWidget {
  const _Callout(this.name, this.said);

  final String name;
  final String said;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return PhysicalShape(
      clipper: const ShapeBorderClipper(shape: StadiumBorder()),
      elevation: Elevation.callout,
      color: p.elevated,
      shadowColor: Shades.black,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.sm,
        ),
        child: Wrap(
          spacing: Space.sm,
          children: [
            Txt(name, TextStyles.headline),
            Txt(said, TextStyles.tabularOf(TextStyles.headline), color: p.fg2),
          ],
        ),
      ),
    );
  }
}

/// The map's key in one line: a swatch from unshaded to fully shaded, and
/// [text], what the two ends stand for; without the [swatch], just [text].
/// With [to], the swatch runs the key's width on the accent or the [heat]
/// scale, easing to a new scale, [text] under its start and [to] under its
/// end.
class MuscleKey extends StatelessWidget {
  const MuscleKey(
    this.text, {
    super.key,
    this.swatch = true,
    this.to,
    this.heat = false,
  });

  final String text;
  final bool swatch;
  final String? to;
  final bool heat;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final label = TextStyles.tabularOf(TextStyles.footnote);
    if (to case final to?) {
      return Semantics(
        label: '$text to $to',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.xs,
          children: [
            EaseColors(
              [for (var i = 0; i <= 8; i++) muscleFill(p, i / 8, heat: heat)],
              builder: (context, c) => ClipPath(
                clipper: const ShapeBorderClipper(shape: StadiumBorder()),
                child: SizedBox(
                  height: Space.sm,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: c),
                    ),
                  ),
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              spacing: Space.md,
              children: [
                Flexible(child: Txt(text, label, color: p.fg2)),
                Flexible(
                  child: Txt(to, label, color: p.fg2, align: TextAlign.end),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.sm,
      children: [
        if (swatch)
          ClipPath(
            clipper: const ShapeBorderClipper(shape: StadiumBorder()),
            child: SizedBox(
              width: Space.x4,
              height: Space.sm,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [p.muscle, muscleFill(p, 1)],
                  ),
                ),
              ),
            ),
          ),
        Flexible(
          child: Txt(
            text,
            TextStyles.tabularOf(TextStyles.footnote),
            color: p.fg2,
          ),
        ),
      ],
    );
  }
}

/// An exercise page's key: a shaded dot for what the exercise trains and an
/// outlined one for what helps.
class TargetKey extends StatelessWidget {
  const TargetKey({super.key});

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    Widget dot(Color fill, [BorderSide side = BorderSide.none]) =>
        SizedBox.square(
          dimension: Sizes.keyDot,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: fill,
              shape: CircleBorder(side: side),
            ),
          ),
        );
    Widget said(String text) =>
        Flexible(child: Txt(text, TextStyles.footnote, color: p.fg2));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        dot(muscleFill(p, 1)),
        const SizedBox(width: Space.xs),
        said('Trains'),
        const SizedBox(width: Space.lg),
        dot(p.muscle, BorderSide(color: p.accent, width: Sizes.helpsStroke)),
        const SizedBox(width: Space.xs),
        said('Helps'),
      ],
    );
  }
}
