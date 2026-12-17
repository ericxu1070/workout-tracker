import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../engine/norms.dart';
import '../history/charts.dart';
import '../history/history_math.dart';
import '../log/kotlin.dart';
import '../log/standing.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'lift_math.dart';

/// How [standing]'s peers spread over the lift, with the share under the
/// lifter filled in. Hold and drag, or tap, to read any whole percentile:
/// its weight and that as a multiple of body weight.
class StandingCurve extends StatelessWidget {
  const StandingCurve(this.standing, {super.key});

  final Standing standing;

  static const _samples = 96;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final peer = standing.peer;
    final norm = Norms.of(peer.female, standing.lift);
    final bodyLb = peer.bodyLb;
    final stops = [
      for (var i = 0; i < 99; i++)
        toFloat(norm.liftAt((i + 1) / 100.0, peer) / Norms.kgPerLb),
    ];
    final you = standing.lb.toDouble();
    final p0 = toFloat(norm.liftAt(0.005, peer) / Norms.kgPerLb);
    final p100 = toFloat(norm.liftAt(0.995, peer) / Norms.kgPerLb);
    final lo = math.min(p0, math.max(you * 0.96, p0 - (p100 - p0) / 4));
    final hi = math.max(p100, math.min(you * 1.04, p100 + (p100 - p0) / 4));
    var d = [
      for (var i = 0; i <= _samples; i++)
        norm.density((lo + (hi - lo) * i / _samples) * Norms.kgPerLb, peer),
    ];
    for (var k = 0; k < 2; k++) {
      d = [
        for (var i = 0; i < d.length; i++)
          (d[math.max(i - 1, 0)] + 2 * d[i] + d[math.min(i + 1, _samples)]) / 4,
      ];
    }
    final read = [for (final s in stops) ratioText(s / bodyLb)];
    ReadoutText readout(int i) => ReadoutText('${ordinal(i + 1)} percentile', [
      ('${stops[i].round()} lb', p.fg),
    ], '${read[i]} body weight');
    final describe =
        '${standing.lift.label} among ${describePeer(peer)}: median '
        '${stops[49].round()} lb, you ${standing.lb} lb, '
        '${ordinal(standing.rank)} percentile';
    return LayoutBuilder(
      builder: (context, box) {
        final band = readoutBand(scaler, p, box.maxWidth, [
          for (var i = 0; i < stops.length; i++) readout(i),
        ]);
        return ChartPick(
          count: stops.length,
          describe: describe,
          read: (i) =>
              '${ordinal(i + 1)} percentile, ${stops[i].round()} lb, '
              '${read[i]} body weight',
          xAt: (i, w) => w * (stops[i] - lo) / (hi - lo),
          builder: (context, pick) => SizedBox(
            height: 172 + band,
            width: double.infinity,
            child: CustomPaint(
              painter: _CurvePainter(
                p: p,
                scaler: scaler,
                band: band,
                curve: d,
                stops: stops,
                lo: lo,
                hi: hi,
                you: standing.lb,
                pick: pick,
                readout: readout,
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
    required this.p,
    required this.scaler,
    required this.band,
    required this.curve,
    required this.stops,
    required this.lo,
    required this.hi,
    required this.you,
    required this.pick,
    required this.readout,
  });

  final Palette p;
  final TextScaler scaler;
  final double band;
  final List<double> curve;
  final List<double> stops;
  final double lo;
  final double hi;
  final int you;
  final int? pick;
  final ReadoutText Function(int) readout;

  @override
  void paint(Canvas canvas, Size size) {
    final samples = curve.length - 1;
    final peak = curve.reduce(math.max);
    final top = band;
    final bottom = size.height - 24;
    double x(double lb) => size.width * (lb - lo) / (hi - lo);
    double y(double d) => bottom - (bottom - top) * d / peak;
    double density(double lb) {
      final f = ((lb - lo) / (hi - lo) * samples).clamp(0.0, samples * 1.0);
      final i = math.min(f.toInt(), samples - 1);
      return curve[i] + (curve[i + 1] - curve[i]) * (f - i);
    }

    final line = Path();
    final area = Path()..moveTo(0, bottom);
    for (final (i, v) in curve.indexed) {
      final o = Offset(size.width * i / samples, y(v));
      i == 0 ? line.moveTo(o.dx, o.dy) : line.lineTo(o.dx, o.dy);
      area.lineTo(o.dx, o.dy);
    }
    area
      ..lineTo(size.width, bottom)
      ..close();
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          0,
          -size.height,
          x(you.toDouble()).clamp(0.0, size.width),
          size.height * 2,
        ),
      )
      ..drawPath(area, Paint()..color = p.accent.withValues(alpha: 0.28))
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
    final caption = TextStyles.tabularOf(TextStyles.caption);
    double half(String s) =>
        (TextPainter(
          text: TextSpan(text: s, style: caption),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout()).width /
        2;
    final medianHalf = half(names[0].$2);
    final yx = x(you.toDouble()).clamp(1.0, size.width - 1);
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
      if (i == 49 || (sx - x(stops[49])).abs() >= half(name) + medianHalf + 8) {
        drawLabel(
          canvas,
          scaler,
          name,
          Offset(sx, bottom + 6),
          p.fg2,
          alignX: 0.5,
        );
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
      ..drawCircle(
        Offset(yx, y(density(you.toDouble()))),
        6,
        Paint()..color = p.bg,
      )
      ..drawCircle(
        Offset(yx, y(density(you.toDouble()))),
        4,
        Paint()..color = p.accent,
      );
    final right = yx < size.width * 0.7;
    final i = pick;
    if (i == null) {
      drawLabel(
        canvas,
        scaler,
        'You $you lb',
        Offset(yx + (right ? 8 : -8), top - 28),
        p.accent,
        alignX: right ? 0 : 1,
      );
    } else if (i < stops.length) {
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
      drawCallout(canvas, size, scaler, p, px, readout(i));
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.pick != pick ||
      old.p != p ||
      old.you != you ||
      old.band != band ||
      old.lo != lo ||
      old.hi != hi;
}

/// A standing's headline, its sentence, and its curve. [what] names the
/// number, as in "Estimated 1RM 315 lb".
class StandingBlock extends StatelessWidget {
  const StandingBlock(this.standing, this.what, {super.key});

  final Standing standing;
  final String what;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Txt('${ordinal(standing.rank)} percentile', TextStyles.title1),
        Txt(
          '$what, more than ${standing.rank}% of '
          '${describePeer(standing.peer, ' ')}',
          TextStyles.subhead,
          color: p.fg2,
        ),
        const SizedBox(height: Space.md),
        StandingCurve(standing),
      ],
    );
  }
}

/// The Percentile view of a competition lift's page: where its [rated]
/// number falls among the lifter's peers, named by where it came from.
class LiftStanding extends StatelessWidget {
  const LiftStanding({
    super.key,
    required this.lift,
    required this.rated,
    required this.peer,
    required this.onStrength,
    this.onBody,
  });

  final NormLift lift;
  final Rated rated;
  final Peer? peer;
  final VoidCallback? onStrength;

  /// Opens Your body, while it has not been asked: the first percentile
  /// is where who the lifter is compared with first matters (ADR 86).
  final VoidCallback? onBody;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final peer = this.peer;
    if (peer == null) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.lg),
        child: EmptyState(
          'No body weight yet',
          'Log your body weight with the + in the tab bar to see percentiles.',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.lg),
        StandingBlock(standing(lift, rated.lb, peer), rated.what),
        if (onBody != null || onStrength != null) ...[
          const SizedBox(height: Space.lg),
          Group(
            children: [
              if (onBody case final open?)
                GroupRow(
                  first: true,
                  onTap: open,
                  children: [
                    Expanded(child: Txt('Your body', TextStyles.headline)),
                    Txt('Not set', TextStyles.body, color: p.fg2),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: Space.xs,
                      ),
                      child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
                    ),
                  ],
                ),
              if (onStrength != null)
                GroupRow(
                  first: onBody == null,
                  onTap: onStrength,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Txt('Strength', TextStyles.headline),
                          Txt(
                            peer.age == null
                                ? 'Set your birth year, and see all three lifts'
                                : 'All three lifts and your total',
                            TextStyles.footnote,
                            color: p.fg2,
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: Space.xs,
                      ),
                      child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
                    ),
                  ],
                ),
            ],
          ),
        ],
        GroupFooter(normsSource()),
      ],
    );
  }
}
