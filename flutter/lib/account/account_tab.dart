import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/standing.dart';
import '../log/time.dart';
import '../strength_ui/strength_screen.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// The Account tab: the account and its backup ([account], the rows of
/// Settings, Account), the lifts' percentiles among lifters like you, which
/// need no account, and the way to Strength and to Social, where a friend's
/// page compares your best sets.
class AccountTab extends StatelessWidget {
  const AccountTab({
    super.key,
    required this.account,
    required this.state,
    required this.female,
    required this.birthYear,
    required this.today,
    required this.onLogWeight,
    required this.onLift,
    required this.onStrength,
    this.onSocial,
  });

  final List<Widget> account;
  final AppState state;
  final bool female;
  final int? birthYear;
  final Day today;
  final VoidCallback onLogWeight;
  final ValueChanged<String> onLift;
  final VoidCallback onStrength;
  final VoidCallback? onSocial;

  @override
  Widget build(BuildContext context) {
    final peer = state.peer(female, birthYear, today);
    return ColoredBox(
      color: RepsilonTheme.of(context).bg,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          MediaQuery.paddingOf(context).top,
          Space.lg,
          TabFrame.space(context) + Space.xxl,
        ),
        children: [
          const SizedBox(height: Sizes.row),
          Semantics(header: true, child: Txt('Account', TextStyles.largeTitle)),
          ...account,
          const GroupHeader('Strength'),
          ...standingRows(
            context,
            state: state,
            peer: peer,
            onOpen: onLift,
            onLogWeight: onLogWeight,
          ),
          const SizedBox(height: Space.xxl),
          Group(
            children: [
              _Link(
                'Strength',
                peer?.age == null
                    ? 'Who you are compared with, and your birth year'
                    : 'Who you are compared with',
                onStrength,
                first: true,
              ),
              if (onSocial case final social?)
                _Link(
                  'Social',
                  'Add friends by code and compare your best sets',
                  social,
                  first: false,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.title, this.line, this.onTap, {required this.first});

  final String title;
  final String line;
  final VoidCallback onTap;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(title, TextStyles.headline),
              Txt(line, TextStyles.footnote, color: p.fg2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: Space.xs),
          child: GlyphIcon(Glyph.chevronRight, color: p.fg3, size: Sizes.icon),
        ),
      ],
    );
  }
}
