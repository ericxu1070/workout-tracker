import 'package:flutter/widgets.dart';

import '../engine/plates.dart';
import '../engine/programs.dart';
import '../home/week_numbers.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/rhythm.dart';
import '../log/strength_state.dart';
import '../log/time.dart';
import '../onboarding/onboarding.dart' show workoutMinutes;
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'format.dart';
import 'parts.dart';

/// How long [day] of [program] takes: "Usually N min" in a tag
/// once the user's own sessions of it teach it ([usualMinutes]), else
/// "About N min", the setup's estimate ([workoutMinutes]).
class WorkoutLength extends StatelessWidget {
  const WorkoutLength(this.state, this.program, this.day, {super.key});

  final AppState state;
  final Program program;
  final ProgramDay day;

  @override
  Widget build(BuildContext context) {
    final usual = usualMinutes(state, program.id, day.id);
    if (usual != null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Tag('Usually ${Fmt.minutes(usual * 60)}'),
      );
    }
    return Txt(
      'About ${Fmt.minutes(workoutMinutes(state, program) * 60)}',
      TextStyles.subhead,
      color: RepsilonTheme.of(context).fg2,
    );
  }
}

/// The weekdays the user usually lifts on, "Usually Mon, Wed, Fri", in a
/// tag; nothing until [usualWeekdays] learns them.
class UsualDays extends StatelessWidget {
  const UsualDays(this.state, this.today, {super.key});

  final AppState state;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final days = usualWeekdays(state, today).toList()..sort();
    if (days.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Tag('Usually ${days.map(Fmt.weekday).join(', ')}'),
    );
  }
}

/// The way into [UpcomingScreen] under the day's exercises: the workout
/// after the one shown, which is the next one once today's is done, and its
/// likely day.
class UpcomingRow extends StatelessWidget {
  const UpcomingRow({
    super.key,
    required this.state,
    required this.today,
    required this.onOpen,
  });

  final AppState state;
  final Day today;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final shown = state.active == null && state.workoutsOn(today).isNotEmpty
        ? 0
        : 1;
    final then = Commands.upcoming(state, shown + 1).last.$1.title;
    final when = likelyDays(state, today, shown + 1).last;
    return Group(
      children: [
        GroupRow(
          first: true,
          onTap: onOpen,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FitTxt('Upcoming', TextStyles.headline),
                  Txt(
                    'Then $then · ${dayText(when, today)}',
                    TextStyles.footnote,
                    color: p.fg2,
                    maxLines: largeText(context) ? null : 2,
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.xs),
            GlyphIcon(Glyph.chevronRight, color: p.fg3),
          ],
        ),
      ],
    );
  }
}

/// The next workout in full with its likely day, then the ones after it a
/// row each: day, lead lift and weight, likely day.
class UpcomingScreen extends StatelessWidget {
  const UpcomingScreen({
    super.key,
    required this.state,
    required this.today,
    required this.plates,
    required this.onBack,
    required this.onUseSuggestion,
  });

  final AppState state;
  final Day today;
  final Plates plates;
  final VoidCallback onBack;
  final void Function(Exercise, int) onUseSuggestion;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final upcoming = Commands.upcoming(state, 8);
    final dates = likelyDays(state, today, upcoming.length);
    final (next, exercises) = upcoming.first;
    final model = state.strengthModel();
    final body = TextStyles.tabularOf(TextStyles.body);
    return WorkoutPage(
      children: [
        NavRow(onBack: onBack),
        PageTitle('Upcoming', header: true),
        const SizedBox(height: Space.xxl),
        Txt(next.title, TextStyles.title2),
        Txt(
          state.active != null ? 'In progress' : dayText(dates.first, today),
          TextStyles.subhead,
          color: p.fg2,
        ),
        const SizedBox(height: Space.xs),
        WorkoutLength(state, state.program, next),
        const SizedBox(height: Space.xs),
        UsualDays(state, today),
        const SizedBox(height: Space.md),
        Group(
          children: [
            for (final (i, ex) in exercises.map(plates.prescribe).indexed)
              GroupRow(
                first: i == 0,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        BesideOrUnder(
                          lead: Txt(ex.name, TextStyles.body),
                          trail: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(width: Space.sm),
                              Txt(ex.scheme.display, body, color: p.fg2),
                              const SizedBox(width: Space.md),
                              Flexible(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 64,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: Txt(
                                      ex.weight == null
                                          ? 'No weight yet'
                                          : targetText(ex.weight!),
                                      body,
                                      color: ex.weight == null ? p.fg2 : p.fg,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (state.strengthSuggestion(ex, model) case final w?
                            when state.shouldSuggest(ex, w))
                          Padding(
                            padding: const EdgeInsets.only(top: Space.xs),
                            child: Suggestion(
                              w,
                              () => onUseSuggestion(ex, w),
                              text: recentEasy,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
        const GroupHeader('After that'),
        Group(
          children: [
            for (final (i, (day, list)) in upcoming.skip(1).indexed)
              GroupRow(
                first: i == 0,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt(day.title, TextStyles.body, maxLines: 1),
                        if (list.isNotEmpty)
                          Txt(
                            [
                              list.first.name,
                              if (plates.prescribe(list.first).weight
                                  case final w? when w > 0)
                                lb(w),
                            ].join(' '),
                            TextStyles.tabularOf(TextStyles.footnote),
                            color: p.fg2,
                            maxLines: 1,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Txt(dayText(dates[i + 1], today), body, maxLines: 1),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
