import 'package:flutter/widgets.dart';

import '../stretch/stretch_move.dart';
import '../stretch/stretch_routine.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

String routineMeta(StretchRoutine r) =>
    '${r.estimatedMinutes}\u00a0min · ${r.moves.length}\u00a0${r.moves.length == 1 ? 'move' : 'moves'}';

String moveMeta(StretchMove m) =>
    '${m.targetArea.displayName} · ${m.holdSec}\u00a0sec';

/// [totalSec] in whole minutes, as the Kotlin app's `Fmt.minutes` writes it.
String minutesText(int totalSec) {
  final s = totalSec < 0 ? 0 : totalSec;
  final m = (s + 30) ~/ 60;
  if (m == 0 && s > 0) return '<1 min';
  if (m < 60) return '$m min';
  if (m % 60 == 0) return '${m ~/ 60} hr';
  return '${m ~/ 60} hr ${m % 60} min';
}

/// Where a move's form figure goes, [height] tall, on [fill]: the figure is
/// ported last, so for now the move's name stands in for it when [named].
class FigureSlot extends StatelessWidget {
  const FigureSlot(
    this.move, {
    super.key,
    required this.height,
    this.width,
    this.fill,
    this.radius = Radii.sm,
    this.named = false,
  });

  final StretchMove move;
  final double height;
  final double? width;
  final Color? fill;
  final double radius;
  final bool named;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return ExcludeSemantics(
      child: Container(
        height: height,
        width: width,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(Space.sm),
        decoration: BoxDecoration(
          color: fill ?? p.fill,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: named
            ? Txt(
                move.name,
                TextStyles.subhead,
                color: p.fg3,
                align: TextAlign.center,
              )
            : null,
      ),
    );
  }
}

/// A move's body area in a small solid tag, in the accent.
class AreaTag extends StatelessWidget {
  const AreaTag(this.text, {super.key, this.accent = true});

  final String text;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.fill,
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.xs,
          vertical: Space.xs,
        ),
        child: Txt(
          text,
          accent
              ? TextStyles.weighted(TextStyles.caption, 600)
              : TextStyles.caption,
          color: accent ? p.accent : p.fg2,
        ),
      ),
    );
  }
}

/// A pushed page's top row: Back at the start, [trailing] at the end.
class NavRow extends StatelessWidget {
  const NavRow({super.key, this.onBack, this.trailing});

  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.xs),
    child: SizedBox(
      height: Sizes.row - Space.xs,
      child: Row(
        children: [
          if (onBack case final back?)
            IconButton(Glyph.chevronLeft, 'Back', back),
          const Spacer(),
          ?trailing,
        ],
      ),
    ),
  );
}

/// A page that scrolls under [bottom]: [children] padded to the screen's
/// edges, below the status bar.
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.children, this.bottom});

  final List<Widget> children;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: RepsilonTheme.of(context).bg,
    child: Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              MediaQuery.paddingOf(context).top,
              Space.lg,
              Space.x3,
            ),
            children: children,
          ),
        ),
        ?bottom,
      ],
    ),
  );
}

/// An accent "+ [text]" row at the end of a group.
class AddRow extends StatelessWidget {
  const AddRow(this.text, this.onTap, {super.key, required this.first});

  final String text;
  final VoidCallback onTap;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      children: [
        GlyphIcon(Glyph.plus, color: p.accent),
        const SizedBox(width: Space.sm),
        Expanded(child: Txt(text, TextStyles.body, color: p.accent)),
      ],
    );
  }
}

/// A move's thumbnail, name and [meta] line, then its [hold] beside them
/// while they fit and under them when not, or else a chevron.
class MoveRow extends StatelessWidget {
  const MoveRow(
    this.move,
    this.meta, {
    super.key,
    required this.first,
    required this.onTap,
    this.hold,
    this.holdColor,
  });

  final StretchMove move;
  final String meta;
  final bool first;
  final VoidCallback onTap;
  final String? hold;
  final Color? holdColor;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Txt(move.name, TextStyles.body),
        Txt(meta, TextStyles.footnote, color: p.fg2),
      ],
    );
    return GroupRow(
      first: first,
      onTap: onTap,
      inset: Space.lg + 44 + Space.sm,
      children: [
        FigureSlot(move, height: 44, width: 44),
        const SizedBox(width: Space.sm),
        Expanded(
          child: switch (hold) {
            null => text,
            final h => BesideOrUnder(
              lead: text,
              trail: Txt(
                h,
                TextStyles.tabularOf(TextStyles.body),
                color: holdColor ?? p.fg2,
              ),
            ),
          },
        ),
        if (hold == null)
          GlyphIcon(Glyph.chevronRight, color: p.fg2, size: Sizes.chevron),
      ],
    );
  }
}

/// A move's preview over a scrim: its area, name, hold, figure and cue. A
/// tap on the scrim, the x or Close closes it.
class MovePreview extends StatelessWidget {
  const MovePreview(this.move, this.onClose, {super.key});

  final StretchMove move;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GestureDetector(
      onTap: onClose,
      behavior: HitTestBehavior.opaque,
      child: ColoredBox(
        color: p.scrim,
        child: Center(
          child: FractionallySizedBox(
            widthFactor: 0.92,
            child: GestureDetector(
              onTap: () {},
              child: Container(
                padding: const EdgeInsets.all(Space.lg),
                decoration: BoxDecoration(
                  color: p.elevated,
                  borderRadius: BorderRadius.circular(Radii.lg),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          AreaTag(move.targetArea.displayName),
                          const Spacer(),
                          IconButton(Glyph.x, 'Close', onClose, tint: p.fg2),
                        ],
                      ),
                      const SizedBox(height: Space.xs),
                      Txt(move.name, TextStyles.title2),
                      Txt(
                        'Hold ${move.holdSec} sec',
                        TextStyles.footnote,
                        color: p.fg2,
                      ),
                      const SizedBox(height: Space.md),
                      FigureSlot(
                        move,
                        height: 200,
                        fill: p.bg,
                        radius: Radii.md,
                        named: true,
                      ),
                      const SizedBox(height: Space.md),
                      Txt(move.cue, TextStyles.body),
                      const SizedBox(height: Space.lg),
                      PillButton('Close', onClose),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
