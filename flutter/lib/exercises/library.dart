import 'package:flutter/widgets.dart';

import '../engine/programs.dart';
import '../log/muscles.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'lift_math.dart';

/// The muscles [id] works as its page's map reads them: what it trains at
/// two sets, what only helps at one.
Map<Muscle, MuscleWork>? targetWork(String id) => switch (Muscles.of(id)) {
  null => null,
  final t => {
    for (final m in t.secondary)
      if (!t.primary.contains(m)) m: const MuscleWork(1, 1),
    for (final m in t.primary) m: const MuscleWork(2, 2),
  },
};

/// What an exercise page's map says of a muscle with [sets] there.
String targetSay(int sets) => switch (sets) {
  0 => 'Not worked',
  1 => 'Helps',
  _ => 'Trains',
};

/// A library row's figure.
const thumb = 56.0;

/// Where an exercise's figure goes: the well it plays in, which shows a
/// plain dumbbell until the figure is drawn here.
class FigureWell extends StatelessWidget {
  const FigureWell(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: p.fill,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(Radii.md),
          ),
        ),
        child: LayoutBuilder(
          builder: (context, box) => Center(
            child: GlyphIcon(
              Glyph.dumbbell,
              color: p.fg3,
              size: box.biggest.shortestSide * 24 / 56,
            ),
          ),
        ),
      ),
    );
  }
}

/// The two filter pills under the search field, each saying what it is set
/// to and opening its list, and Clear once either is set.
class FilterPills extends StatelessWidget {
  const FilterPills({
    super.key,
    required this.filter,
    required this.onPick,
    required this.onClear,
  });

  final LibraryFilter filter;
  final ValueChanged<bool> onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.sm,
    runSpacing: Space.sm,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _FilterPill(
        'Muscle',
        filter.muscle?.label,
        'All muscles',
        () => onPick(true),
      ),
      _FilterPill(
        'Equipment',
        filter.equipment?.label,
        'All equipment',
        () => onPick(false),
      ),
      if (filter.any)
        Semantics(
          label: 'Clear filters',
          excludeSemantics: true,
          button: true,
          child: SmallPill('Clear', onClear),
        ),
    ],
  );
}

class _FilterPill extends StatelessWidget {
  const _FilterPill(this.what, this.set, this.all, this.onTap);

  final String what;
  final String? set;
  final String all;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final on = set != null;
    final fg = on ? p.onAccent : p.fg;
    return Semantics(
      label: '$what: ${set ?? all}',
      excludeSemantics: true,
      button: true,
      onTap: onTap,
      child: Pressable(
        onTap: onTap,
        shape: const StadiumBorder(),
        fill: on ? p.accent : p.fill,
        pressedFill: on ? Shades.pressedTint : p.fillPressed,
        label: 'Choose ${what.toLowerCase()}',
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.tapTarget),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.lg,
              end: Space.md,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Txt(
                    set ?? all,
                    TextStyles.weighted(TextStyles.subhead, 600),
                    color: fg,
                  ),
                ),
                const SizedBox(width: Space.xs),
                GlyphIcon(Glyph.chevronDown, color: fg, size: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A filter's list: [all] first, then each choice, the one set checked; a
/// tap picks it.
List<Widget> filterSheet<T>(
  BuildContext context, {
  required String title,
  required String all,
  required List<(T, String)> choices,
  required T? set,
  required ValueChanged<T?> onPick,
}) {
  final p = RepsilonTheme.of(context);
  final rows = <(T?, String)>[(null, all), ...choices];
  return [
    SheetTitle(title),
    ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 460),
      child: SingleChildScrollView(
        child: Group(
          children: [
            for (final (i, (value, label)) in rows.indexed)
              Semantics(
                selected: value == set,
                child: GroupRow(
                  first: i == 0,
                  onTap: () => onPick(value),
                  children: [
                    Expanded(child: Txt(label, TextStyles.body)),
                    if (value == set) GlyphIcon(Glyph.check, color: p.accent),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  ];
}

/// A library row: the figure in a square on the left, the name, and
/// [detail] under it; [trailing] sits before the chevron.
class FigureRow extends StatelessWidget {
  const FigureRow({
    super.key,
    required this.id,
    required this.name,
    required this.detail,
    required this.first,
    required this.onTap,
    this.trailing,
  });

  final String id;
  final String name;
  final String? detail;
  final bool first;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      inset: Space.lg + thumb + Space.md,
      children: [
        SizedBox.square(dimension: thumb, child: FigureWell(id)),
        const SizedBox(width: Space.md),
        Expanded(
          child: BesideOrUnder(
            lead: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(name, TextStyles.headline),
                if (detail case final d?)
                  Txt(d, TextStyles.footnote, color: p.fg2),
              ],
            ),
            trail: trailing ?? const SizedBox.shrink(),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: Space.xs),
          child: GlyphIcon(Glyph.chevronRight, color: p.fg3),
        ),
      ],
    );
  }
}

/// Picks the split and day [name] goes on; a day that already has it is
/// checked and cannot take it twice.
List<Widget> addToSplitSheet(
  BuildContext context, {
  required List<Program> splits,
  required String id,
  required String name,
  required void Function(Program split, String day) onPick,
  required VoidCallback? onNewSplit,
}) {
  final p = RepsilonTheme.of(context);
  return [
    SheetTitle(
      'Add to split',
      body: splits.isEmpty
          ? 'Make a split first, then add $name to one of its days.'
          : 'Pick the day $name goes on.',
    ),
    if (splits.isEmpty)
      if (onNewSplit != null)
        PillButton('New split', onNewSplit, primary: true, glyph: Glyph.plus)
      else
        const SizedBox.shrink()
    else
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 460),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (n, split) in splits.indexed) ...[
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: Space.lg,
                    top: n == 0 ? 0 : Space.lg,
                    bottom: Space.sm,
                  ),
                  child: Txt(split.name, TextStyles.footnote, color: p.fg2),
                ),
                Group(
                  children: [
                    for (final (i, day) in split.days.indexed)
                      _SplitDayRow(
                        day: day,
                        first: i == 0,
                        has: day.slots.any((s) => s.ex == id),
                        onTap: () => onPick(split, day.id),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
  ];
}

class _SplitDayRow extends StatelessWidget {
  const _SplitDayRow({
    required this.day,
    required this.first,
    required this.has,
    required this.onTap,
  });

  final ProgramDay day;
  final bool first;
  final bool has;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final n = day.slots.length;
    return MergeSemantics(
      child: GroupRow(
        first: first,
        onTap: has ? null : onTap,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(day.title, TextStyles.body),
                Txt(
                  n == 0
                      ? 'No exercises'
                      : '$n ${n == 1 ? 'exercise' : 'exercises'}',
                  TextStyles.footnote,
                  color: p.fg2,
                ),
              ],
            ),
          ),
          if (has) ...[
            Padding(
              padding: const EdgeInsetsDirectional.only(end: Space.xs),
              child: Txt('Added', TextStyles.footnote, color: p.fg2),
            ),
            GlyphIcon(Glyph.check, color: p.accent, size: 18),
          ] else
            GlyphIcon(Glyph.plus, color: p.accent),
        ],
      ),
    );
  }
}
