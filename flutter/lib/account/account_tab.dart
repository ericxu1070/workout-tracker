import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../engine/norms.dart';
import '../log/app_state.dart';
import '../log/kotlin.dart' show maxWithOrNull;
import '../log/standing.dart';
import '../log/time.dart';
import '../platform/features.dart';
import '../social/social_screen.dart' show wrapping;
import '../strength_ui/rated.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'account_ui.dart';
import 'framing.dart';
import 'gym_pass.dart';
import 'gym_pass_ui.dart';
import 'social.dart';

/// One friend on the Account tab, with what they logged ([lifts]), null
/// until their read lands.
typedef FriendCompare = ({String id, String name, List<FriendLift>? lifts});

/// The Account tab, in the order it is used at the gym: the pass ready to
/// scan, the lifter card, and a way to the progress photos, which never
/// shows one. The picture at the top opens the account and its backup.
class AccountTab extends StatelessWidget {
  const AccountTab({
    super.key,
    required this.ui,
    this.signIn = const [],
    required this.onAccount,
    required this.state,
    required this.female,
    required this.birthYear,
    required this.today,
    required this.onLift,
    required this.onStrength,
    required this.friends,
    required this.onFriend,
    required this.onCompare,
    this.passes = const [],
    required this.lastPass,
    required this.onPassShown,
    required this.onPass,
    required this.onPasses,
    required this.onAddPass,
    this.photos = 0,
    this.hiddenPhotos = 0,
    required this.onPhotos,
  });

  /// Null where this build has no account.
  final AccountUi? ui;

  /// The rows that sign in, while signed out.
  final List<Widget> signIn;
  final VoidCallback onAccount;
  final AppState state;
  final bool female;
  final int? birthYear;
  final Day today;
  final ValueChanged<String> onLift;
  final VoidCallback onStrength;

  /// Null where this build has no Social; empty signed out or friendless.
  final List<FriendCompare>? friends;
  final ValueChanged<String> onFriend;

  /// Opens Social to add friends, signing in first.
  final VoidCallback onCompare;

  final List<GymPass> passes;

  /// The id of the pass shown last, which the page shows.
  final ValueListenable<String?> lastPass;
  final ValueChanged<String> onPassShown;

  /// Shows a pass full screen.
  final ValueChanged<GymPass> onPass;
  final VoidCallback onPasses;
  final VoidCallback onAddPass;

