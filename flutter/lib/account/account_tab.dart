import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../log/app_state.dart';
import '../log/standing.dart';
import '../log/time.dart';
import '../platform/features.dart';
import '../social/social_screen.dart' show wrapping;
import '../social/social_text.dart';
import '../strength_ui/strength_screen.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'account_ui.dart';
import 'framing.dart';
import 'gym_pass.dart';
import 'gym_pass_ui.dart';

/// One friend on the Account tab, with the lifts you both logged ([list]),
/// null until their read lands.
typedef FriendCompare = ({String id, String name, List<Matchup>? list});

/// The Account tab, in the order it is used at the gym: the pass ready to
/// scan, strength and friends, and a way to the progress photos, which never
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
            const GroupHeader('Strength'),
            ...standingRows(
              context,
              state: state,
              peer: state.peer(female, birthYear, today),
              onOpen: onLift,
              carded: true,
            ),
            const SizedBox(height: Space.xxl),
            Group(
              children: [
                _Link(
                  'Strength',
                  glyph: Glyph.trophy,
                  null,
                  onStrength,
                  first: true,
                ),
                if (friends?.isEmpty ?? false)
                  _Link(
                    'Compare with friends',
                    glyph: Glyph.users,
                    null,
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
                    glyph: Glyph.users,
                    inset: Space.lg,
                    null,
                    onCompare,
                    first: false,
                  ),
                ],
              ),
            ],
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

class _Link extends StatelessWidget {
  const _Link(
    this.title,
    this.line,
    this.onTap, {
    required this.first,
    this.problem = false,
    this.quiet = false,
    this.glyph,
    this.inset,
  });

  final String title;
  final String? line;
  final VoidCallback onTap;
  final bool first;
  final bool problem;
  final bool quiet;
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
                Txt(
                  l,
                  TextStyles.footnote,
                  color: problem
                      ? p.red
                      : quiet
                      ? p.fg3
                      : p.fg2,
                ),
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
