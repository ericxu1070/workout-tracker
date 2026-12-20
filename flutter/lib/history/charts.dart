import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../log/exact.dart';
import '../log/kotlin.dart';
import '../log/time.dart';
import '../ui/format.dart';
import '../ui/haptics.dart';
import '../ui/theme.dart';
import 'history_math.dart';

final _caption = TextStyles.tabularOf(TextStyles.caption);
final _footnote = TextStyles.tabularOf(TextStyles.footnote);

TextPainter _text(
  String text,
  TextStyle style,
  TextScaler scaler, {
  double maxWidth = double.infinity,
  int? maxLines,
  bool ellipsis = false,
}) => TextPainter(
  text: TextSpan(text: text, style: style),
  textDirection: TextDirection.ltr,
  textScaler: scaler,
  maxLines: maxLines,
  ellipsis: ellipsis ? '…' : null,
)..layout(maxWidth: maxWidth);

/// [text] in a chart's caption style at [at], [alignX] and [alignY] of its
/// size back from there.
void drawLabel(
  Canvas canvas,
  TextScaler scaler,
  String text,
  Offset at,
  Color color, {
  double alignX = 0,
  double alignY = 0,
}) {
  final t = _text(text, _caption.copyWith(color: color), scaler);
  t.paint(canvas, Offset(at.dx - t.width * alignX, at.dy - t.height * alignY));
}

/// A dashed 1 dp line at height [y] from [from] to [to], each dash on a 3 dp
/// dash of [halo], the page color, so it reads over a bar and the page alike.
void drawDashed(
  Canvas canvas,
  Color color,
  Color halo,
  double y,
  double from,
  double to,
) {
  for (final (c, w) in [(halo, 3.0), (color, 1.0)]) {
    final paint = Paint()
      ..color = c
      ..strokeWidth = w;
    for (var x = from; x < to; x += 8) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, to), y), paint);
    }
  }
}

/// One point's readout: its caption ([title] and any note), then its values,
/// each after a dot in its series' color.
final class ReadoutText {
  const ReadoutText(this.title, this.values, [this.note]);

  final String title;
  final List<(String, Color)> values;
  final String? note;
}

final class _Readout {
  _Readout(this.head, this.rows, this.width, this.height);

  final TextPainter head;
  final List<List<(TextPainter, Color)>> rows;
  final double width;
  final double height;
}

const _dot = 10.0;
const _between = 12.0;

_Readout _layout(TextScaler scaler, Palette p, double width, ReadoutText r) {
  final w = math.max(width, 1.0);
  final head = _text(
    [r.title, ?r.note].join(' · '),
    _caption.copyWith(color: p.fg2),
    scaler,
    maxWidth: w,
  );
  final items = [
    for (final (text, color) in r.values)
      (
        _text(
          text,
          _footnote.copyWith(color: p.fg),
          scaler,
          maxWidth: math.max(w - _dot, 1),
        ),
        color,
      ),
  ];
  final rows = <List<(TextPainter, Color)>>[];
  var used = 0.0;
  for (final item in items) {
    final iw = _dot + item.$1.width;
    if (rows.isEmpty || used + _between + iw > width) {
      rows.add([item]);
      used = iw;
    } else {
      rows.last.add(item);
      used += _between + iw;
    }
  }
  final rowWidth = rows
      .map(
        (row) =>
            row.fold(0.0, (s, e) => s + _dot + e.$1.width) +
            _between * (row.length - 1),
      )
      .fold(0.0, math.max);
  final rowsHeight = rows.fold(
    0.0,
    (s, row) => s + row.map((e) => e.$1.height).reduce(math.max),
  );
  return _Readout(
    head,
    rows,
    math.max(head.width, rowWidth),
    head.height + rowsHeight,
  );
}

/// The band above a chart's plot that holds the picked point's readout, so
/// the readout never covers the data: as tall as the tallest of [points]'
/// readouts at the reader's text size, then 4 dp and half a caption line.
double readoutBand(
  TextScaler scaler,
  Palette p,
  double width,
  List<ReadoutText> points,
) =>
    points.map((r) => _layout(scaler, p, width, r).height).fold(0.0, math.max) +
    _text('0', _caption, scaler).height / 2 +
    4;

