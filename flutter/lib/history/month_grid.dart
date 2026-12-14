import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/day_mix.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'day_marker.dart';
import 'history_math.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// A month of days, each day with training marked by what it held, then the
/// month's numbers. A day opens its workout, or its cardio when that is all
/// it held.
class MonthGrid extends StatefulWidget {
  const MonthGrid({
    super.key,
    required this.state,
    required this.today,
    required this.onOpen,
    required this.onCardio,
  });

  final AppState state;
  final Day today;
  final ValueChanged<String> onOpen;
  final ValueChanged<Cardio> onCardio;

  @override
  State<MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<MonthGrid> {
  late var _month = (widget.today.year, widget.today.month);

  void _shift(int by) {
    final i = _month.$1 * 12 + _month.$2 - 1 + by;
    setState(() => _month = (i ~/ 12, i % 12 + 1));
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final state = widget.state;
    final bouts = state.bouts();
    final mixes = dayMix(bouts);
    final oneOffs = oneOffLines(state);
    final sessionOn = <Day, SessionRecord>{};
    for (final s in [
      ...state.records.where((s) => s.quick),
      ...state.records.where((s) => !s.quick),
    ]) {
      sessionOn[s.startedAt.toLocalDate()] = s;
    }
    final cardioOn = {
      for (final c in state.cardio.values) c.startedAt.toLocalDate(): c,
    };
    final (year, month) = _month;
    final length = Day.lengthOfMonth(year, month);
    final lead = Day(year, month, 1).dayOfWeek - 1;
    final weeks = (lead + length + 6) ~/ 7;
    final stats = monthStats(bouts, _month, widget.today);
    Widget cell(int d) {
      final date = Day(year, month, d);
      final mix = mixes[date];
      final s = sessionOn[date];
      final c = cardioOn[date];
      return DayCell(
        date: date,
        today: widget.today,
        mix: mix,
        sized: true,
        oneOffs: oneOffs[date],
        onTap: mix == null
            ? null
            : s != null
            ? () => widget.onOpen(s.id)
            : c != null
            ? () => widget.onCardio(c)
            : null,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Group(
          children: [
            Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Txt(
                          '${_months[month - 1]} $year',
                          TextStyles.headline,
                        ),
                      ),
                      MiniStep(
                        Glyph.chevronLeft,
                        'Previous month',
                        () => _shift(-1),
                      ),
                      const SizedBox(width: Space.sm),
                      MiniStep(
                        Glyph.chevronRight,
                        'Next month',
                        () => _shift(1),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.md),
                  WeekdayRow(
                    children: [for (var i = 1; i <= 7; i++) Weekday(i)],
                  ),
                  const SizedBox(height: Space.xs),
                  for (var w = 0; w < weeks; w++)
                    WeekdayRow(
                      children: [
                        for (var col = 0; col < 7; col++)
                          switch (w * 7 + col - lead + 1) {
                            final d when d >= 1 && d <= length => cell(d),
                            _ => const SizedBox.shrink(),
                          },
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xxl),
        Group(
          children: [
            _StatRow(true, 'Sessions', '${stats.sessions}'),
            _StatRow(false, 'Per week', javaFixed(stats.perWeek, 1)),
          ],
        ),
        const GroupHeader('Average session'),
        Group(
          children: [
            for (final (i, (kind, sec)) in [
              (Kind.lift, stats.liftSec),
              (Kind.cardio, stats.cardioSec),
              (Kind.stretch, stats.stretchSec),
            ].indexed)
              GroupRow(
                first: i == 0,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: kindColor(p.kinds, kind),
                      shape: BoxShape.circle,
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: Space.md),
                      child: BesideOrUnder(
                        lead: Txt(kind.label, TextStyles.body),
                        trail: Txt(
                          sec != null
                              ? Fmt.minutes(sec)
                              : switch (kind) {
                                  Kind.lift => 'No workouts yet',
                                  Kind.cardio => 'No sessions yet',
                                  Kind.stretch => 'No stretches yet',
                                },
                          TextStyles.tabularOf(TextStyles.body),
                          color: p.fg2,
                        ),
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

class _StatRow extends StatelessWidget {
  const _StatRow(this.first, this.label, this.value);

  final bool first;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => GroupRow(
    first: first,
    children: [
      Expanded(
        child: BesideOrUnder(
          lead: Txt(label, TextStyles.body),
          trail: Txt(
            value,
            TextStyles.tabularOf(TextStyles.body),
            color: RepsilonTheme.of(context).fg2,
          ),
        ),
      ),
    ],
  );
}
