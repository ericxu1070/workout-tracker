import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../ui/theme.dart' show Radii, Space;
import 'format.dart';
import 'metrics.dart';
import 'style.dart';

typedef Series = ({
  String name,
  Color color,
  List<Point> points,
  String? end,
  bool line,
  bool dots,
  double width,
});

Series series(
  String name,
  Color color,
  List<Point> points, {
  String? end,
  bool line = true,
  bool dots = true,
  double width = 2,
}) => (
  name: name,
  color: color,
  points: points,
  end: end,
  line: line,
  dots: dots,
  width: width,
);

typedef _Row = ({String text, Color? color});

void _hline(Canvas c, double x, double y, double w, Color color) =>
    c.drawRect(Rect.fromLTWH(x, y, w, 1), Paint()..color = color);

void _text(Canvas c, TextPainter t, Offset at) => t.paint(c, at);

/// The pinned or hovered readout: [title], then a row per value, beside
/// [markX] and clear of a mark [half] wide.
void _callout(
  Canvas c,
  Roles r,
  Size size,
  String title,
  List<_Row> rows,
  double markX, {
  double half = 0,
  double? centerY,
}) {
  final head = paintText(
    title,
    r.text(Role.caption, color: r.p.fg2, tabular: true),
  );
  final lines = [
    for (final row in rows)
      paintText(row.text, r.text(Role.footnote, tabular: true)),
  ];
  const dot = 6.0, gap = Space.xs + 2;
  final rowsW = [
    for (final (i, l) in lines.indexed)
      l.width + (rows[i].color == null ? 0 : dot + gap),
  ];
  final w = [head.width, ...rowsW].reduce(math.max) + 2 * Space.sm;
  final h =
      head.height + lines.fold(0.0, (a, l) => a + l.height) + 2 * Space.xs;
  final y = centerY == null ? 0.0 : math.max(0.0, centerY - h / 2);
  final x = markX + half + Space.sm + w <= size.width
      ? markX + half + Space.sm
      : math.max(0.0, markX - half - Space.sm - w);
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, w, h),
      const Radius.circular(Radii.sm),
    ),
    Paint()..color = r.p.elevated,
  );
  var at = y + Space.xs;
  _text(c, head, Offset(x + Space.sm, at));
  at += head.height;
  for (final (i, l) in lines.indexed) {
    var lx = x + Space.sm;
    if (rows[i].color case final color?) {
      c.drawCircle(
        Offset(lx + dot / 2, at + l.height / 2),
        dot / 2,
        Paint()..color = color,
      );
      lx += dot + gap;
    }
    _text(c, l, Offset(lx, at));
    at += l.height;
  }
}

List<double> _spread(List<double> ys, double gap, double lo, double hi) {
  final idx = List.generate(ys.length, (i) => i)
    ..sort((a, b) => ys[a].compareTo(ys[b]));
  final out = [...ys];
  for (var j = 1; j < idx.length; j++) {
    out[idx[j]] = math.max(out[idx[j]], out[idx[j - 1]] + gap);
  }
  for (var j = idx.length - 1; j >= 0; j--) {
    final limit = j == idx.length - 1 ? hi : out[idx[j + 1]] - gap;
    out[idx[j]] = math.max(lo, math.min(out[idx[j]], limit));
  }
  return out;
}

/// Hover reads the value under the pointer; a click pins it, and a second
/// click on it lets go.
class _Pointer<T> extends StatefulWidget {
  const _Pointer({required this.at, required this.paint, required this.height});

  final T? Function(Size size, double x) at;
  final CustomPainter Function(T? hovered, T? pinned) paint;
  final double height;

  @override
  State<_Pointer<T>> createState() => _PointerState<T>();
}

class _PointerState<T> extends State<_Pointer<T>> {
  T? hovered;
  T? pinned;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = Size(box.maxWidth, widget.height);
      return MouseRegion(
        onHover: (e) =>
            setState(() => hovered = widget.at(size, e.localPosition.dx)),
        onExit: (_) => setState(() => hovered = null),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (e) {
            final t = widget.at(size, e.localPosition.dx);
            if (t == null) return;
            setState(() => pinned = pinned == t ? null : t);
          },
          child: CustomPaint(
            size: size,
            painter: widget.paint(hovered, pinned),
          ),
        ),
      );
    },
  );
}

