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
/// accent tint to the full accent.
Color muscleFill(Palette p, double level) => level <= 0
    ? p.muscle
    : oklabLerp(p.muscle, p.accent, 0.25 + 0.75 * math.min(level, 1.0));

/// Side [i] of the chart, 0 the front and 1 the rear, fitted into its half
/// of [size]: its scale and where its view box's corner lands.
({double s, Offset at}) fitView(BodyView v, int i, Size size) {
  final half = (size.width - Space.lg) / 2;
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
/// sets first, with what [say] gives of its sets.
String musclesWorked(
  Map<Muscle, MuscleWork> work,
  String Function(int sets) say,
) {
  final worked = [
    for (final (i, e) in work.entries.indexed)
      if (e.value.sets > 0) (i, e.key, e.value.sets),
  ]..sort((a, b) => b.$3 != a.$3 ? b.$3.compareTo(a.$3) : a.$1.compareTo(b.$1));
  final said = worked.map((w) => '${w.$2.label} ${say(w.$3)}').join(', ');
  return 'Muscles worked: ${said.isEmpty ? 'none' : said}';
}

/// A tapped muscle, the tap's height and the muscle's left and right edges,
/// in the chart's own pixels.
typedef _Picked = ({Muscle muscle, double y, double left, double right});

/// The flat anatomy chart, front and rear side by side, each muscle filled
/// by its [levels] (0 to 1; a muscle left out is unshaded) and the
/// [outlined] ones drawn unshaded inside an accent outline. [label] is what a
/// screen reader hears. With [say], tapping a muscle outlines it and shows
/// its name and what [say] gives beside it, and a tap anywhere else hides
/// them. Without a [height] the chart is as tall as its width allows. A
/// [side] shades only that side of the body, but the [Worked.midline].
class MuscleMap extends StatefulWidget {
  const MuscleMap({
    super.key,
    required this.levels,
    required this.female,
    required this.label,
    this.height,
    this.outlined = const {},
    this.say,
    this.side = 0,
  });

  final Map<Muscle, double> levels;
  final bool female;
  final String label;
  final double? height;
  final Set<Muscle> outlined;
  final String Function(Muscle)? say;
  final int side;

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

  void _tap(List<BodyView> views, Size size, Offset tap) {
    _Picked? picked;
    for (final (i, v) in views.indexed) {
      final f = fitView(v, i, size);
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
    setState(() => _picked = picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final g = widget.female ? 'f' : 'm';
    final views = [bodyViews['${g}f']!, bodyViews['${g}b']!];
    final fills = {
      for (final m in Muscle.values)
        m: widget.outlined.contains(m)
            ? p.muscle
            : muscleFill(p, widget.levels[m] ?? 0),
    };
    final say = widget.say;
    final picked = _picked;
    return Semantics(
      label: widget.label,
      image: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final half = (box.maxWidth - Space.lg) / 2;
          final tall = views
              .map((v) => v.box.height / v.box.width)
              .reduce(math.max);
          final size = Size(box.maxWidth, widget.height ?? half * tall);
          final map = CustomPaint(
            size: size,
            painter: _MapPainter(
              views,
              fills,
              widget.outlined,
              say == null ? null : picked?.muscle,
              p,
              widget.side,
            ),
          );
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

class _MapPainter extends CustomPainter {
  _MapPainter(
    this.views,
    this.fills,
    this.outlined,
    this.picked,
    this.p,
    this.side,
  );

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
      final f = fitView(v, i, size);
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
  bool shouldRepaint(_MapPainter old) =>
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
class MuscleKey extends StatelessWidget {
  const MuscleKey(this.text, {super.key, this.swatch = true});

  final String text;
  final bool swatch;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.sm,
      children: [
        if (swatch)
          ClipRRect(
            borderRadius: BorderRadius.circular(Space.xs),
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
