import 'package:flutter/widgets.dart';

import '../engine/norms.dart';
import '../log/app_state.dart';
import '../log/standing.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'rated.dart';
import 'standing_curve.dart';

class _NoBodyWeight extends StatelessWidget {
  const _NoBodyWeight(this.onLogWeight);

  final VoidCallback onLogWeight;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Txt('No body weight yet', TextStyles.headline),
      Padding(
        padding: const EdgeInsets.only(top: Space.xs),
        child: Txt(
          'Log your body weight to see percentiles.',
          TextStyles.subhead,
          color: RepsilonTheme.of(context).fg2,
        ),
      ),
      const SizedBox(height: Space.lg),
      PillButton('Log weight', onLogWeight, glyph: Glyph.plus),
    ],
  );
}

/// The Percentile view of a competition lift's page, as `LiftStanding` in
/// `ui/Standing.kt`.
class LiftStanding extends StatelessWidget {
  const LiftStanding({
    super.key,
    required this.lift,
    required this.rated,
    required this.peer,
    required this.onLogWeight,
    required this.onStrength,
  });

  final NormLift lift;
  final Rated rated;
  final Peer? peer;
  final VoidCallback onLogWeight;
  final VoidCallback onStrength;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final peer = this.peer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.lg),
        if (peer == null)
          _NoBodyWeight(onLogWeight)
        else ...[
          StandingBlock(standing(lift, rated.lb, peer), rated.what),
          const SizedBox(height: Space.lg),
          Group(
            children: [
              GroupRow(
                first: true,
                onTap: onStrength,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt('Strength', TextStyles.headline),
                        Txt(
                          peer.age == null
                              ? 'Set your birth year, and see all three lifts'
                              : 'All three lifts and your total',
                          TextStyles.footnote,
                          color: p.fg2,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: Space.xs),
                    child: GlyphIcon(
                      Glyph.chevronRight,
                      color: p.fg3,
                      size: Sizes.icon,
                    ),
                  ),
                ],
              ),
            ],
          ),
          GroupFooter(normsSource()),
        ],
      ],
    );
  }
}

/// The total's standing, each lift's, and who the lifter is compared as,
/// as `StrengthScreen` in `ui/Standing.kt`.
class StrengthScreen extends StatelessWidget {
  const StrengthScreen({
    super.key,
    required this.state,
    required this.female,
    required this.birthYear,
    required this.today,
    required this.onBack,
    required this.onBirthYear,
    required this.onOpen,
    required this.onLogWeight,
  });

  final AppState state;
  final bool female;
  final int? birthYear;
  final Day today;
  final VoidCallback onBack;
  final ValueChanged<int?> onBirthYear;
  final ValueChanged<String> onOpen;
  final VoidCallback onLogWeight;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final peer = state.peer(female, birthYear, today);
    return PageFrame(
      children: [
        NavRow(onBack: onBack),
        Semantics(header: true, child: Txt('Strength', TextStyles.largeTitle)),
        const SizedBox(height: Space.lg),
        ...standingRows(
          context,
          state: state,
          peer: peer,
          onOpen: onOpen,
          onLogWeight: onLogWeight,
        ),
        const GroupHeader('Compared as'),
        Group(
          children: [
            GroupRow(
              first: true,
              children: [
                Expanded(child: Txt('Gender', TextStyles.body)),
                Txt(female ? 'Female' : 'Male', TextStyles.body, color: p.fg2),
              ],
            ),
            GroupRow(
              first: false,
              children: [
                Expanded(child: Txt('Body weight', TextStyles.body)),
                Txt(
                  peer == null
                      ? 'None'
                      : '${javaFixed(peer.bodyKg / Norms.kgPerLb, 1)} lb',
                  TextStyles.tabularOf(TextStyles.body),
                  color: p.fg2,
                ),
              ],
            ),
            ...birthYearRows(
              birthYear: birthYear,
              today: today,
              first: false,
              onBirthYear: onBirthYear,
              accent: p.accent,
            ),
          ],
        ),
        const GroupFooter(
          'Gender is under Settings, Appearance. Body weight is your latest 7-day average. Height is not used: no meet records it.',
        ),
        GroupFooter(normsSource()),
      ],
    );
  }
}

/// The total's standing over each rated lift's, or Log weight while there is
/// no body weight, as Strength and the Account tab show them.
List<Widget> standingRows(
  BuildContext context, {
  required AppState state,
  required Peer? peer,
  required ValueChanged<String> onOpen,
  required VoidCallback onLogWeight,
}) {
  final p = RepsilonTheme.of(context);
  final rated = ratedLifts(state);
  final lifts = {for (final e in rated.entries) e.key: e.value.lb};
  final total = peer == null ? null : overall(lifts, peer);
  return [
    if (peer == null)
      _NoBodyWeight(onLogWeight)
    else ...[
      if (total != null)
        StandingBlock(total, 'Total ${total.lb} lb')
      else ...[
        Txt('No total yet', TextStyles.headline),
        Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Txt(
            'Log ${[for (final l in NormLift.lifts)
              if (!lifts.containsKey(l)) l.label.toLowerCase()].join(' and ')} to rank your total',
            TextStyles.subhead,
            color: p.fg2,
          ),
        ),
      ],
      const GroupHeader('Lifts'),
      Group(
        children: [
          for (final (i, lift) in NormLift.lifts.indexed)
            GroupRow(
              first: i == 0,
              onTap: lifts.containsKey(lift) ? () => onOpen(lift.id) : null,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(lift.label, TextStyles.headline),
                      Txt(
                        rated[lift]?.what ?? 'Not logged yet',
                        TextStyles.footnote,
                        color: p.fg2,
                      ),
                    ],
                  ),
                ),
                if (lifts[lift] case final lb?) ...[
                  Padding(
                    padding: const EdgeInsets.only(left: Space.sm),
                    child: Txt(
                      ordinal(standing(lift, lb, peer).rank),
                      TextStyles.tabularOf(TextStyles.subhead),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: Space.xs),
                    child: GlyphIcon(
                      Glyph.chevronRight,
                      color: p.fg3,
                      size: Sizes.icon,
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    ],
  ];
}

/// The birth year between steppers, 13 to 90 years before [today], and a
/// row that clears it once set.
List<Widget> birthYearRows({
  required int? birthYear,
  required Day today,
  required bool first,
  required ValueChanged<int?> onBirthYear,
  required Color accent,
}) {
  final year = birthYear ?? today.year - 30;
  return [
    GroupRow(
      first: first,
      children: [
        Expanded(
          child: BesideOrUnder(
            lead: Txt('Birth year', TextStyles.body),
            trail: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MiniStep(
                  Glyph.minus,
                  'Earlier birth year',
                  () => onBirthYear(birthYear == null ? year : year - 1),
                  enabled: year > today.year - 90,
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 80),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                    child: Txt(
                      birthYear?.toString() ?? 'Not set',
                      TextStyles.tabularOf(TextStyles.body),
                      align: TextAlign.center,
                    ),
                  ),
                ),
                MiniStep(
                  Glyph.plus,
                  'Later birth year',
                  () => onBirthYear(birthYear == null ? year : year + 1),
                  enabled: year < today.year - 13,
                ),
              ],
            ),
          ),
        ),
      ],
    ),
    if (birthYear != null)
      GroupRow(
        first: false,
        onTap: () => onBirthYear(null),
        children: [Txt('Clear birth year', TextStyles.body, color: accent)],
      ),
  ];
}
