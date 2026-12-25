import 'dart:io';

import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../log/app_state.dart';
import '../log/standing.dart';
import '../log/time.dart';
import '../social/social_screen.dart' show wrapping;
import '../social/social_text.dart';
import '../strength_ui/strength_screen.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'framing.dart';
import 'gym_pass.dart';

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
    required this.onLift,
    required this.onStrength,
    required this.friends,
    required this.onFriend,
    required this.onCompare,
    this.passes = const [],
    required this.onPass,
    this.photos = const [],
    this.hiddenPhotos = 0,
    this.framing = wholeFraming,
    required this.onPhotos,
  });

  final List<Widget> account;
  final AppState state;
  final bool female;
  final int? birthYear;
  final Day today;
  final ValueChanged<String> onLift;
  final VoidCallback onStrength;

  /// Null where this build has no Social; empty signed out or friendless.
  final List<FriendCompare>? friends;
  final ValueChanged<String> onFriend;

  /// Signs in, or opens Social to add friends.
  final VoidCallback onCompare;

  /// The gym passes, which [onPass] lists, or adds the first of.
  final List<GymPass> passes;
  final VoidCallback onPass;

  /// The progress photos, oldest first, which [onPhotos] opens.
  final List<Meal> photos;

  /// How many more progress photos need access to Photos to show.
  final int hiddenPhotos;

  /// How each of [photos] sits in its tile.
  final Framing Function(File) framing;
  final VoidCallback onPhotos;

  @override
  Widget build(BuildContext context) {
    final peer = state.peer(female, birthYear, today);
    return ColoredBox(
      color: RepsilonTheme.of(context).bg,
      child: Stack(
        children: [
          ListView(
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              MediaQuery.paddingOf(context).top,
              Space.lg,
              TabFrame.space(context) + Space.xxl,
            ),
            children: [
              const SizedBox(height: Sizes.row),
              Semantics(
                header: true,
                child: Txt('Account', TextStyles.largeTitle),
              ),
              ...account,
              const SizedBox(height: Space.xxl),
              AccountTiles(
                passes: passes,
                photos: photos,
                hidden: hiddenPhotos,
                framing: framing,
                onPass: onPass,
                onPhotos: onPhotos,
              ),
              const GroupHeader('Strength'),
              ...standingRows(
                context,
                state: state,
                peer: peer,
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
            ],
          ),
          const StatusEdge(),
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
    this.glyph,
    this.inset,
  });

  final String title;
  final String? line;
  final VoidCallback onTap;
  final bool first;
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
                Txt(l, TextStyles.footnote, color: quiet ? p.fg3 : p.fg2),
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

/// The gym passes and the progress photos as two tiles: the first pass's
/// barcode with the count when there are more, or a barcode's outline until
/// there is one, and the newest photo with the count, or a camera's outline
/// until there is one. The pass tile opens the passes, or adds the first
/// ([onPass]).
class AccountTiles extends StatelessWidget {
  const AccountTiles({
    super.key,
    required this.passes,
    required this.photos,
    this.hidden = 0,
    this.framing = wholeFraming,
    required this.onPass,
    required this.onPhotos,
  });

  final List<GymPass> passes;
  final List<Meal> photos;

  /// How many more photos need access to Photos to show.
  final int hidden;
  final Framing Function(File) framing;
  final VoidCallback onPass;
  final VoidCallback onPhotos;

  @override
  Widget build(BuildContext context) => TileRow([
    VisualTile(
      label: passes.length > 1 ? 'Gym passes' : 'Gym pass',
      said: switch (passes) {
        [] => 'Add gym pass',
        [final p] => 'Gym pass, ${p.gym}',
        _ => 'Gym passes, ${passes.length} passes',
      },
      picture: switch (passes) {
        [] => TileOutline(
          (color) =>
              GlyphIcon(Glyph.barcode, color: color, size: Sizes.tileGlyph),
        ),
        [final p] => PassMark(p),
        [final p, ...] => Stack(
          fit: StackFit.expand,
          children: [PassMark(p), _Count('${passes.length}')],
        ),
      },
      onTap: onPass,
    ),
    VisualTile(
      label: 'Progress photos',
      said:
          'Progress photos, '
          '${photoCount(photos.length, hidden) ?? 'none yet'}',
      picture: switch (photos) {
        [..., final last] => LatestPhoto(
          last.file,
          photos.length,
          framing: framing(last.file),
          needsAccess: hidden > 0,
        ),
        [] => TileOutline(
          (color) =>
              GlyphIcon(Glyph.camera, color: color, size: Sizes.tileGlyph),
          needsAccess: hidden > 0,
        ),
      },
      onTap: onPhotos,
    ),
  ]);
}

/// [pass]'s own barcode, small, black on white: a likeness of the pass,
/// not one to scan.
class PassMark extends StatelessWidget {
  const PassMark(this.pass, {super.key});

  final GymPass pass;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Shades.white,
    child: Padding(
      padding: const EdgeInsets.all(Space.md),
      child: CustomPaint(
        size: Size.infinite,
        painter: _Modules(pass.format.modules(pass.number)),
      ),
    ),
  );
}

class _Modules extends CustomPainter {
  _Modules(this.m);

  final Modules m;

  @override
  void paint(Canvas canvas, Size size) {
    final high = m.cell == 0 ? 1 : m.rows * m.cell;
    final unit = m.cell == 0
        ? size.width / m.cols
        : [
            size.width / m.cols,
            size.height / high,
          ].reduce((a, b) => a < b ? a : b);
    final w = unit * m.cols;
    final h = m.cell == 0 ? size.height : unit * high;
    final origin = Offset((size.width - w) / 2, (size.height - h) / 2);
    final rowHeight = m.cell == 0 ? h : unit * m.cell;
    final ink = Paint()..color = Shades.black;
    for (var y = 0; y < m.rows; y++) {
      for (var x = 0; x < m.cols; x++) {
        if (m.bits[y * m.cols + x] != '1') continue;
        canvas.drawRect(
          origin + Offset(x * unit, y * rowHeight) & Size(unit, rowHeight),
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Modules old) => old.m != m;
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
/// the newest on Account, a group's thumbnail on its tile.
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