/// Lines and dots over time, each line's latest value labeled at its end.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.series,
    required this.height,
    this.unit = '',
    this.fmt = grouped,
    this.rightMargin = 96,
  });

  final List<Series> series;
  final double height;
  final String unit;
  final String Function(double) fmt;
  final double rightMargin;

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    final g = _LineGeometry(this, r);
    return _Pointer<int>(
      height: height,
      at: (size, x) => g.at(size).nearest(x),
      paint: (hovered, pinned) => _LinePainter(
        g,
        r,
        hovered ?? (g.times.contains(pinned) ? pinned : null),
      ),
    );
  }
}

final class _LineGeometry {
  _LineGeometry(this.chart, this.roles)
    : drawn = [
        for (final s in chart.series)
          if (s.points.isNotEmpty) s,
      ] {
    all = [for (final s in drawn) ...s.points];
    times = {for (final p in all) p.t}.toList()..sort();
    final lo = all.isEmpty ? 0 : all.map((p) => p.t).reduce(math.min);
    final hi = all.isEmpty ? 1 : all.map((p) => p.t).reduce(math.max);
    const half = 3.5 * 86400000;
    tMin = hi > lo ? lo.toDouble() : lo - half;
    tMax = hi > lo ? hi.toDouble() : hi + half;
    yAxis = all.isEmpty
        ? [0, 1]
        : ticks(
            all.map((p) => p.v).reduce(math.min),
            all.map((p) => p.v).reduce(math.max),
            4,
          );
  }

  final LineChart chart;
  final Roles roles;
  final List<Series> drawn;
  late final List<Point> all;
  late final List<int> times;
  late final double tMin, tMax;
  late final List<double> yAxis;
  late Size size;

  double get yLo => yAxis.first;
  double get yHi => yAxis.last;
  String tick(double v) => chart.fmt(v) + (v == yHi ? chart.unit : '');
  TextStyle get tickStyle =>
      roles.text(Role.caption, color: roles.p.fg2, tabular: true);
  late final double x0 = paintText(tick(yHi), tickStyle).width + Space.sm;
  static const y0 = 8.0;
  double get plotW => size.width - x0 - chart.rightMargin;
  double get plotH => size.height - y0 - 28;
  double px(num t) => x0 + 10 + (t - tMin) / (tMax - tMin) * (plotW - 20);
  double py(double v) => y0 + (1 - (v - yLo) / (yHi - yLo)) * plotH;

  _LineGeometry at(Size s) {
    size = s;
    return this;
  }

  int? nearest(double x) {
    int? best;
    var bestD = double.infinity;
    for (final t in times) {
      final d = (px(t) - x).abs();
      if (d < bestD) {
        bestD = d;
        best = t;
      }
    }
    return best;
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.g, this.r, this.shown);

  final _LineGeometry g;
  final Roles r;
  final int? shown;

