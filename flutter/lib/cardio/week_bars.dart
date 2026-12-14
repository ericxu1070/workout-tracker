import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../ui/format.dart';
import '../ui/theme.dart';

/// Minutes per week as bars, the last one (this week) in the accent, under a
/// dashed line at the weekly [goalMin]. The scale always reaches the goal and
/// its gridlines are a multiple of 15 min apart, read in hours past two. A
/// tap pins a week's readout above the plot; a sideways drag scrubs it.
class WeekBars extends StatefulWidget {
  const WeekBars(this.labels, this.mins, this.goalMin, {super.key});

  final List<String> labels;
  final List<double> mins;
  final int goalMin;

  @override
  State<WeekBars> createState() => _WeekBarsState();
}

String _min(double m) => Fmt.minutes((m * 60).round());

class _WeekBarsState extends State<WeekBars> {
  int? _pick;

  @override
  void didUpdateWidget(WeekBars old) {
    super.didUpdateWidget(old);
    if (old.mins.length != widget.mins.length) _pick = null;
  }

  int? _nearest(double x, double left, double width, [double? reach]) {
    final n = widget.mins.length;
    final slot = (width - left) / n;
    int? best;
    for (var i = 0; i < n; i++) {
      final d = (left + slot * (i + 0.5) - x).abs();
      if (reach != null && d > reach) continue;
      if (best == null || d < (left + slot * (best + 0.5) - x).abs()) best = i;
    }
    return best;
  }

  void _scrub(int? i) {
    if (i == _pick) return;
    setState(() => _pick = i);
    HapticFeedback.selectionClick();
  }