/// The picked point's readout at the top of the chart, centered on [x] and
/// kept inside it.
void drawCallout(
  Canvas canvas,
  Size size,
  TextScaler scaler,
  Palette p,
  double x,
  ReadoutText r,
) {
  final out = _layout(scaler, p, size.width, r);
  final left = (x - out.width / 2)
      .clamp(0.0, math.max(size.width - out.width, 0.0))
      .toDouble();
  out.head.paint(canvas, Offset(left, 0));
  var y = out.head.height;
  for (final row in out.rows) {
    var at = left;
    for (final (text, color) in row) {
      canvas.drawCircle(
        Offset(at + 3, y + text.height / 2),
        3,
        Paint()..color = color,
      );
      text.paint(canvas, Offset(at + _dot, y));
      at += _dot + text.width + _between;
    }
    y += row.map((e) => e.$1.height).reduce(math.max);
  }
}

/// Touch for every chart: a tap pins the nearest point (within 24 dp), and
/// tapping it again or empty plot clears it; a sideways drag scrubs with a
/// tick at each new point and clears on release; a vertical drag is left to
/// the page. [describe] sums the chart up for screen readers, whose Next
/// point and Previous point actions step the pick, and [read] is the picked
/// point's value. [xAt] places point i in a chart that wide.
class ChartPick extends StatefulWidget {
  const ChartPick({
    super.key,
    required this.count,
    required this.describe,
    required this.read,
    required this.xAt,
    required this.builder,
  });

  final int count;
  final String describe;
  final String Function(int) read;
  final double Function(int i, double width) xAt;
  final Widget Function(BuildContext context, int? pick) builder;

  @override
  State<ChartPick> createState() => _ChartPickState();
}

class _ChartPickState extends State<ChartPick> {
  int? _pick;
  double _width = 0;

  @override
  void didUpdateWidget(ChartPick old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count) _pick = null;
  }

  int? _nearest(double x, [double reach = double.infinity]) =>
      nearestPoint(x, widget.count, (i) => widget.xAt(i, _width), reach: reach);

  void _scrub(double x) {
    final i = _nearest(x);
    if (i == _pick) return;
    Haptics.selectionClick();
    setState(() => _pick = i);
  }

  void _step(int by) =>
      setState(() => _pick = stepPick(_pick, widget.count, by));

  @override
  Widget build(BuildContext context) {
    final pick = _pick != null && _pick! < widget.count ? _pick : null;
    return LayoutBuilder(
      builder: (context, box) {
        _width = box.maxWidth;
        return Semantics(
          container: true,
          label: widget.describe,
          value: pick == null ? null : widget.read(pick),
          customSemanticsActions: widget.count == 0
              ? null
              : {
                  const CustomSemanticsAction(label: 'Next point'): () =>
                      _step(1),
                  const CustomSemanticsAction(label: 'Previous point'): () =>
                      _step(-1),
                },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final i = _nearest(d.localPosition.dx, 24);
              if (i != null) Haptics.selectionClick();
              setState(() => _pick = i == _pick ? null : i);
            },
            onHorizontalDragStart: (d) => _scrub(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => _scrub(d.localPosition.dx),
            onHorizontalDragEnd: (_) => setState(() => _pick = null),
            child: ExcludeSemantics(child: widget.builder(context, pick)),
          ),
        );
      },
    );
  }
}

/// A line chart's end labels, one per series as `(name, value)` (null for a
/// series with no points): each series' name and newest value beside its
/// line's end, the name set over the value when a pair does not fit side by
/// side in the third of the width the labels may take.
final class EndLabels {
  EndLabels(this.scaler, this.labels)
    : line = _text('0', _caption, scaler).height {
    final kept = labels.nonNulls;
    _joined = [
      for (final (n, v) in kept)
        _wide([n, v].where((s) => s.isNotEmpty).join(' ')),
    ];
    _apart = [for (final (n, v) in kept) math.max(_wide(n), _wide(v))];
  }