  @override
  void paint(Canvas c, Size size) {
    g.at(size);
    final p = r.p;
    for (final v in g.yAxis) {
      final y = g.py(v);
      _hline(c, g.x0, y, g.plotW, p.separator);
      final t = paintText(g.tick(v), g.tickStyle);
      _text(c, t, Offset(g.x0 - Space.sm - t.width, y - t.height / 2));
    }
    if (g.all.isNotEmpty) {
      final labels = r.text(Role.caption, color: p.fg2);
      for (final t in weekTicks(
        g.tMin.round(),
        g.tMax.round(),
        math.max(3, g.plotW ~/ 90),
      )) {
        final x = g.px(t);
        if (x < g.x0 || x > g.x0 + g.plotW) continue;
        final l = paintText(dayLabel(t), labels);
        _text(
          c,
          l,
          Offset(
            math.max(g.x0, math.min(g.x0 + g.plotW - l.width, x - l.width / 2)),
            _LineGeometry.y0 + g.plotH + 8,
          ),
        );
      }
    }
    final labeled = [
      for (final (i, s) in g.drawn.indexed)
        if (s.end != null) i,
    ];
    final ends = _spread(
      [for (final i in labeled) g.py(g.drawn[i].points.last.v)],
      18,
      _LineGeometry.y0,
      _LineGeometry.y0 + g.plotH,
    );
    for (final (i, s) in g.drawn.indexed) {
      if (s.line) {
        final path = Path();
        for (final (j, pt) in s.points.indexed) {
          final o = Offset(g.px(pt.t), g.py(pt.v));
          j == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
        }
        c.drawPath(
          path,
          Paint()
            ..color = s.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = s.width
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round,
        );
      }
      if (s.dots) {
        for (final (j, pt) in s.points.indexed) {
          final o = Offset(g.px(pt.t), g.py(pt.v));
          if (j == s.points.length - 1) {
            c.drawCircle(o, 4, Paint()..color = s.color);
          } else {
            c.drawCircle(o, 2.5, Paint()..color = p.bg);
            c.drawCircle(
              o,
              1.75,
              Paint()
                ..color = s.color
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
            );
          }
        }
      }
      final k = labeled.indexOf(i);
      if (k >= 0) {
        final x = g.px(s.points.last.t) + 10;
        final l = TextPainter(
          text: TextSpan(
            text: s.end,
            style: r.text(Role.footnote, weight: FontWeight.w600),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: math.max(0, size.width - x));
        _text(c, l, Offset(x, ends[k] - l.height / 2));
      }
    }
    final t = shown;
    if (t == null) return;
    final x = g.px(t);
    c.drawRect(
      Rect.fromLTWH(x, _LineGeometry.y0, 1, g.plotH),
      Paint()..color = p.fg3,
    );
    final picked = [
      for (final s in g.drawn)
        for (final pt in s.points)
          if (pt.t == t) (s: s, p: pt),
    ];
    for (final (:s, p: pt) in picked) {
      final o = Offset(g.px(pt.t), g.py(pt.v));
      c.drawCircle(o, 6, Paint()..color = p.bg);
      c.drawCircle(o, 4, Paint()..color = s.color);
    }
    _callout(c, r, size, dayLabel(t), [
      for (final (:s, p: pt) in picked)
        (text: '${s.name} ${g.chart.fmt(pt.v)}${g.chart.unit}', color: s.color),
    ], x);
  }

  @override
  bool shouldRepaint(_LinePainter old) => true;
}

/// One bar per week, the latest in the accent and the tallest labeled.
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.labels,
    required this.height,
    this.unit = '',
    this.fmt = grouped,
    this.say,
  });

  final List<double> values;
  final List<String> labels;
  final double height;
  final String unit;
  final String Function(double) fmt;
  final String Function(double)? say;

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    final g = _BarGeometry(this, r);
    return _Pointer<int>(
      height: height,
      at: (size, x) => g.at(size).index(x),
      paint: (hovered, pinned) => _BarPainter(
        g,
        r,
        hovered ?? (pinned != null && pinned < values.length ? pinned : null),
      ),
    );
  }
}

final class _BarGeometry {
  _BarGeometry(this.chart, this.roles)
    : yAxis = ticks(0, chart.values.fold(1.0, math.max), 3);

  final BarChart chart;
  final Roles roles;
  final List<double> yAxis;
  late Size size;

  double get yHi => yAxis.last;
  String tick(double v) => chart.fmt(v) + (v == yHi ? chart.unit : '');
  TextStyle get tickStyle =>
      roles.text(Role.caption, color: roles.p.fg2, tabular: true);
  late final double x0 = paintText(tick(yHi), tickStyle).width + Space.sm;
  static const y0 = 20.0;
  int get n => chart.values.length;
  double get plotW => size.width - x0;
  double get plotH => size.height - y0 - 28;
  double get slot => n > 0 ? plotW / n : plotW;
  double get barW => math.min(28, slot * 0.6);
  double py(double v) => y0 + (1 - v / yHi) * plotH;

  _BarGeometry at(Size s) {
    size = s;
    return this;
  }

