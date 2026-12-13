import 'package:flutter/widgets.dart';

import '../form/focus.dart' show stretchFocus;
import '../form_ui/form_view.dart' show FormView;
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

/// A move's form figure, [height] tall, on [fill], clipped to [radius] and
/// inset by [padding]: still at the far end of its stretch, or [playing] at
/// [time] when given and on its other side when [mirror]. A still one is
/// kept as an image and says nothing to a screen reader.
class FigureSlot extends StatelessWidget {
  const FigureSlot(
    this.move, {
    super.key,
    required this.height,
    this.width,
    this.fill,
    this.radius = Radii.sm,
    this.padding = 0,
    this.playing = false,
    this.mirror = false,
    this.time,
  });

  final StretchMove move;
  final double height;
  final double? width;
  final Color? fill;
  final double radius;
  final double padding;
  final bool playing;
  final bool mirror;
  final double Function()? time;

  @override
  Widget build(BuildContext context) {
    final figure = Container(
      height: height,
      width: width,
      padding: EdgeInsets.all(padding),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: fill ?? RepsilonTheme.of(context).fill,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: FormView(
        move.id,
        focus: () => stretchFocus[move.id],
        still: playing ? null : 1,
        mirror: mirror,
        time: time,
        keep: !playing,
      ),
    );
    return playing ? figure : ExcludeSemantics(child: figure);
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
                        padding: Space.sm,
                        playing: true,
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