  final TextScaler scaler;
  final List<(String, String)?> labels;
  final double line;
  late final List<double> _joined;
  late final List<double> _apart;

  double _wide(String s) => _text(s, _caption, scaler).width;

  bool stacked(double w) => _joined.any((j) => 8 + j > w / 3);

  double gap(double w) => math.min(
    math.max(64.0, 8 + (stacked(w) ? _apart : _joined).fold(0.0, math.max)),
    w / 3,
  );

  List<List<TextPainter>> rows(
    int i,
    double room,
    bool stacked, [
    Color? color,
  ]) {
    final (name, value) = labels[i]!;
    final s = _caption.copyWith(color: color);
    if (name.isEmpty) {
      return [
        [_text(value, s, scaler)],
      ];
    }
    final num = _text(stacked ? value : ' $value', s, scaler);
    final n = _text(
      name,
      s,
      scaler,
      maxWidth: math.max(room - (stacked ? 0 : num.width), 0),
      maxLines: 1,
      ellipsis: true,
    );
    return stacked
        ? [
            [n],
            [num],
          ]
        : [
            [n, num],
          ];
  }

  void draw(
    Canvas canvas,
    int i,
    Offset at,
    Color color,
    double room,
    bool stacked,
  ) {
    final rs = rows(i, room, stacked, color);
    for (final (r, row) in rs.indexed) {
      var x = at.dx;
      final y = at.dy - (rs.length - 1 - r) * line;
      for (final piece in row) {
        piece.paint(canvas, Offset(x, y - piece.height / 2));
        x += piece.width;
      }
    }
  }
}

/// Lines over time, each point at its date. The axis is as wide as its
/// widest label and never under 48 dp; up to 20 points, each shows as a dot.
/// [rings] are the times drawn as rings (a top-sets workout); [note] adds a
/// line to a time's readout; [widths] sets each line's width.
class LineChart extends StatelessWidget {
  const LineChart({
    super.key,
    required this.series,
    required this.names,
    required this.title,
    required this.today,
    this.unit = ' lb',
    this.minSpan = 15,
    this.value,
    this.rings = const {},
    this.note,
    this.widths = const [],
  });

  final List<(List<Pt>, Color)> series;
  final List<String> names;
  final String title;
  final Day today;
  final String unit;
  final double minSpan;
  final String Function(double)? value;
  final Set<Stamp> rings;
  final String? Function(Stamp)? note;
  final List<double> widths;

  String _value(double f) {
    final v = floatDecimal(f);
    return value?.call(v) ?? '${roundToInt(v)}';
  }

