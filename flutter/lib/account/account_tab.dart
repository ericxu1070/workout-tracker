import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/standing.dart';
import '../log/time.dart';
import '../social/social_screen.dart' show wrapping;
import '../social/social_text.dart';
import '../strength_ui/strength_screen.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'gym_pass.dart';
import 'gym_pass_ui.dart';

/// One friend on the Account tab, with the lifts you both logged ([list]),
/// null until their read lands.
typedef FriendCompare = ({String id, String name, List<Matchup>? list});

/// The Account tab: the account and its backup ([account], the rows of
/// Settings, Account), the lifts' percentiles among lifters like you, which
/// need no account, the way to Strength, and each friend's score against
/// you, whose row opens their page.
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
    required this.friends,
    required this.onFriend,
    required this.onCompare,
    this.pass,
    required this.onPass,
    required this.onEditPass,
    required this.onPhotos,
  });

  final List<Widget> account;
  final AppState state;
  final bool female;
  final int? birthYear;
  final Day today;
  final VoidCallback onLogWeight;
  final ValueChanged<String> onLift;
  final VoidCallback onStrength;

  /// Null where this build has no Social; empty signed out or friendless.
  final List<FriendCompare>? friends;
  final ValueChanged<String> onFriend;

  /// Signs in, or opens Social to add friends.
  final VoidCallback onCompare;

  /// The gym pass, which [onPass] shows full screen; [onEditPass] adds or
  /// changes it.
  final GymPass? pass;
  final VoidCallback onPass;
  final VoidCallback onEditPass;
  final VoidCallback onPhotos;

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
          const GroupHeader('Gym pass'),
          if (pass case final p?)
            PassCard(p, onOpen: onPass, onEdit: onEditPass)
          else
            Group(
              children: [
                _Link(
                  'Add gym pass',
                  'Scan or type it, then show it at the desk',
                  onEditPass,
                  first: true,
                ),
              ],
            ),
          const SizedBox(height: Space.xxl),
          Group(
            children: [
              _Link(
                'Progress photos',
                'Kept private on this phone, compared side by side',
                onPhotos,
                first: true,
              ),
            ],
          ),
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
              if (friends?.isEmpty ?? false)
                _Link(
                  'Compare with friends',
                  'Add friends by code and compare your best sets',
                  onCompare,
                  first: false,
                ),
            ],
          ),
          if (friends case final fs? when fs.isNotEmpty) ...[
            const GroupHeader('Friends'),
            Group(
              children: [
                for (final (i, f) in fs.indexed)
                  _Link(
                    wrapping(f.name),
                    switch (f.list) {
                      null => '…',
                      [] => 'No lifts in common yet',
                      final l => '${score(l)} · ${leadSentence(l, f.name)}',
                    },
                    () => onFriend(f.id),
                    first: i == 0,
                    quiet: f.list == null,
                  ),
                _Link(
                  'Add a friend',
                  'Friends, requests and your friend code',
                  onCompare,
                  first: false,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(
    this.title,
    this.line,
    this.onTap, {
    required this.first,
    this.quiet = false,
  });

  final String title;
  final String line;
  final VoidCallback onTap;
  final bool first;
  final bool quiet;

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
              Txt(line, TextStyles.footnote, color: quiet ? p.fg3 : p.fg2),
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
