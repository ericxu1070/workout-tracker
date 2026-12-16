import 'package:flutter/widgets.dart';

import '../engine/norms.dart';
import '../history/history_math.dart';
import '../log/app_state.dart';
import '../log/standing.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'rated.dart';
import 'standing_curve.dart';

class _NoBodyWeight extends StatelessWidget {
  const _NoBodyWeight();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Txt('No body weight yet', TextStyles.headline),
      Padding(
        padding: const EdgeInsets.only(top: Space.xs),
        child: Txt(
          'Log your body weight with the + in the tab bar to see percentiles.',
          TextStyles.subhead,
          color: RepsilonTheme.of(context).fg2,
        ),
      ),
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
    required this.onStrength,
  });

  final NormLift lift;
  final Rated rated;
  final Peer? peer;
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
          const _NoBodyWeight()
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
  });

  final AppState state;
  final bool female;
  final int? birthYear;
  final Day today;
  final VoidCallback onBack;
  final ValueChanged<int?> onBirthYear;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final peer = state.peer(female, birthYear, today);
    return PageFrame(
      children: [
        NavRow(onBack: onBack),
        Semantics(header: true, child: Txt('Strength', TextStyles.largeTitle)),
        const SizedBox(height: Space.lg),
        ...standingRows(context, state: state, peer: peer, onOpen: onOpen),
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
                  peer == null ? 'None' : '${tenths(peer.bodyLb)} lb',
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
          'Body weight is your 7-day average; height is not used. Change gender in Settings, Appearance.',
        ),
        GroupFooter(normsSource()),
      ],
    );
  }
}

/// The total's standing over each rated lift's, or where to log a body weight
/// while there is none, as Strength and the Account tab show them; the
/// Account tab sets the total in a card ([carded]).
List<Widget> standingRows(
  BuildContext context, {
  required AppState state,
  required Peer? peer,
  required ValueChanged<String> onOpen,
  bool carded = false,
}) {
  final p = RepsilonTheme.of(context);
  final rated = ratedLifts(state);
  final lifts = {for (final e in rated.entries) e.key: e.value.lb};
  final total = peer == null ? null : overall(lifts, peer);
  final head = switch ((peer, total)) {
    (null, _) => const _NoBodyWeight(),
    (_, final t?) => StandingBlock(t, 'Total ${t.lb} lb'),
    _ => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
    ),
  };
  return [
    if (carded)
      Group(
        children: [
          Padding(padding: const EdgeInsets.all(Space.lg), child: head),
        ],
      )
    else
      head,
    if (peer != null) ...[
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
}) => [
  GroupRow(
    first: first,
    children: [
      Expanded(
        child: BirthYear(
          birthYear: birthYear,
          min: today.year - 90,
          max: today.year - 13,
          onBirthYear: onBirthYear,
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

/// The birth year in a field between steppers that repeat while held. A
/// typed year saves once it lies in [min] to [max]; until then a plain
/// message says so, and leaving the field puts the saved year back.
class BirthYear extends StatefulWidget {
  const BirthYear({
    super.key,
    required this.birthYear,
    required this.min,
    required this.max,
    required this.onBirthYear,
  });

  final int? birthYear;
  final int min;
  final int max;
  final ValueChanged<int?> onBirthYear;

  @override
  State<BirthYear> createState() => _BirthYearState();
}

class _BirthYearState extends State<BirthYear> {
  late var _text = _saved;
  late var _year = widget.birthYear;

  String get _saved => widget.birthYear?.toString() ?? '';

  @override
  void didUpdateWidget(BirthYear old) {
    super.didUpdateWidget(old);
    if (old.birthYear != widget.birthYear) {
      _text = _saved;
      _year = widget.birthYear;
    }
  }

  void _step(int by) {
    final y = switch (_year) {
      null => widget.max - 17,
      final y => (y + by).clamp(widget.min, widget.max),
    };
    _year = y;
    widget.onBirthYear(y);
  }

  void _typed(String v) {
    final digits = v.replaceAll(RegExp('[^0-9]'), '');
    setState(() => _text = digits.length > 4 ? digits.substring(0, 4) : digits);
    if (int.tryParse(_text) case final y?
        when y >= widget.min && y <= widget.max) {
      widget.onBirthYear(y);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final year = _year ?? widget.max - 17;
    final bad = _text != _saved;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BesideOrUnder(
          lead: Txt('Birth year', TextStyles.body),
          trail: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.sm,
            children: [
              MiniStep(
                Glyph.minus,
                'Earlier birth year',
                () => _step(-1),
                enabled: year > widget.min,
                repeat: true,
              ),
              NumberField(
                _text,
                _typed,
                label: 'Birth year',
                placeholder: 'Not set',
                onCommit: () => setState(() => _text = _saved),
              ),
              MiniStep(
                Glyph.plus,
                'Later birth year',
                () => _step(1),
                enabled: year < widget.max,
                repeat: true,
              ),
            ],
          ),
        ),
        if (bad)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Txt(
              'Enter a year from ${widget.min} to ${widget.max}.',
              TextStyles.footnote,
              color: p.fg2,
            ),
          ),
      ],
    );
  }
}
