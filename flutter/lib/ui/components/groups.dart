part of '../components.dart';

class Hairline extends StatelessWidget {
  const Hairline({super.key, this.start = 0, this.end = 0});

  final double start;
  final double end;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(start: start, end: end),
    child: SizedBox(
      height: Sizes.hairline,
      width: double.infinity,
      child: ColoredBox(color: RepsilonTheme.of(context).separator),
    ),
  );
}

Color _groupFill(BuildContext context) {
  final p = RepsilonTheme.of(context);
  return RepsilonTheme.onSheetOf(context)
      ? over(p.fill, p.elevated)
      : p.elevated;
}

/// Grouped rows on a rounded card; on a sheet, one step above the sheet.
class Group extends StatelessWidget {
  const Group({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Radii.lg),
    child: ColoredBox(
      color: _groupFill(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// Row [index] of [count] in a [Group] split across lazy-list items: the
/// first and last keep its rounded corners.
class GroupSlice extends StatelessWidget {
  const GroupSlice(this.index, this.count, {super.key, required this.child});

  final int index;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = Radius.circular(index == 0 ? Radii.lg : 0);
    final bottom = Radius.circular(index == count - 1 ? Radii.lg : 0);
    return ClipRRect(
      borderRadius: BorderRadius.vertical(top: top, bottom: bottom),
      child: ColoredBox(color: _groupFill(context), child: child),
    );
  }
}

class GroupHeader extends StatelessWidget {
  const GroupHeader(this.text, {super.key, this.inset = Space.lg});

  final String text;
  final double inset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(
      start: inset,
      top: Space.xxl,
      bottom: Space.sm,
    ),
    child: Txt(text, TextStyles.footnote, color: RepsilonTheme.of(context).fg2),
  );
}

class GroupFooter extends StatelessWidget {
  const GroupFooter(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
    child: Txt(
      text,
      TextStyles.footnote,
      color: color ?? RepsilonTheme.of(context).fg2,
    ),
  );
}

/// A row inside a [Group], at least 52 dp tall; rows below the first get a
/// hairline under the text column. With [onTap] it is a button. A [glyph]
/// leads it in the accent, and the text column starts after it.
class GroupRow extends StatelessWidget {
  const GroupRow({
    super.key,
    required this.first,
    required this.children,
    this.onTap,
    this.glyph,
    this.inset,
    this.padding = const EdgeInsets.symmetric(
      horizontal: Space.lg,
      vertical: Space.sm,
    ),
  });

  final bool first;
  final List<Widget> children;
  final VoidCallback? onTap;
  final Glyph? glyph;
  final double? inset;
  final EdgeInsetsGeometry padding;

  /// Where the text column starts in a row led by a glyph.
  static const glyphInset = Space.lg + Sizes.icon + Space.sm;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.row),
      child: Padding(
        padding: padding,
        child: Row(
          children: [
            if (glyph case final g?) ...[
              GlyphIcon(g, color: RepsilonTheme.of(context).accent),
              const SizedBox(width: Space.sm),
            ],
            ...children,
          ],
        ),
      ),
    );
    final start = inset ?? (glyph == null ? Space.lg : glyphInset);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first) Hairline(start: start, end: Space.lg),
        if (onTap case final tap?)
          Pressable(
            onTap: tap,
            shape: const RoundedRectangleBorder(),
            scale: 1,
            child: row,
          )
        else
          row,
      ],
    );
  }
}