  int? index(double x) =>
      x < x0 || n == 0 ? null : ((x - x0) / slot).floor().clamp(0, n - 1);
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.g, this.r, this.shown);

  final _BarGeometry g;
  final Roles r;
  final int? shown;

  @override
  void paint(Canvas c, Size size) {
    g.at(size);
    final p = r.p;
    final values = g.chart.values;
    for (final v in g.yAxis) {
      final y = g.py(v);
      _hline(c, g.x0, y, g.plotW, p.separator);
      final t = paintText(g.tick(v), g.tickStyle);
      _text(c, t, Offset(g.x0 - Space.sm - t.width, y - t.height / 2));
    }
    final s = shown;
    if (s != null) {
      c.drawRect(
        Rect.fromLTWH(
          (g.x0 + (s + 0.5) * g.slot).roundToDouble(),
          _BarGeometry.y0,
          1,
          math.max(0, g.py(values[s]) - _BarGeometry.y0 - 2),
        ),
        Paint()..color = p.fg3,
      );
    }
    final top = values.isEmpty ? -1 : values.indexOf(values.reduce(math.max));
    final every = math.max(1, (52 / g.slot).ceil());
    for (final (i, v) in values.indexed) {
      final cx = g.x0 + (i + 0.5) * g.slot;
      final latest = i == values.length - 1;
      final h = math.max(2.0, g.plotH * v / g.yHi);
      final color = latest
          ? p.accent
          : s == i
          ? p.fg2
          : r.neutralMark;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            cx - g.barW / 2,
            _BarGeometry.y0 + g.plotH - h,
            g.barW,
            h,
          ),
          Radius.circular(math.min(Radii.xs, g.barW / 4)),
        ),
        Paint()
          ..color = s != null && s != i
              ? color.withValues(alpha: color.a * 0.35)
              : color,
      );
      if ((latest || i == top) && s == null) {
        final l = paintText(
          g.chart.fmt(v),
          r.text(Role.caption, weight: FontWeight.w600),
        );
        _text(c, l, Offset(cx - l.width / 2, g.py(v) - l.height - 4));
      }
      if (i % every == (values.length - 1) % every) {
        final l = paintText(
          i < g.chart.labels.length ? g.chart.labels[i] : '',
          r.text(Role.caption, color: p.fg2),
        );
        _text(c, l, Offset(cx - l.width / 2, _BarGeometry.y0 + g.plotH + 8));
      }
    }
    if (s == null) return;
    _callout(
      c,
      r,
      size,
      s < g.chart.labels.length ? g.chart.labels[s] : '',
      [
        (
          text: (g.chart.say ?? (v) => grouped(v) + g.chart.unit)(values[s]),
          color: null,
        ),
      ],
      g.x0 + (s + 0.5) * g.slot,
      half: g.barW / 2,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) => true;
}

String _describe(TimelineRow row, Mark e) {
  final tier = tierName(e.tier);
  return switch (e.kind) {
    'cycle_repeat' =>
      '${row.name} $tier week 3 short, repeats at ${e.toWeight} lb',
    'reset' => '${row.name} $tier reset to ${e.toStage} at ${e.toWeight} lb',
    _ => '${row.name} $tier ${e.fromStage} to ${e.toStage} at ${e.toWeight} lb',
  };
}

/// Stage changes, resets and cycle repeats per lift on one time axis.
class StallTimeline extends StatelessWidget {
  const StallTimeline({super.key, required this.timeline});

  final Timeline timeline;

  static const nameW = 132.0;
  static const rowH = 28.0;

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    final rows = timeline.rows;
    double px(double w, int t) =>
        nameW +
        10 +
        (timeline.end > timeline.start
            ? (t - timeline.start) /
                  (timeline.end - timeline.start) *
                  (w - nameW - 20)
            : (w - nameW - 20) / 2);
    return _TimelineHover(
      rows: rows,
      px: px,
      roles: r,
      timeline: timeline,
      height: rows.length * rowH + 28,
    );
  }
}

class _TimelineHover extends StatefulWidget {
  const _TimelineHover({
    required this.rows,
    required this.px,
    required this.roles,
    required this.timeline,
    required this.height,
  });

  final List<TimelineRow> rows;
  final double Function(double, int) px;
  final Roles roles;
  final Timeline timeline;
  final double height;

  @override
  State<_TimelineHover> createState() => _TimelineHoverState();
}

class _TimelineHoverState extends State<_TimelineHover> {
  (int, int)? tip;

  (int, int)? _hit(double w, Offset at) {
    final row = at.dy ~/ StallTimeline.rowH;
    if (row < 0 || row >= widget.rows.length) return null;
    for (final (i, e) in widget.rows[row].events.indexed.toList().reversed) {
      if ((at.dx - widget.px(w, e.t)).abs() <= 8) return (row, i);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = Size(box.maxWidth, widget.height);
      return MouseRegion(
        onHover: (e) => setState(() => tip = _hit(size.width, e.localPosition)),
        onExit: (_) => setState(() => tip = null),
        child: CustomPaint(
          size: size,
          painter: _TimelinePainter(
            widget.timeline,
            widget.roles,
            tip,
            widget.px,
          ),
        ),
      );
    },
  );
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter(this.timeline, this.r, this.tip, this.px);

