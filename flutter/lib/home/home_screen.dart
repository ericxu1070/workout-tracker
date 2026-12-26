import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../history/history_math.dart' show tenths;
import '../log/app_state.dart';
import '../log/body_weight.dart';
import '../log/muscles.dart';
import '../log/stats.dart';
import '../log/streak.dart';
import '../food/food_log.dart' show foodDay;
import '../log/time.dart';
import '../log/week.dart';
import '../stretch/stretch_coach.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../ui/format.dart';
import '../workout/pickers.dart' show OnQuickLog;
import '../workout/upcoming.dart' show UpcomingRow, WorkoutLength;
import 'muscles_card.dart';
import 'week_numbers.dart';
import 'year_activity.dart';
import 'year_chart.dart';

/// The largest text scale the week strip grows to: seven days must share
/// one row at 320 dp, and each day says its name and state to a screen reader.
const stripScale = 1.3;

/// The Home tab: today's date and streak, the next workout, this week's
/// training, the past year's minutes of each activity, the muscles, today's tracking, and Stretching and Cardio. It
/// reads only [state] and the values passed in; every tap goes to a callback.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.state,
    required this.now,
    required this.waterGoalMl,
    required this.female,
    required this.onStart,
    required this.onWeighIn,
    required this.onWater,
    required this.onMeals,
    required this.onStretching,
    required this.onCardio,
    required this.onSettings,
    required this.onQuickLog,
    required this.onExercise,
    required this.coach,
    this.meals = const [],
    List<Stamp>? lastMeals,
    this.muscleView = MuscleView.sets,
    this.yearView = YearView.lifting,
    this.onYearView,
    this.profile,
    this.setup,
    this.firstMonth,
    this.onUpcoming,
  }) : lastMeals = lastMeals ?? meals ?? const [];

  final AppState state;
  final Stamp now;
  final int waterGoalMl;
  final bool female;

  /// Opens the workout page; true from Start workout, which starts the next
  /// workout as the page opens.
  final ValueChanged<bool> onStart;
  final VoidCallback onWeighIn;
  final VoidCallback onWater;
  final VoidCallback onMeals;
  final VoidCallback onStretching;
  final VoidCallback onCardio;
  final VoidCallback onSettings;
  final OnQuickLog onQuickLog;
  final ValueChanged<String> onExercise;
  final StretchCoach Function() coach;

  /// The meal photos' times; while they are null the streak and the meal
  /// count show nothing, and keep the room [lastMeals] would take.
  final List<Stamp>? meals;
  final List<Stamp> lastMeals;
  final MuscleView muscleView;
  final YearView yearView;
  final ValueChanged<YearView>? onYearView;

  /// The "Finish your profile" card under today's workout, while it shows.
  final Widget? profile;

  /// The "Finish setup" card for a setup left part way, while it shows.
  final Widget? setup;

  /// The "First 30 days" card after the setup, while it shows.
  final Widget? firstMonth;

  /// Opens Upcoming, from its row under today's workout once the program
  /// has started.
  final VoidCallback? onUpcoming;

  @override
  Widget build(BuildContext context) {
    final today = now.toLocalDate();
    final numbers = state.weekNumbers(today);
    final week = state.week(today.monday);
    return Stack(
      children: [
        SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            MediaQuery.paddingOf(context).top + Space.sm,
            Space.lg,
            TabFrame.space(context) + Space.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                today,
                streak(state, meals ?? lastMeals, today),
                onSettings,
                {'meal': onMeals, 'water': onWater, 'weigh-in': onWeighIn},
                known: meals != null,
              ),
              const SizedBox(height: Space.xxl),
              _TodayCard(state, today, onStart),
              if (onUpcoming case final open? when state.started) ...[
                const SizedBox(height: Space.md),
                UpcomingRow(state: state, today: today, onOpen: open),
              ],
              ?setup,
              ?firstMonth,
              ?profile,
              const GroupHeader('This week'),
              _Card(
                children: [
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: stripScale,
                    child: _WeekStrip(today, numbers.days),
                  ),
                  const Hairline(),
                  _Numbers(numbers, state.workoutsAWeek),
                ],
              ),
              const GroupHeader('Past year'),
              RepaintBoundary(
                child: _Card(
                  children: [
                    YearChart(
                      state.dailySeconds(now),
                      today,
                      initial: yearView,
                      onView: onYearView,
                    ),
                  ],
                ),
              ),
              const GroupHeader('Muscles'),
              RepaintBoundary(
                child: MusclesCard(
                  state: state,
                  now: now,
                  female: female,
                  onQuickLog: onQuickLog,
                  onExercise: onExercise,
                  coach: coach,
                  initial: muscleView,
                ),
              ),
              const GroupHeader('Today'),
              _Tracking(
                state,
                today,
                meals ?? lastMeals,
                waterGoalMl,
                onWeighIn,
                onWater,
                onMeals,
                known: meals != null,
              ),
              const SizedBox(height: Space.xxl),
              _Activity(
                Glyph.stretch,
                'Stretching',
                week.stretchSec,
                'No stretching yet this week',
                onStretching,
              ),
              const SizedBox(height: Space.md),
              _Activity(
                Glyph.cardio,
                'Cardio',
                week.cardioSec,
                'No cardio yet this week',
                onCardio,
              ),
            ],
          ),
        ),
        const StatusEdge(),
      ],
    );
  }
}

