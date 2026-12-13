import 'package:flutter/widgets.dart';

import '../history/charts.dart';
import '../history/deletes.dart';
import '../history/history_math.dart';
import '../log/app_state.dart';
import '../log/body_weight.dart';
import '../log/commands.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../water/water_screen.dart';
import 'weigh_in.dart';

/// Body weight: the 7-day average and its change, each day's weight and the
/// average on one chart, then every weigh-in, newest first; a row opens its
/// edit and swipes away.
class BodyWeightScreen extends StatefulWidget {
  const BodyWeightScreen({
    super.key,
    required this.state,
    required this.now,
    required this.apply,
    required this.onBack,
  });

  final AppState state;
  final Stamp Function() now;
  final Apply apply;
  final VoidCallback onBack;

  @override
  State<BodyWeightScreen> createState() => _BodyWeightScreenState();
}

class _BodyWeightScreenState extends State<BodyWeightScreen>
    with Deletes<BodyWeightScreen>, WeighIns<BodyWeightScreen> {
  @override
  AppState get deleteState => widget.state;

  @override
  Apply get deleteApply => widget.apply;

  @override
  Stamp Function() get weighInNow => widget.now;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final state = widget.state;
    final today = widget.now().date;
    final entries = state.weighIns();
    final daily = state.dailyBodyWeight();
    final avg = sevenDayAverage(daily);
    final dayAt = <Day, Stamp>{};
    for (final w in entries) {
      dayAt.putIfAbsent(w.at.date, () => w.at);
    }
    final children = <Widget>[
      NavRow(onBack: widget.onBack),
      Semantics(header: true, child: Txt('Body weight', TextStyles.largeTitle)),
    ];
    if (entries.isEmpty) {
      children.addAll(const [
        SizedBox(height: Space.lg),
        EmptyState(
          'No weigh-ins yet',
          'Log your first weigh-in to see your trend.',
        ),
      ]);
    } else {
      final firstDay = avg.keys.first;
      final first = avg[firstDay]!;
      final last = avg.values.last;
      final delta = last - first;
      final since = Fmt.shortDate(dayAt[firstDay]!.date);
      children.addAll([
        const SizedBox(height: Space.lg),
        Txt(lbTenths(last), TextStyles.title1),
        Txt(
          '7-day average${switch (delta) {
            _ when avg.keys.length == 1 => '',
            >= 0.05 => ', up ${tenths(delta)} lb since $since',
            <= -0.05 => ', down ${tenths(-delta)} lb since $since',
            _ => ', same as $since',
          }}',
          TextStyles.subhead,
          color: p.fg2,
        ),
        const SizedBox(height: Space.md),
        LineChart(
          series: [
            ([for (final d in daily.keys) Pt(dayAt[d]!, daily[d]!)], p.fg2),
            ([for (final d in avg.keys) Pt(dayAt[d]!, avg[d]!)], p.accent),
          ],
          names: const ['Day', 'Avg'],
          title: 'Body weight',
          minSpan: 6,
          value: tenths,
          widths: const [1.5, 2.5],
        ),
        const GroupHeader('Weigh-ins'),
        Group(
          children: [
            for (final (i, w) in entries.reversed.indexed)
              SwipeToDelete(
                key: ValueKey('weighIn/${w.id}'),
                label: 'Delete',
                confirming: switch (deleting) {
                  WeighInDeletion(:final id) => id == w.id,
                  _ => false,
                },
                onDelete: () => askDelete(WeighInDeletion(w.id)),
                child: GroupRow(
                  first: i == 0,
                  onTap: () => openWeighIn(w),
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Txt(
                            Fmt.weighInTime(w.at, today),
                            TextStyles.body,
                            maxLines: 1,
                          ),
                          if (dayAt[w.at.date] != w.at)
                            Txt(
                              'Later that day, not counted',
                              TextStyles.footnote,
                              color: p.fg2,
                              maxLines: 1,
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: Space.sm,
                      ),
                      child: Txt(
                        lbTenths(w.lb),
                        TextStyles.tabularOf(TextStyles.body),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: Space.xs,
                      ),
                      child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ]);
    }
    return Stack(
      children: [
        Positioned.fill(
          child: PageFrame(
            bottom: BottomBar(
              children: [
                Expanded(
                  child: PillButton(
                    'Log weight',
                    openWeighIn,
                    primary: true,
                    glyph: Glyph.plus,
                  ),
                ),
              ],
            ),
            children: children,
          ),
        ),
        weighInLayer(context),
        ...deleteLayers(context, bottom: 72),
      ],
    );
  }
}
