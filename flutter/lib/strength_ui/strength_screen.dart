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
          const EmptyState('No body weight yet')
        else ...[
          StandingBlock(standing(lift, rated.lb, peer), rated.what),
          const SizedBox(height: Space.lg),
          Group(
            children: [
              GroupRow(
                first: true,
                onTap: onStrength,
                children: [
                  Expanded(child: Txt('Strength', TextStyles.headline)),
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
        PageTitle('Strength', header: true),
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
  final untested = untestedLifts(state, rated);
  final unlogged = [
    for (final l in NormLift.lifts)
      if (!lifts.containsKey(l) && !untested.contains(l)) l.label.toLowerCase(),
  ];
  final total = peer == null ? null : overall(lifts, peer);
  final head = switch ((peer, total)) {
    (null, _) => const EmptyState('No body weight yet'),
    (_, final t?) => StandingBlock(t, 'Total ${t.lb} lb'),
    _ => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Txt('No total yet', TextStyles.headline),
        Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Txt(
            unlogged.isEmpty
                ? 'Mark a single as Max attempt (or RPE 10) to count it'
                : 'Log ${unlogged.join(' and ')} to rank your total',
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
                        rated[lift]?.what ??
                            (untested.contains(lift)
                                ? 'No tested max yet'
                                : 'Not logged yet'),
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

/// The birth year, 13 to 90 years before [today], and a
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

/// The birth year, saved as it stops turning or a typed one is done;
/// one outside [min] to [max] says so while it is typed, and leaving it puts
/// the saved year back.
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
  String? _text;

  bool get _fits => switch (int.tryParse(_text ?? '')) {
    final y? => y >= widget.min && y <= widget.max,
    null => (_text ?? '').isEmpty,
  };

  void _commit() {
    final text = _text;
    if (text == null) return;
    if (_fits && int.tryParse(text) != widget.birthYear) {
      widget.onBirthYear(int.tryParse(text));
    }
    setState(() => _text = null);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BesideOrUnder(
        lead: Txt('Birth year', TextStyles.body),
        trail: NumberField(
          _text ?? widget.birthYear?.toString() ?? '',
          (v) {
            final digits = v.replaceAll(RegExp('[^0-9]'), '');
            setState(
              () => _text = digits.length > 4 ? digits.substring(0, 4) : digits,
            );
          },
          label: 'Birth year',
          placeholder: 'Not set',
          wheel: WheelRange(widget.min, widget.max, near: widget.max - 17),
          onCommit: _commit,
        ),
      ),
      if (!_fits)
        Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Txt(
            'Enter a year from ${widget.min} to ${widget.max}.',
            TextStyles.footnote,
            color: RepsilonTheme.of(context).fg2,
          ),
        ),
    ],
  );
}
