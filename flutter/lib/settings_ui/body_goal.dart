import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// What the user trains for. It is saved and shown, and changes nothing
/// else in the app yet (ADR 78).
enum BodyGoal {
  stronger('Get stronger', 'lift heavier', Glyph.trophy),
  loseWeight('Lose weight', 'a cut: lose fat, keep muscle', Glyph.flame),
  recomp('Recomp', 'lose fat and gain muscle', Glyph.repeat),
  bulk('Bulk', 'gain muscle and weight', Glyph.utensils);

  const BodyGoal(this.label, this.meaning, this.glyph);

  final String label;
  final String meaning;
  final Glyph glyph;
}

/// A big picture tile per [BodyGoal], two to a row, the one [selected]
/// ringed in the accent; Settings' Goals page and the setup's Goals step
/// show these same tiles.
class BodyGoalTiles extends StatelessWidget {
  const BodyGoalTiles(this.selected, this.onSelect, {super.key});

  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    VisualTile tile(BodyGoal g) {
      final on = g.name == selected;
      return VisualTile(
        label: g.label,
        said: '${g.label}: ${g.meaning}',
        selected: on,
        onTap: () => onSelect(g.name),
        picture: ColoredBox(
          color: p.fill,
          child: Center(
            child: GlyphIcon(
              g.glyph,
              color: on ? p.accent : p.fg2,
              size: Sizes.tileGlyph,
            ),
          ),
        ),
      );
    }

    const goals = BodyGoal.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.md,
      children: [
        for (var i = 0; i < goals.length; i += 2)
          TileRow([for (final g in goals.skip(i).take(2)) tile(g)]),
      ],
    );
  }
}
