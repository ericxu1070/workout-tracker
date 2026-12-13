import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../log/muscles.dart';
import 'components.dart';
import 'icons.dart';
import 'muscle_paths.dart';
import 'theme.dart';

/// One drawn side of the body: its view box, each region's muscle (null for
/// skin the map never shades) and path, and the silhouette.
final class BodyView {
  const BodyView(this.box, this.parts, this.outline);

  final Rect box;
  final List<(Muscle?, Path)> parts;
  final Path outline;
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
      id: BodyView(box, parts[id]!, outlines[id]!),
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

/// The flat anatomy chart, front and rear side by side, each muscle filled
/// by its [levels] (0 to 1; a muscle left out is unshaded). [label] is what
/// a screen reader hears.
class MuscleMap extends StatelessWidget {
  const MuscleMap({
    super.key,
    required this.levels,
    required this.female,
    required this.label,
  });

  final Map<Muscle, double> levels;
  final bool female;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final g = female ? 'f' : 'm';
    final views = [bodyViews['${g}f']!, bodyViews['${g}b']!];
    final fills = {
      for (final m in Muscle.values) m: muscleFill(p, levels[m] ?? 0),
    };
    return Semantics(
      label: label,
      image: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final half = (box.maxWidth - Space.lg) / 2;
          final tall = views
              .map((v) => v.box.height / v.box.width)
              .reduce(math.max);
          return CustomPaint(
            size: Size(box.maxWidth, half * tall),
            painter: _MapPainter(views, fills, p),
          );
        },
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.views, this.fills, this.p);

  final List<BodyView> views;
  final Map<Muscle, Color> fills;
  final Palette p;

  @override
  void paint(Canvas canvas, Size size) {
    final half = (size.width - Space.lg) / 2;
    for (final (i, v) in views.indexed) {
      final s = math.min(half / v.box.width, size.height / v.box.height);
      canvas
        ..save()
        ..translate(
          i * (half + Space.lg) + (half - v.box.width * s) / 2,
          (size.height - v.box.height * s) / 2,
        )
        ..scale(s)
        ..translate(-v.box.left, -v.box.top);
      for (final (m, path) in v.parts) {
        canvas.drawPath(
          path,
          Paint()..color = m == null ? p.muscle : fills[m]!,
        );
      }
      canvas
        ..drawPath(
          v.outline,
          Paint()
            ..color = withAlpha(p.fg, 0.22)
            ..style = PaintingStyle.stroke
            ..strokeWidth = Sizes.hairline / s,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.p != p ||
      !listEquals(old.views, views) ||
      !mapEquals(old.fills, fills);
}

/// The map's key in one line: a swatch from unshaded to fully shaded, and
/// [text], what the two ends stand for.
class MuscleKey extends StatelessWidget {
  const MuscleKey(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Row(
      spacing: Space.sm,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Space.xs),
          child: SizedBox(
            width: Space.x4,
            height: Space.sm,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [p.muscle, muscleFill(p, 1)]),
              ),
            ),
          ),
        ),
        Expanded(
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
