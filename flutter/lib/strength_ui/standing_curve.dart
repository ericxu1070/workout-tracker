import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../engine/norms.dart';
import '../history/history_math.dart';
import '../log/kotlin.dart';
import '../log/standing.dart';
import '../ui/components.dart';
import '../ui/theme.dart';
import 'rated.dart';

/// How [standing]'s peers spread over the lift, with the share under the
/// lifter filled in, as `StandingCurve` in `ui/Standing.kt`. Tap, or hold
/// and drag, to read any whole percentile: its weight and that as a
/// multiple of body weight.
class StandingCurve extends StatefulWidget {
  const StandingCurve(this.standing, {super.key});

  final Standing standing;

  @override
  State<StandingCurve> createState() => _StandingCurveState();
}

class _StandingCurveState extends State<StandingCurve> {
  int? _pick;

  static const _samples = 96;

  @override
  void didUpdateWidget(StandingCurve old) {
    super.didUpdateWidget(old);
    if (old.standing.peer != widget.standing.peer ||
        old.standing.lift != widget.standing.lift) {
      _pick = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final s = widget.standing;
    final peer = s.peer;
    final norm = Norms.of(peer.female, s.lift);
    final bodyLb = peer.bodyLb;
    final stops = [
      for (var i = 0; i < 99; i++)
        toFloat(norm.liftAt((i + 1) / 100.0, peer) / Norms.kgPerLb),
    ];
    final you = s.lb.toDouble();
    final p0 = toFloat(norm.liftAt(0.005, peer) / Norms.kgPerLb);
    final p100 = toFloat(norm.liftAt(0.995, peer) / Norms.kgPerLb);
    final lo = math.min(p0, math.max(you * 0.96, p0 - (p100 - p0) / 4));
    final hi = math.max(p100, math.min(you * 1.04, p100 + (p100 - p0) / 4));
    var curve = [
      for (var i = 0; i <= _samples; i++)
        norm.density((lo + (hi - lo) * i / _samples) * Norms.kgPerLb, peer),
    ];
    for (var k = 0; k < 2; k++) {
      curve = [
        for (var i = 0; i < curve.length; i++)
          (curve[math.max(i - 1, 0)] +
                  2 * curve[i] +
                  curve[math.min(i + 1, _samples)]) /
              4,
      ];
    }
    String read(int i) =>
        '${ordinal(i + 1)} percentile, ${stops[i].round()} lb, ${ratioText(stops[i] / bodyLb)} body weight';
    final describeIt =
        '${s.lift.label} among ${describe(peer)}: median ${stops[49].round()} lb, you ${s.lb} lb, ${ordinal(s.rank)} percentile';
    final scaler = MediaQuery.textScalerOf(context);
    final caption = TextStyles.tabularOf(TextStyles.caption);
    final foot = TextStyles.tabularOf(TextStyles.footnote);
    double lineOf(TextStyle t) => scaler.scale(t.fontSize!) * t.height!;
    final band = lineOf(caption) * 1.5 + lineOf(foot) + Space.xs;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        int nearest(double dx) {
          var best = 0;
          for (var i = 1; i < stops.length; i++) {
            if ((width * (stops[i] - lo) / (hi - lo) - dx).abs() <
                (width * (stops[best] - lo) / (hi - lo) - dx).abs()) {
              best = i;
            }
          }
          return best;
        }

        return Semantics(
          container: true,
          label: describeIt,
          value: _pick == null ? null : read(_pick!),
          child: GestureDetector(
            onTapUp: (d) {
              final i = nearest(d.localPosition.dx);
              setState(() => _pick = i == _pick ? null : i);
            },
            onHorizontalDragStart: (d) =>
                setState(() => _pick = nearest(d.localPosition.dx)),
            onHorizontalDragUpdate: (d) =>
                setState(() => _pick = nearest(d.localPosition.dx)),
            child: CustomPaint(
              size: Size(width, 172 + band),
              painter: _CurvePainter(
                stops: stops,
                curve: curve,
                lo: lo,
                hi: hi,
                you: you,
                youLb: s.lb,
                bodyLb: bodyLb,
                band: band,
                pick: _pick,
                palette: p,
                scaler: scaler,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter({
    required this.stops,
    required this.curve,
    required this.lo,
    required this.hi,
    required this.you,
    required this.youLb,
    required this.bodyLb,
    required this.band,
    required this.pick,
    required this.palette,
    required this.scaler,
  });

  final List<double> stops;
  final List<double> curve;
  final double lo;
  final double hi;
  final double you;
  final int youLb;
  final double bodyLb;
  final double band;
  final int? pick;
  final Palette palette;
  final TextScaler scaler;

  TextPainter _text(String s, Color c, [TextStyle? style]) => TextPainter(
    text: TextSpan(
      text: s,
      style: (style ?? TextStyles.tabularOf(TextStyles.caption)).copyWith(
        color: c,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final samples = curve.length - 1;
    final top = band;
    final bottom = size.height - 24;
    final peak = curve.reduce(math.max);
    double x(double lb) => size.width * (lb - lo) / (hi - lo);
    double y(double d) => bottom - (bottom - top) * d / peak;
    double density(double lb) {
      final f = ((lb - lo) / (hi - lo) * samples).clamp(
        0.0,
        samples.toDouble(),
      );
      final i = math.min(f.toInt(), samples - 1);
      return curve[i] + (curve[i + 1] - curve[i]) * (f - i);
    }

    final line = Path();
    final area = Path()..moveTo(0, bottom);
    for (final (i, d) in curve.indexed) {
      final o = Offset(size.width * i / samples, y(d));
      i == 0 ? line.moveTo(o.dx, o.dy) : line.lineTo(o.dx, o.dy);
      area.lineTo(o.dx, o.dy);
    }
    area
      ..lineTo(size.width, bottom)
      ..close();
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, x(you).clamp(0, size.width), size.height))
      ..drawPath(area, Paint()..color = withAlpha(p.accent, 0.28))
      ..restore()
      ..drawLine(
        Offset(0, bottom),
        Offset(size.width, bottom),
        Paint()
          ..color = p.separator
          ..strokeWidth = 1,
      )
      ..drawPath(
        line,
        Paint()
          ..color = p.fg2
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    final names = [
      (49, 'Median ${stops[49].round()} lb'),
      (9, '10th ${stops[9].round()} lb'),
      (89, '90th ${stops[89].round()} lb'),
    ];
    final medianHalf = _text(names[0].$2, p.fg2).width / 2;
    final yx = x(you).clamp(1.0, size.width - 1);
    for (final (i, name) in names) {
      final sx = x(stops[i]);
      if ((sx - yx).abs() > 8) {
        canvas.drawLine(
          Offset(sx, bottom),
          Offset(sx, y(density(stops[i]))),
          Paint()
            ..color = p.fg3
            ..strokeWidth = 1,
        );
      }
      final t = _text(name, p.fg2);
      if (i == 49 ||
          (sx - x(stops[49])).abs() >= t.width / 2 + medianHalf + 8) {
        t.paint(canvas, Offset(sx - t.width / 2, bottom + 6));
      }
    }
    canvas
      ..drawLine(
        Offset(yx, bottom),
        Offset(yx, top - 6),
        Paint()
          ..color = p.accent
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      )
      ..drawCircle(Offset(yx, y(density(you))), 6, Paint()..color = p.bg)
      ..drawCircle(Offset(yx, y(density(you))), 4, Paint()..color = p.accent);
    final right = yx < size.width * 0.7;
    if (pick == null) {
      final t = _text('You $youLb lb', p.accent);
      t.paint(canvas, Offset(right ? yx + 8 : yx - 8 - t.width, top - 28));
    }
    if (pick case final i? when i < stops.length) {
      final px = x(stops[i]);
      canvas
        ..drawLine(
          Offset(px, top),
          Offset(px, bottom),
          Paint()
            ..color = p.fg3
            ..strokeWidth = 1,
        )
        ..drawCircle(Offset(px, y(density(stops[i]))), 6, Paint()..color = p.bg)
        ..drawCircle(
          Offset(px, y(density(stops[i]))),
          4,
          Paint()..color = p.fg,
        );
      final head = _text(
        '${ordinal(i + 1)} percentile · ${ratioText(stops[i] / bodyLb)} body weight',
        p.fg2,
      );
      final value = _text(
        '${stops[i].round()} lb',
        p.fg,
        TextStyles.tabularOf(TextStyles.footnote),
      );
      final w = math.max(head.width, value.width + 10);
      final left = (px - w / 2)
          .clamp(0.0, math.max(size.width - w, 0.0))
          .toDouble();
      head.paint(canvas, Offset(left, 0));
      canvas.drawCircle(
        Offset(left + 3, head.height + value.height / 2),
        3,
        Paint()..color = p.fg,
      );
      value.paint(canvas, Offset(left + 10, head.height));
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) => true;
}

/// A standing's headline, its sentence, and its curve; [what] names the
/// number, as in "Estimated 1RM 315 lb".
class StandingBlock extends StatelessWidget {
  const StandingBlock(this.standing, this.what, {super.key});

  final Standing standing;
  final String what;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Txt('${ordinal(standing.rank)} percentile', TextStyles.title1),
      Txt(
        '$what, more than ${standing.rank}% of ${describe(standing.peer, '\u00a0')}',
        TextStyles.subhead,
        color: RepsilonTheme.of(context).fg2,
      ),
      const SizedBox(height: Space.md),
      StandingCurve(standing),
    ],
  );
}