/// A rounded card holding [children], padded and spaced.
class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Group(
    children: [
      Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.lg,
          children: children,
        ),
      ),
    ],
  );
}

class _Header extends StatelessWidget {
  const _Header(
    this.today,
    this.streak,
    this.onSettings,
    this.log, {
    required this.known,
  });

  final Day today;
  final Streak streak;
  final VoidCallback onSettings;

  /// Opens where each of [DayNeeds.missing] is logged.
  final Map<String, VoidCallback> log;
  final bool known;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final date = '${monthNames[today.month - 1]} ${today.day}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Txt(
                weekdayNames[today.dayOfWeek - 1],
                TextStyles.subhead,
                color: p.fg2,
              ),
            ),
            IconButton(Glyph.settings, 'Settings', onSettings, tint: p.fg2),
          ],
        ),
        LayoutBuilder(
          builder: (context, box) => BesideOrUnder(
            lead: Semantics(
              header: true,
              child: Txt(
                date,
                fitWords(context, date, TextStyles.largeTitle, box.maxWidth),
              ),
            ),
            trail: _Known(known, _StreakChip(streak, log)),
          ),
        ),
      ],
    );
  }
}

/// The streak; a tap opens a sheet of what today still needs, each opening
/// where it is logged.
class _StreakChip extends StatefulWidget {
  const _StreakChip(this.streak, this.log);

  final Streak streak;
  final Map<String, VoidCallback> log;

  @override
  State<_StreakChip> createState() => _StreakChipState();
}

class _StreakChipState extends State<_StreakChip> {
  static const _names = {
    'meal': ('Meal', Glyph.utensils),
    'water': ('Water', Glyph.droplet),
    'weigh-in': ('Weigh-in', Glyph.weight),
  };

  var _open = false;

