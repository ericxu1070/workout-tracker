import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/theme.dart';

/// Where [today] falls in the 30 days from [from], the day the setup ended:
/// its day (1 to 30), its week (1 to 4, the fourth holding days 22 to 30)
/// and the workouts done in that week; null outside the 30 days.
({int day, int week, int done})? firstMonth(
  AppState state,
  Day from,
  Day today,
) {
  final d = today.epochDay - from.epochDay;
  if (d < 0 || d >= 30) return null;
  final week = d ~/ 7 >= 3 ? 4 : d ~/ 7 + 1;
  final start = from.plusDays(7 * (week - 1));
  final end = week == 4 ? from.plusDays(30) : start.plusDays(7);
  final done = state.workouts.where((w) {
    final at = w.startedAt.date;
    return !at.isBefore(start) && at.isBefore(end);
  }).length;
  return (day: d + 1, week: week, done: done);
}

/// Home's "First 30 days" card: this week's workouts of the plan's
/// [perWeek], the day of the 30, and Not now ([onClose]).
class FirstMonthCard extends StatelessWidget {
  const FirstMonthCard(
    this.at, {
    super.key,
    required this.perWeek,
    required this.onClose,
  });

  final ({int day, int week, int done}) at;
  final int perWeek;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const GroupHeader('First 30 days'),
        Group(
          children: [
            GroupRow(
              first: true,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(
                        'Week ${at.week}: ${at.done} of $perWeek workouts',
                        TextStyles.body,
                      ),
                      Txt(
                        'Day ${at.day} of 30',
                        TextStyles.footnote,
                        color: p.fg2,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            GroupRow(
              first: false,
              onTap: onClose,
              children: [
                Expanded(
                  child: Txt('Not now', TextStyles.body, color: p.accent),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
