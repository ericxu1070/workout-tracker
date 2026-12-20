import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// What the user trains for. The setup's Program step suggests [programs]
/// for it; nothing else in the app reads it yet (ADR 78).
enum BodyGoal {
  stronger('Get stronger', 'lift heavier', Glyph.trophy, [
    'gzclp',
    'full_body',
  ]),
  loseWeight('Lose weight', 'a cut: lose fat, keep muscle', Glyph.flame, [
    'full_body',
    'upper_lower',
  ]),
  recomp('Recomp', 'lose fat and gain muscle', Glyph.repeat, [
    'full_body',
    'upper_lower',
  ]),
  bulk('Bulk', 'gain muscle and weight', Glyph.utensils, [
    'upper_lower',
    'ppl',
  ]);

  const BodyGoal(this.label, this.meaning, this.glyph, this.programs);

  final String label;
  final String meaning;
  final Glyph glyph;

  /// The presets suggested for this goal, best first.
  final List<String> programs;

  static BodyGoal? of(String? name) =>
      values.where((g) => g.name == name).firstOrNull;

  /// The presets suggested for [goal], or for no goal yet.
  static List<String> suggested(String? goal) =>
      of(goal)?.programs ?? const ['full_body', 'gzclp'];
}

/// Why a suggested preset suits, by how often it trains each muscle
/// (`docs/formulas.md` section 28).
const programReasons = {
  'gzclp':
      'Heavy sets of 1 to 3 reps on the main lifts: heavy loads build '
      'the most strength.',
  'full_body': 'Each muscle two or three times a week from three workouts.',
  'upper_lower': 'Each muscle twice a week from four workouts.',
  'ppl': 'Each muscle twice a week from six workouts.',
};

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
