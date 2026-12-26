import 'package:flutter/widgets.dart';

import '../engine/activities.dart';
import '../log/body_weight.dart';
import '../log/app_state.dart';
import '../log/day_mix.dart';
import '../log/exact.dart';
import '../log/kotlin.dart';
import '../log/stats.dart';
import '../food/food_log.dart' show foodDay;
import '../log/time.dart';
import '../log/week.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../workout/format.dart';
import 'day_marker.dart';
import 'history_math.dart';

/// History's Week view: the Monday to Sunday week from [monday], each total
/// against the week before, or this week's against the same days of it.
class WeekView extends StatelessWidget {
  const WeekView({
    super.key,
    required this.state,
    required this.meals,
    required this.monday,
    required this.today,
    required this.onWeek,
    required this.onExercise,
    required this.onDay,
  });

  final AppState state;
  final List<Stamp> meals;
  final Day monday;
  final Day today;
  final ValueChanged<Day> onWeek;
  final ValueChanged<String> onExercise;
  final ValueChanged<Day> onDay;

  int _mealsIn(Day m, int days) => meals.where((t) {
    final d = foodDay(t);
    return !d.isBefore(m) && d.isBefore(m.plusDays(days));
  }).length;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final state = withOpenWorkout(this.state);
    final thisWeek = today.monday;
    final open = monday == thisWeek;
    final daysBefore = open ? today.dayOfWeek : 7;
    final w = state.week(monday, daysBefore: daysBefore);
    final firstMeal = meals
        .map(foodDay)
        .fold<Day?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    final first = [
      ?state.firstDay(),
      ?firstMeal,
    ].fold<Day?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    final mealCount = _mealsIn(monday, 7);
    final quickLogs = state.oneOffs.values
        .where((o) => o.startedAt.toLocalDate().monday == monday)
        .length;
    final head = Row(
      children: [
        MiniStep(
          Glyph.chevronLeft,
          'Week before',
          () => onWeek(monday.minusDays(7)),
          enabled: first != null && monday.isAfter(first.monday),
        ),
        Expanded(
          child: Txt(
            weekLabel(monday, today),
            TextStyles.headline,
            align: TextAlign.center,
          ),
        ),
        MiniStep(
          Glyph.chevronRight,
          'Week after',
          () => onWeek(monday.plusDays(7)),
          enabled: monday.isBefore(thisWeek),
        ),
      ],
    );
    if (w.days.isEmpty && w.bodyWeight == null && mealCount == 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Space.lg),
          head,
          const SizedBox(height: Space.xxl),
          EmptyState(
            'Nothing logged this week',
            action: monday.isBefore(thisWeek)
                ? PillButton('Go to this week', () => onWeek(thisWeek))
                : null,
          ),
        ],
      );
    }
    final totals = [
      (
        Kind.lift,
        w.gymSec,
        w.prevGymSec,
        [
          counted(w.workouts, 'workout'),
          if (quickLogs > 0) counted(quickLogs, 'quick log'),
        ].join(' · '),
      ),
      (
        Kind.cardio,
        w.cardioSec,
        w.prevCardioSec,
        counted(w.cardioSessions, 'session'),
      ),
      (
        Kind.stretch,
        w.stretchSec,
        w.prevStretchSec,
        counted(w.stretches, 'stretch', 'stretches'),
      ),
    ];
    final all = totals.fold(0, (s, t) => s + t.$2);
    final oneOffs = oneOffLines(state);
    final average = state.averageBodyWeight();
    Day last(Day m) => m.plusDays(6).isAfter(today) ? today : m.plusDays(6);
    final bw = w.bodyWeight == null ? null : average.inEffect(last(monday));
    final prevBw = w.prevBodyWeight == null
        ? null
        : average.inEffect(last(monday).minusDays(7));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.lg),
        head,
        const SizedBox(height: Space.lg),
        Group(
          children: [
            if (all > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.lg,
                  Space.lg,
                  Space.xs,
                ),
                child: SizedBox(
                  height: 8,
                  child: Row(
                    spacing: 2,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final t in totals)
                        if (t.$2 > 0)
                          Expanded(
                            flex: t.$2,
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                color: kindColor(p.kinds, t.$1),
                                shape: const StadiumBorder(),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            for (final (i, (kind, sec, before, n)) in totals.indexed)
              GroupRow(
                first: i == 0,
                children: [
                  _Dot(kindColor(p.kinds, kind)),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: Space.md),
                      child: BesideOrUnder(
                        lead: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Txt(kind.label, TextStyles.body),
                            Txt(n, TextStyles.footnote, color: p.fg2),
                          ],
                        ),
                        trail: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Txt(
                              Fmt.minutes(sec),
                              TextStyles.tabularOf(TextStyles.body),
                            ),
                            Txt(
                              vsWeekBefore(
                                minutesChange(sec, before),
                                open: open,
                              ),
                              TextStyles.tabularOf(TextStyles.footnote),
                              color: p.fg2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            Padding(
              padding: const EdgeInsets.all(Space.md),
              child: WeekdayRow(
                children: [
                  for (var i = 0; i < 7; i++)
                    Column(
                      children: [
                        Weekday(i + 1),
                        const SizedBox(height: Space.xs),
                        DayCell(
                          date: monday.plusDays(i),
                          today: today,
                          mix: w.days[monday.plusDays(i)],
                          oneOffs: oneOffs[monday.plusDays(i)],
                          onTap: w.days[monday.plusDays(i)] == null
                              ? null
                              : () => onDay(monday.plusDays(i)),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
        WeeklyVolume(state: state, date: monday),
        if (w.byActivity.isNotEmpty) ...[
          const GroupHeader('Cardio'),
          ActivityTotals(w.byActivity),
        ],
        if (w.lifts.isNotEmpty) ...[
          const GroupHeader('Lifts'),
          Group(
            children: [
              for (final (i, l) in w.lifts.indexed)
                _LiftRow(state, l, today, i == 0, () => onExercise(l.exercise)),
            ],
          ),
        ],
        if (bw != null || mealCount > 0) ...[
          const SizedBox(height: Space.xxl),
          Group(
            children: [
              if (bw != null)
                _ValueRow(
                  first: true,
                  label: 'Average body weight',
                  value: lbTenths(bw),
                  change: switch (prevBw) {
                    null => null,
                    final prev => vsWeekBefore(
                      '${signedTenths(exactMinus(bw, prev))} lb',
                      open: open,
                    ),
                  },
                ),
              if (mealCount > 0)
                _ValueRow(
                  first: bw == null,
                  label: 'Meals',
                  value: '$mealCount',
                  change: vsWeekBefore(
                    signedInt(
                      mealCount - _mealsIn(monday.minusDays(7), daysBefore),
                    ),
                    open: open,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// A week's best as its row says it: "370 × 1"; a hold's seconds, "57 s";
/// a bodyweight move's reps, "20 reps", with what it added, "+10 × 8".
String _top(SessionBest b) {
  final reps = repsDrawn(b.reps);
  final alone = b.hold || b.left != null
      ? reps
      : b.topReps == 1
      ? '1 rep'
      : '$reps reps';
  return switch (b.added) {
    null when b.topWeight == 0 => alone,
    null => '${b.topWeight} × $reps',
    0 => alone,
    final a => '${a > 0 ? '+' : '−'}${a.abs()} × $reps',
  };
}

/// [now] against [prev]: a hold by its seconds, a bodyweight move by what
/// it added or else its reps, a move done with no weight by its reps, and
/// any other by its estimated 1RM, so a change in body weight alone never
/// reads as a change in strength.
String _change(SessionBest now, SessionBest prev) {
  final more = now.topReps - prev.topReps;
  final reps = (more, more.abs() == 1 ? ' rep' : ' reps');
  final (d, unit) = switch (now.added) {
    _ when now.hold => (more, ' s'),
    final a? when a != (prev.added ?? 0) => (a - (prev.added ?? 0), ' lb'),
    _? => reps,
    null when now.topWeight == 0 && prev.topWeight == 0 => reps,
    null => (now.e1rm - prev.e1rm, ' lb est. 1RM'),
  };
  return '${signedInt(i32(d))}$unit';
}

class _LiftRow extends StatelessWidget {
  const _LiftRow(this.state, this.l, this.today, this.first, this.onTap);

  final AppState state;
  final LiftChange l;
  final Day today;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final slot = l.tier.cyclic ? '' : '${l.tier.label} ';
    final prev = l.prev;
    final change = prev != null
        ? _change(l.now, prev)
        : l.first
        ? 'First time'
        : null;
    return GroupRow(
      first: first,
      onTap: onTap,
      children: [
        Expanded(
          child: BesideOrUnder(
            lead: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(
                  '${state.name(l.exercise)} · $slot${l.stage.replaceAll('x', '×')}',
                  TextStyles.body,
                ),
                Txt(
                  _top(l.now) +
                      (prev == null
                          ? ''
                          : ' vs ${_top(prev)}, ${Fmt.shortDate(prev.at.date, today)}'),
                  TextStyles.tabularOf(TextStyles.footnote),
                  color: p.fg2,
                ),
              ],
            ),
            trail: change == null
                ? const SizedBox.shrink()
                : Txt(
                    change,
                    TextStyles.tabularOf(TextStyles.subhead),
                    color: p.fg2,
                  ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: Space.xs),
          child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
        ),
      ],
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.first,
    required this.label,
    required this.value,
    this.change,
  });

  final bool first;
  final String label;
  final String value;
  final String? change;

  @override
  Widget build(BuildContext context) => GroupRow(
    first: first,
    children: [
      Expanded(
        child: BesideOrUnder(
          lead: Txt(label, TextStyles.body),
          trail: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Txt(value, TextStyles.tabularOf(TextStyles.body)),
              if (change case final c?)
                Txt(
                  c,
                  TextStyles.tabularOf(TextStyles.footnote),
                  color: RepsilonTheme.of(context).fg2,
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// 6.2 mi, 1,500 yd, 5,000 m in the activity's own unit; null when it has
/// none or no distance was given.
String? _distance(String activity, int? meters) {
  final unit = Activities.of(activity)?.unit;
  if (unit == null || meters == null) return null;
  final v = meters / unit.meters;
  return unit == DistanceUnit.mi
      ? '${javaFixed(v, 1)} mi'
      : '${thousands(mathRound(v))} ${unit.label}';
}

/// A week's cardio per activity: sessions, distance, and time.
class ActivityTotals extends StatelessWidget {
  const ActivityTotals(this.totals, {super.key});

  final List<ActivityTotal> totals;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Group(
      children: [
        for (final (i, a) in totals.indexed)
          GroupRow(
            first: i == 0,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt(a.name, TextStyles.body),
                    Txt(
                      [
                        counted(a.sessions, 'session'),
                        ?_distance(a.activity, a.distanceM),
                      ].join(' · '),
                      TextStyles.footnote,
                      color: p.fg2,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: Space.sm),
                child: Txt(
                  Fmt.minutes(a.sec),
                  TextStyles.tabularOf(TextStyles.subhead),
                  color: p.fg2,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Sets per muscle group in the week of [date] against each group's target
/// ("8 of 10"), on one shared scale with a 2 dp tick at the target; groups
/// at 0 are left out, and nothing shows at all 0.
class WeeklyVolume extends StatelessWidget {
  const WeeklyVolume({super.key, required this.state, required this.date});

  final AppState state;
  final Day date;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final counts = weeklyMuscleGroupSets(state, date);
    final groups = [
      for (final g in MuscleGroup.values)
        if (counts[g]! > 0) g,
    ];
    if (groups.isEmpty) return const SizedBox.shrink();
    final bars = volumeBars({for (final g in groups) g: counts[g]!});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupHeader('Sets by muscle group'),
        Group(
          children: [
            for (final (i, g) in groups.indexed)
              GroupRow(
                first: i == 0,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.xs),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          BesideOrUnder(
                            lead: Txt(g.label, TextStyles.body),
                            trail: Txt(
                              '${half(counts[g]!)} of ${g.targetSets}',
                              TextStyles.tabularOf(TextStyles.subhead),
                              color: p.fg2,
                            ),
                          ),
                          const SizedBox(height: Space.xs),
                          SizedBox(
                            height: 6,
                            child: CustomPaint(
                              painter: _VolumeBar(
                                bars[g]!.$1,
                                bars[g]!.$2,
                                p.separator,
                                p.fg2,
                                p.fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _VolumeBar extends CustomPainter {
  _VolumeBar(this.frac, this.tick, this.track, this.fill, this.mark);

  final double frac;
  final double tick;
  final Color track;
  final Color fill;
  final Color mark;

  @override
  void paint(Canvas canvas, Size size) {
    const r = Radius.circular(Radii.xs);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, r),
        Paint()..color = track,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width * frac, size.height),
          r,
        ),
        Paint()..color = fill,
      )
      ..drawRect(
        Rect.fromLTWH(
          (size.width * tick - 2).clamp(0, double.infinity),
          0,
          2,
          size.height,
        ),
        Paint()..color = mark,
      );
  }

  @override
  bool shouldRepaint(_VolumeBar old) =>
      old.frac != frac || old.tick != tick || old.fill != fill;
}