  String _withUnit(double v) {
    final s = _value(v);
    return unit.trim().isNotEmpty && s.endsWith(unit.trim()) ? s : s + unit;
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final all = [for (final (pts, _) in series) ...pts];
    final times = {for (final pt in all) pt.t.epochSecond}.toList()..sort();
    final dateOf = {
      for (final t in times) t: all.firstWhere((pt) => pt.t.epochSecond == t).t,
    };
    final lo0 = all.map((pt) => pt.v).reduce(math.min);
    final hi0 = all.map((pt) => pt.v).reduce(math.max);
    final step = niceStep(math.max(toFloat(hi0 - lo0), minSpan));
    final lo = toFloat(
      (toFloat(lo0 / step) + toFloat(0.001)).floorToDouble() * step,
    );
    final hiRaw = toFloat(
      (toFloat(hi0 / step) - toFloat(0.001)).ceilToDouble() * step,
    );
    final hi = hiRaw <= lo ? toFloat(lo + step) : hiRaw;
    final ticks = [
      for (var k = 0; k <= mathRound(toFloat((hi - lo) / step)); k++)
        toFloat(lo + toFloat(k * step)),
    ];
    final places = decimals(step);
    final tickText = [
      for (final (i, g) in ticks.indexed)
        javaFixed(g, places) + (i == ticks.length - 1 ? unit : ''),
    ];
    final tickWidth = tickText
        .map((t) => _text(t, _caption, scaler).width)
        .reduce(math.max);
    final left = math.max(48.0, tickWidth + 8);
    final ends = EndLabels(scaler, [
      for (final (i, (pts, _)) in series.indexed)
        pts.isEmpty ? null : (names[i], _value(pts.last.v)),
    ]);
    double xOf(int t, double w) {
      final right = w - ends.gap(w);
      final span = times.last - times.first;
      return span <= 0
          ? (left + right) / 2
          : left + (right - left) * ((t - times.first) / span);
    }

    List<(String, Color)> at(int i) => [
      for (final (si, (pts, color)) in series.indexed)
        if (pts.where((pt) => pt.t.epochSecond == times[i]).firstOrNull
            case final pt?)
          (
            [names[si], _withUnit(pt.v)].where((s) => s.isNotEmpty).join(' '),
            color,
          ),
    ];
    ReadoutText readout(int i) {
      final d = dateOf[times[i]]!;
      return ReadoutText(Fmt.shortDate(d.date, today), at(i), note?.call(d));
    }

    String read(int i) {
      final d = dateOf[times[i]]!;
      return '${Fmt.shortDate(d.date, today)}, '
          '${[...at(i).map((a) => a.$1), ?note?.call(d)].join(', ')}';
    }

    final describe = lineSummary(
      title,
      [for (final (i, (pts, _)) in series.indexed) (names[i], pts)],
      _withUnit,
      today,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final band = readoutBand(scaler, p, box.maxWidth, [
          for (var i = 0; i < times.length; i++) readout(i),
        ]);
        return ChartPick(
          count: times.length,
          describe: describe,
          read: read,
          xAt: (i, w) => xOf(times[i], w),
          builder: (context, pick) => CustomPaint(
            size: Size(box.maxWidth, 200 + band),
            painter: _LinePainter(
              chart: this,
              p: p,
              scaler: scaler,
              band: band,
              left: left,
              times: times,
              ticks: ticks,
              tickText: tickText,
              lo: lo,
              hi: hi,
              ends: ends,
              xOf: xOf,
              pick: pick,
              readout: pick == null ? null : readout(pick),
            ),
          ),
        );
      },
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.chart,
    required this.p,
    required this.scaler,
    required this.band,
    required this.left,
    required this.times,
    required this.ticks,
    required this.tickText,
    required this.lo,
    required this.hi,
    required this.ends,
    required this.xOf,
    required this.pick,
    required this.readout,
  });

  final LineChart chart;
  final Palette p;
  final TextScaler scaler;
  final double band;
  final double left;
  final List<int> times;
  final List<double> ticks;
  final List<String> tickText;
  final double lo;
  final double hi;
  final EndLabels ends;
  final double Function(int, double) xOf;
  final int? pick;
  final ReadoutText? readout;

  @override
  void paint(Canvas canvas, Size size) {
    final right = size.width - ends.gap(size.width);
    final top = band + 8;
    final bottom = size.height - 24;
    double x(int t) => xOf(t, size.width);
    double y(double v) => bottom - (bottom - top) * (v - lo) / (hi - lo);
    final grid = Paint()
      ..color = p.separator
      ..strokeWidth = 1;
    for (final (i, g) in ticks.indexed) {
      canvas.drawLine(Offset(left, y(g)), Offset(size.width, y(g)), grid);
      drawLabel(
        canvas,
        scaler,
        tickText[i],
        Offset(0, y(g)),
        p.fg2,
        alignY: 0.5,
      );
    }
    final all = [for (final (pts, _) in chart.series) ...pts];
    if (times.length == 1) {
      drawLabel(
        canvas,
        scaler,
        Fmt.shortDate(all.first.t.date, chart.today),
        Offset(x(times.first), bottom + 6),
        p.fg2,
        alignX: 0.5,
      );
    } else {
      final first = Fmt.shortDate(
        all.map((pt) => pt.t).reduce((a, b) => b.compareTo(a) < 0 ? b : a).date,
        chart.today,
      );
      final last = Fmt.shortDate(
        all.map((pt) => pt.t).reduce((a, b) => b.compareTo(a) > 0 ? b : a).date,
        chart.today,
      );
      double wide(String s) => _text(s, _caption, scaler).width;
      if (left + wide(first) + 4 <= right - wide(last)) {
        drawLabel(canvas, scaler, first, Offset(left, bottom + 6), p.fg2);
      }
      drawLabel(
        canvas,
        scaler,
        last,
        Offset(right, bottom + 6),
        p.fg2,
        alignX: 1,
      );
    }
    final endsAt = <(Offset, int, Color)>[];
    for (final (si, (pts, color)) in chart.series.indexed) {
      if (pts.isEmpty) continue;
      final path = Path();
      for (final (i, pt) in pts.indexed) {
        final o = Offset(x(pt.t.epochSecond), y(pt.v));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = si < chart.widths.length ? chart.widths[si] : 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      final fill = Paint()..color = color;
      final bg = Paint()..color = p.bg;
      Paint ring(double w) => Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w;
      for (final pt in pts.take(pts.length - 1)) {
        final o = Offset(x(pt.t.epochSecond), y(pt.v));
        if (chart.rings.contains(pt.t)) {
          canvas
            ..drawCircle(o, 3.5, bg)
            ..drawCircle(o, 3.5, ring(1.5));
        } else if (times.length <= 20) {
          canvas.drawCircle(o, 3, fill);
        }
      }
      final last = pts.last;
      final end = Offset(x(last.t.epochSecond), y(last.v));
      if (chart.rings.contains(last.t)) {
        canvas
          ..drawCircle(end, 4, bg)
          ..drawCircle(end, 4, ring(2));
      } else {
        canvas.drawCircle(end, 4, fill);
      }
      endsAt.add((end, si, color));
    }
    final stacked = ends.stacked(size.width);
    final gap = math.max(16.0, ends.line * (stacked ? 2 : 1));
    final sorted = [...endsAt]..sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
    final ys = List.filled(sorted.length, 0.0);
    for (final (i, (end, _, _)) in sorted.indexed) {
      ys[i] = i == 0 ? end.dy : math.max(end.dy, ys[i - 1] + gap);
    }
    for (var i = ys.length - 1; i >= 0; i--) {
      ys[i] = math.min(ys[i], i == ys.length - 1 ? bottom : ys[i + 1] - gap);
    }
    for (final (i, (end, label, color)) in sorted.indexed) {
      ends.draw(
        canvas,
        label,
        Offset(end.dx + 8, ys[i]),
        color,
        size.width - end.dx - 8,
        stacked,
      );
    }
    if (pick case final i?) {
      final px = x(times[i]);
      canvas.drawLine(
        Offset(px, top),
        Offset(px, bottom),
        Paint()
          ..color = p.fg3
          ..strokeWidth = 1,
      );
      for (final (pts, color) in chart.series) {
        if (pts.where((pt) => pt.t.epochSecond == times[i]).firstOrNull
            case final pt?) {
          canvas
            ..drawCircle(Offset(px, y(pt.v)), 6, Paint()..color = p.bg)
            ..drawCircle(Offset(px, y(pt.v)), 4, Paint()..color = color);
        }
      }
      drawCallout(canvas, size, scaler, p, px, readout!);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => true;
}

/// What a [BarChart] of [dates] writes on its axes: a y tick every [step]
/// minutes up to [hi], each but 0 with its unit, and the date under each end,
/// once when both ends fall on the same day.
({List<String> ticks, List<String> ends}) barLabels(
  List<Day> dates,
  double step,
  double hi,
  Day today,
) => (
  ticks: [
    for (var g = 0.0; g <= hi + 0.1; g = toFloat(g + step))
      g == 0 ? '0' : '${g.toInt()} min',
  ],
  ends: {
    Fmt.shortDate(dates.first, today),
    Fmt.shortDate(dates.last, today),
  }.toList(),
);

/// Bars of workout minutes over the last workouts, all in the accent, under
/// a dashed [averageSec] line.
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.dates,
    required this.secs,
    required this.today,
    this.averageSec,
  });

  final List<Day> dates;
  final List<int> secs;
  final Day today;
  final int? averageSec;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final mins = [for (final s in secs) toFloat(s / 60)];
    final most = mins.reduce(math.max);
    final step = niceStep(math.max(most, 30));
    final hi = toFloat((toFloat(most / step)).ceilToDouble() * step);
    final labels = barLabels(dates, step, hi, today);
    final left = math.max(
      48.0,
      [for (final t in labels.ticks) _text(t, _caption, scaler).width + 8]
          .reduce(math.max),
    );
    ReadoutText readout(int i) => ReadoutText(Fmt.shortDate(dates[i], today), [
      (Fmt.minutes(secs[i]), p.accent),
    ]);
    double xAt(int i, double w) => left + (w - left) / secs.length * (i + 0.5);
    return LayoutBuilder(
      builder: (context, box) {
        final band = readoutBand(scaler, p, box.maxWidth, [
          for (var i = 0; i < secs.length; i++) readout(i),
        ]);
        return ChartPick(
          count: secs.length,
          describe: barSummary(
            counted(secs.length, 'workout'),
            dates.first,
            dates.last,
            secs,
            today,
          ),
          read: (i) =>
              '${Fmt.shortDate(dates[i], today)}, ${Fmt.minutes(secs[i])}',
          xAt: xAt,
          builder: (context, pick) => CustomPaint(
            size: Size(box.maxWidth, 160 + band),
            painter: _BarPainter(
              p: p,
              scaler: scaler,
              band: band,
              mins: mins,
              step: step,
              hi: hi,
              left: left,
              labels: labels,
              averageSec: averageSec,
              pick: pick,
              readout: pick == null ? null : readout(pick),
            ),
          ),
        );
      },
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.p,
    required this.scaler,
    required this.band,
    required this.mins,
    required this.step,
    required this.hi,
    required this.left,
    required this.labels,
    required this.averageSec,
    required this.pick,
    required this.readout,
  });

  final Palette p;
  final TextScaler scaler;
  final double band;
  final List<double> mins;
  final double step;
  final double hi;
  final double left;
  final ({List<String> ticks, List<String> ends}) labels;
  final int? averageSec;
  final int? pick;
  final ReadoutText? readout;

  @override
  void paint(Canvas canvas, Size size) {
    final top = band + 8;
    final bottom = size.height - 24;
    double y(double v) => bottom - (bottom - top) * v / hi;
    final grid = Paint()
      ..color = p.separator
      ..strokeWidth = 1;
    for (final (i, t) in labels.ticks.indexed) {
      final g = toFloat(step * i);
      canvas.drawLine(Offset(left, y(g)), Offset(size.width, y(g)), grid);
      drawLabel(canvas, scaler, t, Offset(0, y(g)), p.fg2, alignY: 0.5);
    }
    final slot = (size.width - left) / mins.length;
    final barW = math.min(slot * 0.62, 24.0);
    for (final (i, m) in mins.indexed) {
      final x = left + slot * i + (slot - barW) / 2;
      final h = math.max(bottom - y(m), 2.0);
      final c = p.accent;
      final dim = pick != null && pick != i;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, bottom - h, barW, h),
          const Radius.circular(Radii.xs),
        ),
        Paint()..color = dim ? withAlpha(c, 0.35) : c,
      );
    }
    if (averageSec case final avg?) {
      drawDashed(canvas, p.fg, p.bg, y(avg / 60), left, size.width);
    }
    drawLabel(
      canvas,
      scaler,
      labels.ends.first,
      Offset(left, bottom + 6),
      p.fg2,
    );
    if (labels.ends case [_, final last]) {
      drawLabel(
        canvas,
        scaler,
        last,
        Offset(size.width, bottom + 6),
        p.fg2,
        alignX: 1,
      );
    }
    if (pick case final i?) {
      drawCallout(canvas, size, scaler, p, left + slot * (i + 0.5), readout!);
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) => true;
}