  void _close() => setState(() => _open = false);

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final streak = widget.streak;
    final missing = streak.today.missing;
    final alive = streak.days > 0;
    final count = switch (streak) {
      Streak(days: > 0) => '${streak.days} day streak',
      Streak(ended: final n?) => 'Streak ended at ${plural(n, 'day')}',
      _ => 'No streak yet',
    };
    return Stack(
      children: [
        Pressable(
          onTap: () => setState(() => _open = true),
          fill: p.fill,
          pressedFill: p.fillPressed,
          label: missing.isEmpty
              ? '$count. Today counts.'
              : '$count. Needs ${missing.join(', ')}.',
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.md,
                vertical: Space.xs,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Space.xs,
                children: [
                  GlyphIcon(
                    Glyph.flame,
                    color: alive ? p.accent : p.fg3,
                    size: Sizes.smallGlyph,
                  ),
                  Flexible(
                    child: Txt(
                      count,
                      TextStyles.weighted(TextStyles.footnote, 600),
                      color: alive ? p.fg : p.fg2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Sheet(
            visible: _open,
            onDismiss: _close,
            children: [
              SheetTitle(
                missing.isEmpty ? 'Today counts' : 'Today still needs',
              ),
              if (missing.isEmpty)
                Txt(count, TextStyles.body, color: p.fg2)
              else
                Group(
                  children: [
                    for (final m in missing)
                      GroupRow(
                        first: m == missing.first,
                        glyph: _names[m]!.$2,
                        onTap: () {
                          _close();
                          widget.log[m]!();
                        },
                        children: [
                          Expanded(
                            child: FitTxt(_names[m]!.$1, TextStyles.body),
                          ),
                          GlyphIcon(
                            Glyph.chevronRight,
                            color: p.fg3,
                            size: Sizes.chevron,
                          ),
                        ],
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard(this.state, this.today, this.onStart);

  final AppState state;
  final Day today;
  final ValueChanged<bool> onStart;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final active = state.active;
    final done = state.workoutsOn(today);
    final Widget body;
    if (active != null) {
      body = Column(
        key: const ValueKey('active'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.xs,
        children: [
          Txt('Workout in progress', TextStyles.footnote, color: p.fg2),
          Txt(active.day.title, TextStyles.title3),
          const SizedBox(height: Space.md),
          PillButton('Resume workout', () => onStart(false), primary: true),
        ],
      );
    } else if (done.isNotEmpty) {
      final sets = done.fold(
        0,
        (n, s) => n + s.sets.fold(0, (m, x) => m + (x.done ? x.sets ?? 1 : 0)),
      );
      final quick = state.records
          .where((s) => s.quick && s.startedAt.toLocalDate() == today)
          .length;
      body = Column(
        key: const ValueKey('done'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.xs,
        children: [
          Txt('Done for today', TextStyles.title3),
          Txt(
            [
              done.length == 1
                  ? done.single.title
                  : plural(done.length, 'workout'),
              plural(sets, 'set'),
              if (quick > 0) plural(quick, 'quick${nb}log'),
            ].join(' · '),
            TextStyles.subhead,
            color: p.fg2,
          ),
          const SizedBox(height: Space.md),
          PillButton('Train again', () => onStart(false)),
        ],
      );
    } else {
      final day = state.nextDay;
      final exercises = state.exercisesOf(day);
      final muscles = <Muscle>{
        for (final e in exercises) ...?state.builtins.targets(e.id)?.primary,
      };
      body = Column(
        key: const ValueKey('next'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.xs,
        children: [
          Txt('Next workout', TextStyles.footnote, color: p.fg2),
          Txt(day.title, TextStyles.title3),
          WorkoutLength(state, state.program, day),
          Txt(exercises.map((e) => e.name).join(', '), TextStyles.body),
          if (muscles.isNotEmpty)
            Txt(
              muscles.map((m) => m.label).join(', '),
              TextStyles.subhead,
              color: p.fg2,
            ),
          const SizedBox(height: Space.md),
          PillButton('Start workout', () => onStart(true), primary: true),
        ],
      );
    }
    return Group(
      children: [
        Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: SwapFade(child: body),
        ),
      ],
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip(this.today, this.trained);

  final Day today;
  final Set<Day> trained;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final monday = today.monday;
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final cell = box.maxWidth / 7;
        final dot = math.min(
          cell,
          math.max(Sizes.tapTarget - Space.sm, scaler.scale(18) + Space.sm),
        );
        return Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: () {
                  final d = monday.plusDays(i);
                  final on = trained.contains(d);
                  final isToday = d == today;
                  return Semantics(
                    label:
                        '${weekdayNames[i]}${isToday ? ', today' : ''}, '
                        '${on
                            ? 'trained'
                            : d.isAfter(today)
                            ? 'ahead'
                            : 'not trained'}',
                    excludeSemantics: true,
                    child: Column(
                      spacing: Space.xs,
                      children: [
                        Txt(
                          weekdayNames[i][0],
                          TextStyles.caption,
                          color: isToday ? p.fg : p.fg2,
                        ),
                        Container(
                          width: dot,
                          height: dot,
                          padding: EdgeInsets.all(
                            isToday ? Sizes.focusRing : 0,
                          ),
                          decoration: ShapeDecoration(
                            shape: CircleBorder(
                              side: isToday
                                  ? BorderSide(
                                      color: p.accent,
                                      width: Sizes.focusRing,
                                    )
                                  : BorderSide.none,
                            ),
                          ),
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: on ? p.trained : Shades.clear,
                              shape: const CircleBorder(),
                            ),
                            child: FractionallySizedBox(
                              widthFactor: 0.85,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Txt(
                                  '${d.day}',
                                  TextStyles.tabularOf(TextStyles.footnote),
                                  color: on
                                      ? p.onTrained
                                      : d.isAfter(today)
                                      ? p.fg3
                                      : p.fg,
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }(),
              ),
          ],
        );
      },
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers(this.n, this.daysPerWeek);

  final WeekNumbers n;
  final int daysPerWeek;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    if (n.sets == 0) {
      return const EmptyState('No workouts yet this week');
    }
    final stats = [
      ('Sets', thousands(n.sets)),
      ('Volume', '${thousands(n.volume.round())}${nb}lb'),
      ('PRs', thousands(n.records)),
      ('Days trained', '${n.days.length} of$nb$daysPerWeek'),
    ];
    final value = TextStyles.tabularOf(TextStyles.title3);
    return LayoutBuilder(
      builder: (context, box) {
        final half = (box.maxWidth - Space.lg) / 2;
        final scaler = MediaQuery.textScalerOf(context);
        bool fits(String text, TextStyle style) =>
            (TextPainter(
              text: TextSpan(text: text, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: 1,
            )..layout()).width <=
            half;
        final grid = stats.every(
          (s) => fits(s.$1, TextStyles.footnote) && fits(s.$2, value),
        );
        Widget stat((String, String) s) => Semantics(
          label: '${s.$1}: ${s.$2}',
          excludeSemantics: true,
          child: grid
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt(s.$2, value),
                    Txt(s.$1, TextStyles.footnote, color: p.fg2),
                  ],
                )
              : BesideOrUnder(
                  lead: Padding(
                    padding: const EdgeInsetsDirectional.only(end: Space.md),
                    child: Txt(s.$1, TextStyles.body),
                  ),
                  trail: Txt(s.$2, TextStyles.tabularOf(TextStyles.body)),
                ),
        );
        if (!grid) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.sm,
            children: [for (final s in stats) stat(s)],
          );
        }
        return Column(
          spacing: Space.lg,
          children: [
            for (var i = 0; i < stats.length; i += 2)
              Row(
                spacing: Space.lg,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: stat(stats[i])),
                  Expanded(child: stat(stats[i + 1])),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// [child], or only the room it takes while it is not [known].
class _Known extends StatelessWidget {
  const _Known(this.known, this.child);

  final bool known;
  final Widget child;

  @override
  Widget build(BuildContext context) => Visibility(
    visible: known,
    maintainState: true,
    maintainAnimation: true,
    maintainSize: true,
    child: child,
  );
}

class _Tracking extends StatelessWidget {
  const _Tracking(
    this.state,
    this.today,
    this.meals,
    this.waterGoalMl,
    this.onWeighIn,
    this.onWater,
    this.onMeals, {
    required this.known,
  });

  final AppState state;
  final Day today;
  final List<Stamp> meals;
  final bool known;
  final int waterGoalMl;
  final VoidCallback onWeighIn;
  final VoidCallback onWater;
  final VoidCallback onMeals;

  @override
  Widget build(BuildContext context) {
    final weight = state.dailyBodyWeight()[today];
    final ml = state.water.values
        .where((w) => Stamp.tryParse(w.at)?.toLocalDate() == today)
        .fold(0, (n, w) => n + w.ml);
    final eaten = {
      ...meals,
      for (final (at, _) in scans(state.foodEstimates.values)) at,
    }.where((m) => foodDay(m) == today).length;
    return Group(
      children: [
        _Row(
          true,
          Glyph.weight,
          'Weigh-in',
          weight == null ? 'No weigh-in yet' : '${tenths(weight)}${nb}lb',
          onWeighIn,
        ),
        _Row(
          false,
          Glyph.droplet,
          'Water',
          ml == 0
              ? 'No water yet'
              : '${thousands(ml)} of ${thousands(waterGoalMl)}${nb}ml',
          onWater,
        ),
        _Row(
          false,
          Glyph.utensils,
          'Meals',
          eaten == 0 ? 'No meals yet' : plural(eaten, 'meal'),
          onMeals,
          known: known,
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(
    this.first,
    this.glyph,
    this.label,
    this.value,
    this.onTap, {
    this.known = true,
  });

  final bool first;
  final Glyph glyph;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool known;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      glyph: glyph,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => BesideOrUnder(
              lead: Padding(
                padding: const EdgeInsetsDirectional.only(end: Space.md),
                child: Txt(
                  label,
                  fitWords(
                    context,
                    label,
                    TextStyles.body,
                    box.maxWidth - Space.md,
                  ),
                ),
              ),
              trail: _Known(
                known,
                Txt(value, TextStyles.tabularOf(TextStyles.body), color: p.fg2),
              ),
            ),
          ),
        ),
        const SizedBox(width: Space.xs),
        GlyphIcon(Glyph.chevronRight, color: p.fg3, size: Sizes.chevron),
      ],
    );
  }
}

/// A card for Stretching or Cardio: its name and this week's minutes.
class _Activity extends StatelessWidget {
  const _Activity(this.glyph, this.title, this.sec, this.none, this.onTap);

  final Glyph glyph;
  final String title;
  final int sec;
  final String none;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Group(
      children: [
        GroupRow(
          first: true,
          onTap: onTap,
          glyph: glyph,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Txt(title, TextStyles.headline),
                  Txt(
                    sec == 0 ? none : '${Fmt.minutes(sec)} this week',
                    TextStyles.subhead,
                    color: p.fg2,
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.xs),
            GlyphIcon(Glyph.chevronRight, color: p.fg3, size: Sizes.chevron),
          ],
        ),
      ],
    );
  }
}