  /// How many progress photos there are, and how many more need access to
  /// Photos to show.
  final int photos;
  final int hiddenPhotos;
  final VoidCallback onPhotos;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: RepsilonTheme.of(context).bg,
    child: Stack(
      children: [
        ListView(
          padding: EdgeInsets.fromLTRB(
            Space.lg,
            MediaQuery.paddingOf(context).top + Space.xl,
            Space.lg,
            TabFrame.space(context) + Space.xxl,
          ),
          children: [
            ValueListenableBuilder(
              valueListenable: lastPass,
              builder: (context, id, _) => _pass(context, id),
            ),
            if (ui case final u? when u.signedIn && u.backup.problem) ...[
              const SizedBox(height: Space.lg),
              Group(
                children: [
                  _Link(
                    'Backup',
                    backupLine(u, started: state.started),
                    onAccount,
                    first: true,
                    problem: true,
                  ),
                ],
              ),
            ],
            const SizedBox(height: Space.xxl),
            LifterCard(
              signedIn: ui?.signedIn ?? false,
              state: state,
              peer: state.peer(female, birthYear, today),
              today: today,
              onLift: onLift,
              onStrength: onStrength,
              friends: friends,
              onFriend: onFriend,
              onCompare: onCompare,
            ),
            ...signIn,
            const SizedBox(height: Space.xxl),
            Group(
              children: [
                _Link(
                  'Progress photos',
                  photoCount(photos, hiddenPhotos),
                  onPhotos,
                  first: true,
                ),
              ],
            ),
          ],
        ),
        const StatusEdge(),
      ],
    ),
  );

  /// The title, the picture, and the passes on the one with [id].
  Widget _pass(BuildContext context, String? id) {
    final p = RepsilonTheme.of(context);
    final at = passPage(passes, id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: Space.md,
          children: [
            Expanded(
              child: Semantics(
                container: true,
                header: true,
                child: FitTxt(
                  passes.isEmpty ? 'Account' : passes[at].gym,
                  TextStyles.title1,
                ),
              ),
            ),
            if (ui case final u? when u.signedIn || hasGoogleSignIn)
              Pressable(
                onTap: onAccount,
                shape: const CircleBorder(),
                label: 'Account and backup',
                child: ExcludeSemantics(
                  child: _Avatar(u.signedIn ? u.name ?? u.email : null),
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.md),
        if (passes.isEmpty)
          Group(children: [AddRow('Add gym pass', onAddPass, first: true)])
        else ...[
          PassPager(
            passes,
            lastId: lastPass,
            onShown: onPassShown,
            onOpen: onPass,
          ),
          Row(
            children: [
              Expanded(
                child: passes.length > 1
                    ? Txt(
                        '${at + 1} of ${passes.length}',
                        TextStyles.tabularOf(TextStyles.footnote),
                        color: p.fg2,
                      )
                    : const SizedBox.shrink(),
              ),
              Pressable(
                onTap: onPasses,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Txt('Gym passes', TextStyles.subhead, color: p.accent),
                      GlyphIcon(
                        Glyph.chevronRight,
                        color: p.accent,
                        size: Sizes.icon,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// [name]'s initials, or an outlined person signed out.
class _Avatar extends StatelessWidget {
  const _Avatar(this.name);

  final String? name;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final words = (name ?? '').split(' ').where((w) => w.isNotEmpty);
    final initials = words.take(2).map((w) => w.characters.first).join();
    return Container(
      width: Sizes.avatar,
      height: Sizes.avatar,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: initials.isEmpty ? p.fill : p.fg,
      ),
      child: initials.isEmpty
          ? GlyphIcon(Glyph.user, color: p.fg2)
          : Txt(
              initials.toUpperCase(),
              TextStyles.weighted(TextStyles.subhead, 600),
              color: p.bg,
              fixed: true,
            ),
    );
  }
}

/// The user's total and how it changed, its percentile small under it, and
/// the three lifts, beside one friend's when there are friends.
class LifterCard extends StatefulWidget {
  const LifterCard({
    super.key,
    required this.signedIn,
    required this.state,
    required this.peer,
    required this.today,
    required this.onLift,
    required this.onStrength,
    required this.friends,
    required this.onFriend,
    required this.onCompare,
  });

  final bool signedIn;
  final AppState state;
  final Peer? peer;
  final Day today;
  final ValueChanged<String> onLift;
  final VoidCallback onStrength;
  final List<FriendCompare>? friends;
  final ValueChanged<String> onFriend;
  final VoidCallback onCompare;

  @override
  State<LifterCard> createState() => _LifterCardState();
}

/// [lift]'s number for a friend: the best estimated 1RM of the
/// [standingDays] days up to their last workout with it, as [rated] takes the
/// user's own, null when they never logged it.
int? friendNumber(NormLift lift, List<FriendLift> lifts) {
  final done = [
    for (final l in lifts)
      if (l.exercise == lift.id) l,
  ];
  final last = maxWithOrNull(
    done.map((l) => l.startedAt),
    (a, b) => a.compareTo(b),
  );
  if (last == null) return null;
  final from = last.minusDays(standingDays);
  return maxWithOrNull([
    for (final l in done)
      if (!l.startedAt.isBefore(from)) l.e1rm,
  ], (a, b) => a.compareTo(b));
}

/// "Up 20 lb since Oct 1".
String changeLine(int now, ({int lb, Day day}) then, Day today) {
  final since = 'since ${Fmt.shortDate(then.day, today)}';
  final by = now - then.lb;
  return switch (by) {
    0 => 'No change $since',
    > 0 => 'Up $by lb $since',
    _ => 'Down ${-by} lb $since',
  };
}

class _LifterCardState extends State<LifterCard> {
  String? _friend;

  static const _column = 72.0;

  /// Text too large for the numbers to stand in columns.
  bool get _big => MediaQuery.textScalerOf(context).scale(10) > 13;

  @override
  Widget build(BuildContext context) {
    final LifterCard(:state, :friends) = widget;
    final rated = ratedLifts(state);
    final untested = untestedLifts(state, rated);
    final friend =
        friends?.where((f) => f.id == _friend).firstOrNull ??
        friends?.firstOrNull;
    return Group(
      children: [
        _head(rated, untested),
        if (friend case final f?) _names(f),
        for (final (i, lift) in NormLift.lifts.indexed)
          _lift(
            lift,
            rated[lift]?.lb,
            untested,
            friend,
            first: i == 0 && friend != null,
          ),
        if (friend case final f?) ...[
          _Link(
            'All lifts with ${wrapping(_first(f.name))}',
            null,
            () => widget.onFriend(f.id),
            first: false,
          ),
          AddRow('Add a friend', widget.onCompare, first: false),
        ] else if (friends != null)
          _Link(
            'Compare with friends',
            widget.signedIn ? null : 'Sign in to see their lifts beside yours',
            widget.onCompare,
            glyph: Glyph.users,
            inset: Space.lg,
            first: false,
          ),
      ],
    );
  }

  Widget _head(Map<NormLift, Rated> rated, Set<NormLift> untested) {
    final p = RepsilonTheme.of(context);
    final LifterCard(:state, :peer, :today) = widget;
    final total = totalOf(rated);
    final then = total == null ? null : earlierTotal(state, today);
    final standing = peer == null
        ? null
        : overall({for (final e in rated.entries) e.key: e.value.lb}, peer);
    return GroupRow(
      first: true,
      onTap: widget.onStrength,
      padding: const EdgeInsets.all(Space.lg),
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (total == null) ...[
                Txt('No total yet', TextStyles.headline),
                const SizedBox(height: Space.xs),
                Txt(
                  totalNeeds(rated, untested),
                  TextStyles.subhead,
                  color: p.fg2,
                ),
              ] else ...[
                Txt('Total', TextStyles.subhead, color: p.fg2),
                Txt(
                  '${thousands(total)} lb',
                  TextStyles.tabularOf(TextStyles.largeTitle),
                ),
                if (then != null)
                  Txt(changeLine(total, then, today), TextStyles.headline),
                const SizedBox(height: Space.xs),
                Txt(
                  standing == null
                      ? 'No body weight yet'
                      : '${ordinal(standing.rank)} percentile, '
                            '${describe(standing.peer, nb)}',
                  TextStyles.footnote,
                  color: p.fg2,
                ),
              ],
            ],
          ),
        ),
        GlyphIcon(Glyph.chevronRight, color: p.fg3, size: Sizes.icon),
      ],
    );
  }

  /// Whose number each column holds, and the friend to compare with when
  /// there is a choice.
  Widget _names(FriendCompare friend) {
    final p = RepsilonTheme.of(context);
    final friends = widget.friends!;
    final pick = friends.length < 2
        ? null
        : Dropdown(
            label: 'Friend',
            text: wrapping(friend.name),
            options: [for (final f in friends) (f.id, wrapping(f.name))],
            selected: friend.id,
            onPick: (id) => setState(() => _friend = id),
          );
    return GroupRow(
      first: false,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.xs,
            children: [
              if (pick != null) Semantics(container: true, child: pick),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Txt(
                      'Best of the $standingDays days up to each lift\'s last workout',
                      TextStyles.footnote,
                      color: p.fg2,
                    ),
                  ),
                  if (!_big)
                    for (final who in ['You', _first(friend.name)])
                      ExcludeSemantics(
                        child: SizedBox(
                          width: _column,
                          child: Txt(
                            who,
                            TextStyles.footnote,
                            color: p.fg2,
                            align: TextAlign.end,
                            maxLines: 1,
                          ),
                        ),
                      ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _first(String name) => name.split(' ').first;

  Widget _lift(
    NormLift lift,
    int? lb,
    Set<NormLift> untested,
    FriendCompare? friend, {
    required bool first,
  }) {
    final p = RepsilonTheme.of(context);
    final theirs = switch (friend?.lifts) {
      null => '…',
      final l => switch (friendNumber(lift, l)) {
        null => 'None',
        final n => '$n lb',
      },
    };
    final mine = lb == null ? 'None' : '$lb lb';
    final number = TextStyles.tabularOf(TextStyles.headline);
    Widget cell(String s, String who, Color color) => SizedBox(
      width: _column,
      child: Semantics(
        label: '$who $s',
        excludeSemantics: true,
        child: Txt(s, number, color: color, align: TextAlign.end),
      ),
    );
    return GroupRow(
      first: first,
      onTap: lb == null ? null : () => widget.onLift(lift.id),
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(lift.label, TextStyles.body),
              if (lb == null)
                Txt(
                  noNumber(lift, untested),
                  TextStyles.footnote,
                  color: p.fg2,
                ),
              if (_big) ...[
                if (lb != null)
                  Txt(friend == null ? mine : 'You $mine', number),
                if (friend != null)
                  Txt(
                    '${wrapping(_first(friend.name))} $theirs',
                    number,
                    color: p.fg2,
                  ),
              ],
            ],
          ),
        ),
        if (!_big) ...[
          if (friend != null || lb != null)
            cell(mine, 'You', lb == null ? p.fg3 : p.fg),
          if (friend != null) cell(theirs, _first(friend.name), p.fg2),
        ],
      ],
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(
    this.title,
    this.line,
    this.onTap, {
    required this.first,
    this.problem = false,
    this.glyph,
    this.inset,
  });

  final String title;
  final String? line;
  final VoidCallback onTap;
  final bool first;
  final bool problem;
  final Glyph? glyph;
  final double? inset;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      glyph: glyph,
      inset: inset,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(title, TextStyles.headline),
              if (line case final l?)
                Txt(l, TextStyles.footnote, color: problem ? p.red : p.fg2),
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

/// The count of [n] photos and of the [hidden] ones that need access to
/// Photos, or null with neither.
String? photoCount(int n, int hidden) {
  final shown = switch (n) {
    0 => null,
    1 => '1 photo',
    _ => '$n photos',
  };
  if (hidden == 0) return shown;
  return [
    ?shown,
    '$hidden ${hidden == 1 ? 'needs' : 'need'} access',
  ].join(', ');
}

/// What a tile shows before there is anything of yours: an outline drawn
/// in the accent, centered on the fill.
class TileOutline extends StatelessWidget {
  const TileOutline(this.outline, {super.key, this.needsAccess = false});

  final Widget Function(Color color) outline;

  /// Whether what belongs here is there, but the app may not read it.
  final bool needsAccess;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return ColoredBox(
      color: p.fill,
      child: Center(
        child: needsAccess
            ? Txt(
                'Needs access',
                TextStyles.footnote,
                color: p.fg2,
                align: TextAlign.center,
              )
            : outline(p.accent),
      ),
    );
  }
}

/// A progress photo placed by its [framing], with [count] at its corner:
/// a group's thumbnail on its tile.
class LatestPhoto extends StatelessWidget {
  const LatestPhoto(
    this.file,
    this.count, {
    super.key,
    this.framing = whole,
    this.needsAccess = false,
  });

  final File file;
  final int count;

  /// Whether more photos are in the Photos app, which the app may not read.
  final bool needsAccess;
  final Framing framing;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      FramedPhoto(file, framing: framing),
      _Count(needsAccess ? 'Needs access' : '$count'),
    ],
  );
}

/// [text], a count or what it waits for, in a dark pill at a tile picture's
/// bottom corner.
class _Count extends StatelessWidget {
  const _Count(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.bottomEnd,
    child: Padding(
      padding: const EdgeInsets.all(Space.sm),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: withAlpha(Shades.black, 0.6),
          shape: const StadiumBorder(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.sm,
            vertical: Space.xs / 2,
          ),
          child: Txt(
            text,
            TextStyles.tabularOf(TextStyles.weighted(TextStyles.caption, 600)),
            color: Shades.white,
            align: TextAlign.center,
          ),
        ),
      ),
    ),
  );
}
