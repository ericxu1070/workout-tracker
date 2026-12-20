part of '../components.dart';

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
    child: OverBottom(
      bottom: bottom,
      body: (room) => ListView(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          MediaQuery.paddingOf(context).top,
          Space.lg,
          Space.x3 + room,
        ),
        children: children,
      ),
    ),
  );
}

/// An accent "+ [text]" row at the end of a group, or [glyph] in place of
/// the plus.
class AddRow extends StatelessWidget {
  const AddRow(
    this.text,
    this.onTap, {
    super.key,
    required this.first,
    this.glyph = Glyph.plus,
    this.inset,
  });

  final String text;
  final VoidCallback onTap;
  final bool first;
  final Glyph glyph;
  final double? inset;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return GroupRow(
      first: first,
      onTap: onTap,
      inset: inset,
      children: [
        GlyphIcon(glyph, color: p.accent),
        const SizedBox(width: Space.sm),
        Expanded(child: Txt(text, TextStyles.body, color: p.accent)),
      ],
    );
  }
}
