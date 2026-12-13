import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../log/time.dart';
import '../ui/format.dart';
import '../ui/muscle_map.dart';
import '../ui/theme.dart';
import 'year_activity.dart';

const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

TextPainter _label(String text, TextStyle style, TextScaler scaler) =>
    TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();

/// Home's year chart: a column for each of the last [yearWeeks] weeks, a
/// cell for each day filled by its [sets] in steps of the accent, today
/// ringed and days ahead blank. The year fits the width while a cell keeps
/// [Sizes.yearCell] and the height of a day's label; otherwise it scrolls
/// sideways, opening on this week.
class YearChart extends StatelessWidget {
  const YearChart(this.sets, this.today, {super.key});

  final Map<Day, int> sets;
  final Day today;

  @override
  Widget build(BuildContext context) {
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
    final start = yearStart(today);
    final trained = sets.entries
        .where((e) => e.value > 0 && !e.key.isBefore(start))
        .where((e) => !e.key.isAfter(today))
        .length;
    return Semantics(
      label: 'Past year: ${plural(trained, 'day')} with a workout',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final least = math.max(Sizes.yearCell, font) + Sizes.yearGap;
          final fit = (box.maxWidth - lead) / yearWeeks;
          final pitch = math.max(fit, least);
          final top = font + Space.xs;
          final height = top + 7 * pitch - Sizes.yearGap;
          final grid = CustomPaint(
            size: Size(yearWeeks * pitch - Sizes.yearGap, height),
            painter: _Grid(sets, today, pitch, top, style, scaler, p),
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CustomPaint(
                size: Size(lead, height),
                painter: _Days(pitch, top, style, scaler),
              ),
              Expanded(
                child: fit >= least
                    ? Align(alignment: Alignment.centerLeft, child: grid)
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        reverse: true,
                        child: grid,
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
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
    this.sets,
    this.today,
    this.pitch,
    this.top,
    this.style,
    this.scaler,
    this.p,
  );

  final Map<Day, int> sets;
  final Day today;
  final double pitch;
  final double top;
  final TextStyle style;
  final TextScaler scaler;
  final Palette p;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = pitch - Sizes.yearGap;
    final corner = Radius.circular(cell * 0.22);
    for (var c = 0; c < yearWeeks; c++) {
      for (var r = 0; r < 7; r++) {
        final d = yearDay(today, c, r);
        if (d.isAfter(today)) continue;
        final step = yearStep(sets[d] ?? 0);
        final box = RRect.fromRectAndRadius(
          Rect.fromLTWH(c * pitch, top + r * pitch, cell, cell),
          corner,
        );
        canvas.drawRRect(
          box,
          Paint()..color = step == 0 ? p.fill : muscleFill(p, step / 4),
        );
        if (d == today) {
          canvas.drawRRect(
            box.deflate(Sizes.focusRing / 2),
            Paint()
              ..color = p.fg
              ..style = PaintingStyle.stroke
              ..strokeWidth = Sizes.focusRing,
          );
        }
      }
    }
    for (final (c, m) in monthLabels(today)) {
      final t = _label(monthAbbr[m - 1], style, scaler);
      t.paint(
        canvas,
        Offset(math.max(0, math.min(c * pitch, size.width - t.width)), 0),
      );
      t.dispose();
    }
  }

  @override
  bool shouldRepaint(_Grid old) =>
      old.today != today ||
      old.pitch != pitch ||
      old.top != top ||
      old.style != style ||
      old.scaler != scaler ||
      old.p != p ||
      !mapEquals(old.sets, sets);
}
