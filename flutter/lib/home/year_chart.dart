import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../log/time.dart';
import '../ui/format.dart';
import '../log/day_mix.dart';
import '../ui/components.dart';
import '../ui/theme.dart';
import 'home_screen.dart' show stripScale;
import 'year_activity.dart';

const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

TextPainter _label(String text, TextStyle style, TextScaler scaler) =>
    TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();

/// Home's year chart: a column for each of the last [yearWeeks] weeks, a
/// cell for each day shaded by the minutes of the [YearView] chosen on a
/// segmented control, today ringed and days ahead blank, over a Less to More
/// key. The year fits the width while a cell keeps [Sizes.yearCell] and the
/// height of a day's label; otherwise it scrolls sideways, opening on this
/// week, under month labels that stay whole.
class YearChart extends StatefulWidget {
  const YearChart(
    this.seconds,
    this.today, {
    super.key,
    this.initial = YearView.lifting,
    this.onView,
  });

  final Map<Day, Map<Kind, int>> seconds;
  final Day today;
  final YearView initial;

  /// Told each view chosen, so the app can keep it across restarts.
  final ValueChanged<YearView>? onView;

  @override
  State<YearChart> createState() => _YearChartState();
}

class _YearChartState extends State<YearChart> {
  final _scroll = ScrollController();
  late var _view = widget.initial;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.lg,
    children: [
      Segmented([for (final v in YearView.values) v.label], _view.index, (i) {
        setState(() => _view = YearView.values[i]);
        widget.onView?.call(_view);
      }, said: [for (final v in YearView.values) v.said]),
      MediaQuery.withClampedTextScaling(
        maxScaleFactor: stripScale,
        child: Builder(builder: _chart),
      ),
    ],
  );

  Widget _chart(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final style = TextStyles.caption.copyWith(height: 1, color: p.fg2);
    final font = scaler.scale(style.fontSize!);
    final lead =
        _weekdays
            .map((d) {
              final t = _label(d, style, scaler);
              final w = t.width;
              t.dispose();
              return w;
            })
            .reduce(math.max) +
        Space.sm;
    final today = widget.today;
    final start = yearStart(today);
    final view = _view;
    final minutes = {
      for (final MapEntry(key: d, value: s) in widget.seconds.entries)
        if (!d.isBefore(start) && !d.isAfter(today))
          if (view.minutes(s) case final m when m > 0) d: m,
    };
    final shades = [
      p.fill,
      ...switch (view) {
        YearView.lifting => p.year.lift,
        YearView.stretching => p.year.stretch,
        YearView.cardio => p.year.cardio,
        YearView.all => p.year.all,
      },
    ];
    return Semantics(
      container: true,
      label: 'Past year: ${plural(minutes.length, 'day')} with ${view.what}',
      child: LayoutBuilder(
        builder: (context, box) {
          final least = math.max(Sizes.yearCell, font) + Sizes.yearGap;
          final fit = (box.maxWidth - lead) / yearWeeks;
          final pitch = math.max(fit, least);
          final top = font + Space.xs;
          final rows = 7 * pitch - Sizes.yearGap;
          final width = yearWeeks * pitch - Sizes.yearGap;
          final grid = CustomPaint(
            size: Size(width, rows),
            painter: _Grid(minutes, view, shades, today, pitch, p.fg),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.md,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CustomPaint(
                    size: Size(lead, top + rows),
                    painter: _Days(pitch, top, style, scaler),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CustomPaint(
                          size: Size.fromHeight(top),
                          painter: MonthLabels(
                            today,
                            pitch,
                            width,
                            style,
                            scaler,
                            fit >= least ? null : _scroll,
                          ),
                        ),
                        if (fit >= least)
                          Align(alignment: Alignment.centerLeft, child: grid)
                        else
                          SingleChildScrollView(
                            controller: _scroll,
                            scrollDirection: Axis.horizontal,
                            reverse: true,
                            child: grid,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              Semantics(
                container: true,
                label:
                    'Less to More: under ${plural(yearMinutes.first, 'minute')} '
                    'to ${plural(yearMinutes.last, 'minute')} or more',
                excludeSemantics: true,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: Space.xs,
                  children: [
                    Txt('Less', style),
                    CustomPaint(
                      size: Size(
                        shades.length * pitch - Sizes.yearGap,
                        pitch - Sizes.yearGap,
                      ),
                      painter: YearKey(shades, pitch),
                    ),
                    Txt('More', style),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A year chart cell [cell] wide at [at].
RRect _cell(Offset at, double cell) => RRect.fromRectAndRadius(
  at & Size.square(cell),
  Radius.circular(cell * 0.22),
);

/// The year chart's key: a cell of each of [shades], emptiest first.
class YearKey extends CustomPainter {
  YearKey(this.shades, this.pitch);

  final List<Color> shades;
  final double pitch;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, c) in shades.indexed) {
      canvas.drawRRect(
        _cell(Offset(i * pitch, 0), pitch - Sizes.yearGap),
        Paint()..color = c,
      );
    }
  }

  @override
  bool shouldRepaint(YearKey old) =>
      old.pitch != pitch || !listEquals(old.shades, shades);
}

/// The year chart's month labels over the part of the grid in view: each
/// over its first column, held inside the view while its month shows, and
/// dropped where it would meet its neighbour away from its own column.
class MonthLabels extends CustomPainter {
  MonthLabels(
    this.today,
    this.pitch,
    this.gridWidth,
    this.style,
    this.scaler,
    this.scroll,
  ) : super(repaint: scroll);

  final Day today;
  final double pitch;
  final double gridWidth;
  final TextStyle style;
  final TextScaler scaler;
  final ScrollController? scroll;

  /// Where the grid's left edge is, in grid units, at the left of the view.
  double shown(double view) {
    final s = scroll;
    if (s == null || !s.hasClients || !s.position.hasContentDimensions) {
      return math.max(0, gridWidth - view);
    }
    return s.position.maxScrollExtent - s.position.pixels;
  }

  /// Each drawn label's text, left edge and width in the view [size].
  List<({String text, double x, double width})> place(Size size) {
    final view = math.min(size.width, gridWidth);
    final left = shown(view);
    final anchors = monthLabels(today);
    final out = <({String text, double x, double width, bool moved})>[];
    for (final (i, (c, m)) in anchors.indexed) {
      final from = c * pitch;
      final to = i + 1 < anchors.length ? anchors[i + 1].$1 * pitch : gridWidth;
      if (to <= left || from >= left + view) continue;
      final t = _label(monthAbbr[m - 1], style, scaler);
      final w = t.width;
      t.dispose();
      final x = math.max(0.0, math.min(from - left, view - w));
      final label = (
        text: monthAbbr[m - 1],
        x: x,
        width: w,
        moved: x != from - left,
      );
      if (out.isNotEmpty && out.last.x + out.last.width + Space.sm > x) {
        if (out.last.moved || !label.moved) {
          out.removeLast();
        } else {
          continue;
        }
      }
      out.add(label);
    }
    return [for (final l in out) (text: l.text, x: l.x, width: l.width)];
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final l in place(size)) {
      final t = _label(l.text, style, scaler);
      t.paint(canvas, Offset(l.x, 0));
      t.dispose();
    }
  }

  @override
  bool shouldRepaint(MonthLabels old) =>
      old.today != today ||
      old.pitch != pitch ||
      old.gridWidth != gridWidth ||
      old.style != style ||
      old.scaler != scaler ||
      old.scroll != scroll;
}

class _Days extends CustomPainter {
  _Days(this.pitch, this.top, this.style, this.scaler);

  final double pitch;
  final double top;
  final TextStyle style;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = pitch - Sizes.yearGap;
    for (final (r, d) in _weekdays.indexed) {
      final t = _label(d, style, scaler);
      t.paint(canvas, Offset(0, top + r * pitch + (cell - t.height) / 2));
      t.dispose();
    }
  }

  @override
  bool shouldRepaint(_Days old) =>
      old.pitch != pitch ||
      old.top != top ||
      old.style != style ||
      old.scaler != scaler;
}

class _Grid extends CustomPainter {
  _Grid(
    this.minutes,
    this.view,
    this.shades,
    this.today,
    this.pitch,
    this.ring,
  );

  final Map<Day, int> minutes;
  final YearView view;
  final List<Color> shades;
  final Day today;
  final double pitch;
  final Color ring;

  Iterable<(Day, Offset)> get _days sync* {
    for (var c = 0; c < yearWeeks; c++) {
      for (var r = 0; r < 7; r++) {
        final d = yearDay(today, c, r);
        if (!d.isAfter(today)) yield (d, Offset(c * pitch, r * pitch));
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cell = pitch - Sizes.yearGap;
    for (final (d, at) in _days) {
      final box = _cell(at, cell);
      canvas.drawRRect(box, Paint()..color = shades[yearStep(minutes[d] ?? 0)]);
      if (d == today) {
        canvas.drawRRect(
          box.deflate(Sizes.focusRing / 2),
          Paint()
            ..color = ring
            ..style = PaintingStyle.stroke
            ..strokeWidth = Sizes.focusRing,
        );
      }
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (final (d, at) in _days)
          CustomPainterSemantics(
            rect: at & Size.square(pitch - Sizes.yearGap),
            properties: SemanticsProperties(
              label:
                  '${weekdayNames[d.dayOfWeek - 1]} ${d.day} '
                  '${monthNames[d.month - 1]}${d == today ? ', today' : ''}, '
                  '${switch (minutes[d]) {
                    final m? => '${plural(m, 'minute')} of ${view.noun}',
                    null => 'no ${view.noun}',
                  }}',
              textDirection: TextDirection.ltr,
            ),
          ),
      ];

  @override
  bool shouldRepaint(_Grid old) =>
      old.today != today ||
      old.pitch != pitch ||
      old.ring != ring ||
      !listEquals(old.shades, shades) ||
      !mapEquals(old.minutes, minutes);

  @override
  bool shouldRebuildSemantics(_Grid old) =>
      old.view != view || shouldRepaint(old);
}