  final Timeline timeline;
  final Roles r;
  final (int, int)? tip;
  final double Function(double, int) px;

  @override
  void paint(Canvas c, Size size) {
    const rowH = StallTimeline.rowH, nameW = StallTimeline.nameW;
    final p = r.p;
    for (final (i, row) in timeline.rows.indexed) {
      final mid = i * rowH + rowH / 2;
      final name = TextPainter(
        text: TextSpan(text: row.name, style: r.text(Role.callout)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: nameW - 12);
      _text(c, name, Offset(0, mid - name.height / 2));
      _hline(c, nameW, mid - 0.5, size.width - nameW, p.separator);
      for (final (j, e) in row.events.indexed) {
        final x = px(size.width, e.t);
        final reset = e.kind == 'reset';
        final ring = e.kind == 'cycle_repeat';
        final grow = tip == (i, j) ? 1.3 : 1.0;
        final radius = (reset ? 5.0 : 4.0) * grow;
        final o = Offset(x, mid);
        c.drawCircle(
          o,
          radius,
          Paint()
            ..color = reset
                ? p.red
                : ring
                ? p.bg
                : r.warning,
        );
        if (ring) {
          c.drawCircle(
            o,
            radius - 1,
            Paint()
              ..color = r.warning
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
        if (reset) {
          final l = paintText(
            'Reset',
            r.text(Role.footnote, weight: FontWeight.w600),
          );
          _text(c, l, Offset(x + 10, mid - l.height / 2));
        }
      }
    }
    if (timeline.end > timeline.start) {
      final plotW = size.width - nameW;
      for (final t in weekTicks(
        timeline.start,
        timeline.end,
        math.max(2, plotW ~/ 90),
      )) {
        final x = px(size.width, t);
        if (x < nameW || x > size.width) continue;
        final l = paintText(dayLabel(t), r.text(Role.caption, color: p.fg2));
        _text(
          c,
          l,
          Offset(
            math.max(nameW, math.min(size.width - l.width, x - l.width / 2)),
            timeline.rows.length * rowH + 8,
          ),
        );
      }
    }
    if (tip case (final i, final j)) {
      final row = timeline.rows[i];
      final e = row.events[j];
      _callout(
        c,
        r,
        size,
        dayLabel(e.t),
        [(text: _describe(row, e), color: null)],
        px(size.width, e.t),
        half: 8,
        centerY: i * rowH + rowH / 2,
      );
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter old) => true;
}

/// Median rest against the timer's target, one bar per tier.
class RestChart extends StatelessWidget {
  const RestChart({super.key, required this.rows});

  final List<RestRow> rows;

  @override
  Widget build(BuildContext context) {
    final r = Desk.of(context);
    const labelW = 72.0, valueW = 128.0, rowH = 36.0;
    final maxSec =
        rows.fold(
          1.0,
          (a, row) => math.max(a, math.max(row.actual, row.target)),
        ) *
        1.08;
    return LayoutBuilder(
      builder: (context, box) {
        final barW = box.maxWidth - labelW - valueW - 12;
        return Column(
          children: [
            for (final row in rows)
              SizedBox(
                height: rowH,
                child: Stack(
                  alignment: AlignmentDirectional.centerStart,
                  children: [
                    SizedBox(
                      width: labelW,
                      child: DText(tierName(row.tier), role: Role.callout),
                    ),
                    Positioned(
                      left: labelW,
                      child: Container(
                        width: math.max(2, barW * row.actual / maxSec),
                        height: 10,
                        decoration: BoxDecoration(
                          color: r.neutralMark,
                          borderRadius: BorderRadius.circular(Radii.xs),
                        ),
                      ),
                    ),
                    Positioned(
                      left: labelW + barW * row.target / maxSec - 1,
                      child: Container(
                        width: 2,
                        height: 20,
                        decoration: ShapeDecoration(
                          color: r.p.fg,
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      width: valueW,
                      child: DText(
                        '${clock(row.actual)} vs ${clock(row.target)}',
                        role: Role.callout,
                        tabular: true,
                        align: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