  int _step(int by) {
    final n = widget.mins.length;
    final i = _pick;
    return i == null || i >= n
        ? (by > 0 ? 0 : n - 1)
        : (i + by).clamp(0, n - 1);
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final labels = widget.labels;
    final mins = widget.mins;
    final last = labels.last;
    final describe =
        'Cardio per week, ${labels.first} to '
        '${last[0].toLowerCase()}${last.substring(1)}, goal '
        '${Fmt.minutes(widget.goalMin * 60)}, ${_min(mins.reduce(math.min))} '
        'to ${_min(mins.reduce(math.max))}, latest ${_min(mins.last)}';
    return Semantics(
      container: true,
      label: describe,
      value: _pick == null ? null : '${labels[_pick!]}, ${_min(mins[_pick!])}',
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Next point'): () =>
            setState(() => _pick = _step(1)),
        const CustomSemanticsAction(label: 'Previous point'): () =>
            setState(() => _pick = _step(-1)),
      },
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            final chart = _Chart(
              labels: labels,
              mins: mins,
              goalMin: widget.goalMin,
              pick: _pick,
              palette: p,
              scaler: scaler,
              width: box.maxWidth,
            );
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                final i = _nearest(
                  d.localPosition.dx,
                  chart.left,
                  box.maxWidth,
                  24,
                );
                setState(() => _pick = i == _pick ? null : i);
                if (i != null) HapticFeedback.selectionClick();
              },
              onHorizontalDragStart: (d) => _scrub(
                _nearest(d.localPosition.dx, chart.left, box.maxWidth),
              ),
              onHorizontalDragUpdate: (d) => _scrub(
                _nearest(d.localPosition.dx, chart.left, box.maxWidth),
              ),
              onHorizontalDragEnd: (_) => setState(() => _pick = null),
              onHorizontalDragCancel: () => setState(() => _pick = null),
              child: CustomPaint(
                size: Size(box.maxWidth, 140 + chart.band),
                painter: chart,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The y axis of a week chart whose tallest bar or goal is [top] minutes:
/// three or so ticks a doubling of 15 minutes apart, labeled in hours once
/// the top passes two, each but 0 with its unit.
({List<double> ticks, List<String> labels}) weekAxis(double top) {
  var step = 15.0;
  while (step * 3 < top) {
    step *= 2;
  }
  final hi = (top / step).ceil() * step;
  final hours = hi > 120;
  final ticks = [for (var g = 0.0; g <= hi + 0.1; g += step) g];
  return (
    ticks: ticks,
    labels: [
      for (final g in ticks)
        g == 0
            ? '0'
            : hours
            ? '${(g / 60).round()} hr'
            : '${g.toInt()} min',
    ],
  );
}

class _Chart extends CustomPainter {
  _Chart({
    required this.labels,
    required this.mins,
    required this.goalMin,
    required this.pick,
    required this.palette,
    required this.scaler,
    required this.width,
  }) {
    final axis = weekAxis(math.max(mins.reduce(math.max), goalMin.toDouble()));
    hi = axis.ticks.last;
    ticks = axis.ticks;
    tickText = axis.labels;
    goal = _text('Goal', palette.fg);
    final gutter = [
      for (final t in tickText) _text(t, palette.fg2).width,
      goal.width,
    ].reduce(math.max);
    left = math.max(48, gutter + 8);
    band =
        [for (var i = 0; i < mins.length; i++) _readout(i).height]
            .reduce(math.max) +
        goal.height / 2 +
        4;
  }

  final List<String> labels;
  final List<double> mins;
  final int goalMin;
  final int? pick;
  final Palette palette;
  final TextScaler scaler;
  final double width;
  late final double hi;
  late final List<double> ticks;
  late final List<String> tickText;
  late final TextPainter goal;
  late final double left;
  late final double band;

  TextPainter _text(
    String s,
    Color color, {
    TextStyle? style,
    double max = double.infinity,
  }) => TextPainter(
    text: TextSpan(
      text: s,
      style: (style ?? TextStyles.tabularOf(TextStyles.caption)).copyWith(
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    textHeightBehavior: TextStyles.trim,
  )..layout(maxWidth: max);

  List<TextPainter> _fitted(double width) {
    final plain = [for (final s in labels) _text(s, palette.fg2)];
    final widest = plain.fold(0.0, (w, t) => math.max(w, t.width));
    if (widest <= width || width <= 0) return plain;
    final style = TextStyles.tabularOf(TextStyles.caption);
    final small = style.copyWith(fontSize: style.fontSize! * width / widest);
    return [for (final s in labels) _text(s, palette.fg2, style: small)];
  }

  ({TextPainter head, TextPainter value, double height, double width}) _readout(
    int i,
  ) {
    final head = _text(labels[i], palette.fg2, max: math.max(width, 1));
    final value = _text(
      _min(mins[i]),
      palette.fg,
      style: TextStyles.tabularOf(TextStyles.footnote),
      max: math.max(width - 10, 1),
    );
    return (
      head: head,
      value: value,
      height: head.height + value.height,
      width: math.max(head.width, 10 + value.width),
    );
  }

  void _label(
    Canvas c,
    TextPainter t,
    Offset at, {
    double ax = 0,
    double ay = 0,
  }) => t.paint(c, Offset(at.dx - t.width * ax, at.dy - t.height * ay));

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final bottom = size.height - 24;
    final plotTop = band + 8;
    double y(double v) => bottom - (bottom - plotTop) * v / hi;
    final gy = y(goalMin.toDouble());
    final goalY = math.max(gy, band + 4 + goal.height / 2);
    final line = Paint()
      ..color = p.separator
      ..strokeWidth = 1;
    for (final (i, g) in ticks.indexed) {
      canvas.drawLine(Offset(left, y(g)), Offset(size.width, y(g)), line);
      if ((y(g) - goalY).abs() >= goal.height + 4) {
        _label(canvas, _text(tickText[i], p.fg2), Offset(0, y(g)), ay: 0.5);
      }
    }
    final slot = (size.width - left) / mins.length;
    final barW = slot * 0.42;
    final names = _fitted(slot - 2);
    for (final (i, m) in mins.indexed) {
      final x = left + slot * i + (slot - barW) / 2;
      final h = math.max(bottom - y(m), 2.0);
      final color = i == mins.length - 1 ? p.accent : p.fg2;
      final dim = pick != null && pick != i;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, bottom - h, barW, h),
          const Radius.circular(Radii.xs),
        ),
        Paint()..color = dim ? withAlpha(color, color.a * 0.35) : color,
      );
      _label(canvas, names[i], Offset(x + barW / 2, bottom + 6), ax: 0.5);
    }
    _dashed(canvas, p.bg, 3, gy, size.width);
    _dashed(canvas, p.fg, 1, gy, size.width);
    _label(canvas, goal, Offset(0, goalY), ay: 0.5);
    if (pick case final i? when i < mins.length) {
      final r = _readout(i);
      final x = (left + slot * (i + 0.5) - r.width / 2)
          .clamp(0.0, math.max(size.width - r.width, 0.0))
          .toDouble();
      r.head.paint(canvas, Offset(x, 0));
      final vy = r.head.height;
      canvas.drawCircle(
        Offset(x + 3, vy + r.value.height / 2),
        3,
        Paint()..color = i == mins.length - 1 ? p.accent : p.fg2,
      );
      r.value.paint(canvas, Offset(x + 10, vy));
    }
  }

  void _dashed(Canvas canvas, Color color, double stroke, double y, double to) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = stroke;
    for (var x = left; x < to; x += 8) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, to), y), paint);
    }
  }

  @override
  bool shouldRepaint(_Chart old) =>
      old.pick != pick ||
      old.palette != palette ||
      old.width != width ||
      old.goalMin != goalMin ||
      !_same(old.mins, mins) ||
      !_same(old.labels, labels) ||
      old.scaler != scaler;
}

bool _same<T>(List<T> a, List<T> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);
