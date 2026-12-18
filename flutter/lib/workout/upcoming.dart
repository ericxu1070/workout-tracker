import 'package:flutter/widgets.dart';

import '../engine/plates.dart';
import '../engine/programs.dart';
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
/// after the one shown, and its likely day.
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
    final then = Commands.upcoming(state, 2).last.$1.title;
    final when = likelyDays(state, today, 2).last;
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
                  Txt('Upcoming', TextStyles.headline, maxLines: 1),
                  Txt(
                    'Then $then · ${dayText(when, today)}',
                    TextStyles.footnote,
                    color: p.fg2,
                    maxLines: 2,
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
        Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: SizedBox(
            height: Sizes.row - Space.xs,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: IconButton(Glyph.chevronLeft, 'Back', onBack),
            ),
          ),
        ),
        Semantics(header: true, child: Txt('Upcoming', TextStyles.largeTitle)),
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
                        Row(
                          children: [
                            Expanded(
                              child: Txt(ex.name, TextStyles.body, maxLines: 1),
                            ),
                            const SizedBox(width: Space.sm),
                            Txt(ex.scheme.display, body, color: p.fg2),
                            const SizedBox(width: Space.md),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 64),
                              child: Txt(
                                ex.weight == null
                                    ? 'No weight yet'
                                    : lb(ex.weight!),
                                body,
                                color: ex.weight == null ? p.fg2 : p.fg,
                                align: TextAlign.end,
                              ),
                            ),
                          ],
                        ),
                        if (state.strengthSuggestion(ex, model) case final w?
                            when state.shouldSuggest(ex, w))
                          Padding(
                            padding: const EdgeInsets.only(top: Space.xs),
                            child: Suggestion(w, () => onUseSuggestion(ex, w)),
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
                                  case final w?)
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
