import 'package:flutter/widgets.dart';

import '../log/day_mix.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import 'history_math.dart';

/// [kind]'s mark in [kinds].
Color kindColor(KindColors kinds, Kind kind) => switch (kind) {
  Kind.lift => kinds.lift,
  Kind.cardio => kinds.cardio,
  Kind.stretch => kinds.stretch,
};

const _short = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _narrow = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
const _full = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

class _ShortWeekdays extends InheritedWidget {
  const _ShortWeekdays({required this.short, required super.child});

  final bool short;

  @override
  bool updateShouldNotify(_ShortWeekdays old) => old.short != short;
}

/// Seven day columns, Monday first, whose [Weekday] headers all take one
/// form: short names when the widest fits the narrowest column, else
/// letters, as at 320 dp with 200% text.
class WeekdayRow extends StatelessWidget {
  const WeekdayRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final widest = _short
          .map((d) => textWidth(context, d, TextStyles.caption))
          .reduce((a, b) => a > b ? a : b);
      return _ShortWeekdays(
        short: widest <= box.maxWidth / 7,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final c in children) Expanded(child: c)],
        ),
      );
    },
  );
}

/// Weekday [dayOfWeek]'s header in a [WeekdayRow]: Mon, Tue; or M, T, with
/// the full name spoken.
class Weekday extends StatelessWidget {
  const Weekday(this.dayOfWeek, {super.key});

  final int dayOfWeek;

  @override
  Widget build(BuildContext context) {
    final short =
        context.dependOnInheritedWidgetOfExactType<_ShortWeekdays>()?.short ??
        true;
    final text = Txt(
      (short ? _short : _narrow)[dayOfWeek - 1],
      TextStyles.caption,
      color: RepsilonTheme.of(context).fg2,
      maxLines: 1,
      align: TextAlign.center,
    );
    return SizedBox(
      width: double.infinity,
      child: short
          ? text
          : Semantics(
              label: _full[dayOfWeek - 1],
              excludeSemantics: true,
              child: text,
            ),
    );
  }
}

/// A calendar day, the same in Week and Month: a plain number, today's on a
/// foreground-filled circle, and under it one dot per kind the day held.
/// When [sized], as in Month, each dot is sized by its kind's minutes
/// ([dotSize]) on a row as tall as the largest. Opens the day when [onTap]
/// is given.
class DayCell extends StatelessWidget {
  const DayCell({
    super.key,
    required this.date,
    required this.today,
    required this.mix,
    this.onTap,
    this.sized = false,
    this.oneOffs,
  });

  final Day date;
  final Day today;
  final List<Segment>? mix;
  final VoidCallback? onTap;
  final bool sized;
  final String? oneOffs;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final isToday = date == today;
    final desc = [
      if (isToday) 'Today',
      if (mix case final m?)
        '${dayLabel(m, oneOffs)} on ${Fmt.shortDate(date, today)}',
    ].join(', ');
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: isToday
              ? BoxDecoration(color: p.fg, shape: BoxShape.circle)
              : null,
          child: Txt(
            '${date.day}',
            TextStyles.weighted(
              TextStyles.tabularOf(TextStyles.subhead),
              isToday ? 600 : 400,
            ),
            color: isToday
                ? p.bg
                : date.isAfter(today)
                ? p.fg2
                : p.fg,
            maxLines: 1,
          ),
        ),
        const SizedBox(height: Space.xs),
        SizedBox(
          height: sized ? dotSteps.last.$2 : 4,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.xs,
            children: [
              for (final g in mix ?? const <Segment>[])
                Container(
                  width: sized ? dotSize(g.sec) : 4,
                  height: sized ? dotSize(g.sec) : 4,
                  decoration: BoxDecoration(
                    color: kindColor(p.kinds, g.kind),
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    if (onTap case final tap?) {
      return Pressable(
        onTap: tap,
        label: desc,
        scale: Motion.smallPressScale,
        child: ExcludeSemantics(child: Center(child: body)),
      );
    }
    return Semantics(
      label: desc.isEmpty ? null : desc,
      excludeSemantics: desc.isNotEmpty,
      child: Center(child: body),
    );
  }
}
