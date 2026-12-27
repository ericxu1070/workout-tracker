part of '../components.dart';

/// DESIGN rule 8: a filter chip is outlined, and solid in the text's color when
/// [selected]; never a pill, never glass. A chip that opens a list ends in
/// [glyph]. A label too wide for the row wraps to two lines.
class FilterChip extends StatelessWidget {
  const FilterChip(
    this.text,
    this.selected,
    this.onTap, {
    super.key,
    this.glyph,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;
  final Glyph? glyph;

  /// The width a chip reading [text], with no glyph, takes, at the text
  /// size the reader chose.
  static double widthOf(BuildContext context, String text) => math.max(
    textWidth(context, text, TextStyles.subhead) + 2 * Space.md,
    Sizes.tapTarget,
  );

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final fg = selected ? p.bg : p.fg;
    return Pressable(
      onTap: onTap,
      fill: selected ? p.fg : Shades.clear,
      border: selected ? null : p.edge,
      borderWidth: Sizes.hairline,
      pressedFill: selected ? Shades.pressedTint : p.fillPressed,
      selected: selected,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          Space.md,
          Sizes.chipPadding,
          glyph == null ? Space.md : Space.sm,
          Sizes.chipPadding,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.xs,
          children: [
            Flexible(
              child: Txt(text, TextStyles.subhead, color: fg, maxLines: 2),
            ),
            if (glyph case final g?)
              GlyphIcon(g, color: fg, size: Sizes.chevron),
          ],
        ),
      ),
    );
  }
}

/// One [FilterChip] for each of [texts], the one at [selected] chosen, in
/// as few rows as fit without leaving one chip alone on the last row under
/// fuller ones; where no such rows fit, one chip a row.
class ChipRows extends StatelessWidget {
  const ChipRows(this.texts, this.selected, this.onPick, {super.key});

  final List<String> texts;
  final int selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = texts.length;
      final widths = [for (final t in texts) FilterChip.widthOf(context, t)];
      bool fits(int per) =>
          [for (var i = 0; i < n; i += per) widths.skip(i).take(per)].every(
            (row) =>
                row.fold(-Space.sm, (a, w) => a + w + Space.sm) <= box.maxWidth,
          );
      final per = [
        for (var per = n; per > 1; per--)
          if (n % per != 1 && fits(per)) per,
        1,
      ].first;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.sm,
        children: [
          for (var i = 0; i < n; i += per)
            Row(
              spacing: Space.sm,
              children: [
                for (var j = i; j < math.min(i + per, n); j++)
                  FilterChip(texts[j], j == selected, () => onPick(j)),
              ],
            ),
        ],
      );
    },
  );
}

/// DESIGN rule 12: a dropdown. A [FilterChip] reading [text] with a chevron
/// opens a menu of [options] dropped from the chip itself, below it or above
/// where there is no room below, the [selected] one checked. A pick or a tap
/// outside closes it. The menu is solid like the Track menu: the elevated
/// surface, [Radii.lg] corners and a callout shadow. A screen reader hears
/// the chip as "[label]: OPTION", Closed or Open, and the list as a
/// menu named [label] of menu items.
class Dropdown<T> extends StatefulWidget {
  const Dropdown({
    super.key,
    required this.label,
    required this.text,
    required this.options,
    required this.selected,
    required this.onPick,
    this.active = false,
  });

  final String label;
  final String text;
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onPick;

  /// The chip shown picked, for a choice away from the default.
  final bool active;

  @override
  State<Dropdown<T>> createState() => _DropdownState<T>();
}

class _DropdownState<T> extends State<Dropdown<T>> {
  final _menu = OverlayPortalController();

  var _opened = false;

  void _open() => setState(() {
    _opened = true;
    _menu.show();
  });

  void _close() {
    if (!_opened) return;
    setState(() => _opened = false);
    if (!Motion.on(context)) _menu.hide();
  }

  void _faded() {
    if (!_opened) _menu.hide();
  }

  void _pick(T value) {
    _close();
    widget.onPick(value);
  }

  Rect _anchor(BuildContext overlay) {
    final chip = context.findRenderObject()! as RenderBox;
    final over = overlay.findRenderObject()! as RenderBox;
    return chip.localToGlobal(Offset.zero, ancestor: over) & chip.size;
  }

  @override
  Widget build(BuildContext context) {
    final Dropdown(:label, :options, :selected) = widget;
    final current = [
      for (final (v, l) in options)
        if (v == selected) l,
    ].firstOrNull;
    return OverlayPortal(
      controller: _menu,
      overlayChildBuilder: (overlay) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: _opened ? 1 : 0),
        duration: Motion.of(context, _opened ? Motion.fadeIn : Motion.fadeOut),
        onEnd: _faded,
        builder: (context, t, menu) => Opacity(opacity: t, child: menu),
        child: IgnorePointer(
          ignoring: !_opened,
          child: ExcludeSemantics(
            excluding: !_opened,
            child: _DropMenu(
              anchor: _anchor(Overlay.of(context).context),
              label: label,
              options: options,
              selected: selected,
              onPick: _pick,
              onClose: _close,
            ),
          ),
        ),
      ),
      child: Semantics(
        label: current == null ? label : '$label: $current',
        button: true,
        value: _opened ? 'Open' : 'Closed',
        excludeSemantics: true,
        onTap: _open,
        child: FilterChip(
          widget.text,
          widget.active,
          _open,
          glyph: Glyph.chevronDown,
        ),
      ),
    );
  }
}

class _DropMenu<T> extends StatelessWidget {
  const _DropMenu({
    required this.anchor,
    required this.label,
    required this.options,
    required this.selected,
    required this.onPick,
    required this.onClose,
  });

  final Rect anchor;
  final String label;
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onPick;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(Radii.lg)),
    );
    final menu = Semantics(
      role: SemanticsRole.menu,
      label: label,
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      child: PhysicalShape(
        clipper: const ShapeBorderClipper(shape: shape),
        elevation: Elevation.callout,
        color: p.elevated,
        shadowColor: Shades.black,
        clipBehavior: Clip.antiAlias,
        child: IntrinsicWidth(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (value, text)) in options.indexed) ...[
                  if (i > 0) const Hairline(start: Space.lg),
                  Pressable(
                    onTap: () => onPick(value),
                    shape: const RoundedRectangleBorder(),
                    scale: 1,
                    pressedFill: p.fillPressed,
                    role: PressRole.menuItem,
                    selected: value == selected,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: Sizes.tapTarget,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.lg,
                          vertical: Space.sm,
                        ),
                        child: Row(
                          spacing: Space.lg,
                          children: [
                            Expanded(child: Txt(text, TextStyles.body)),
                            SizedBox.square(
                              dimension: Sizes.icon,
                              child: value == selected
                                  ? GlyphIcon(Glyph.check, color: p.accent)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: onClose,
          ),
        ),
        CustomSingleChildLayout(
          delegate: _DropPlace(anchor, MediaQuery.paddingOf(context)),
          child: menu,
        ),
      ],
    );
  }
}

/// Where a dropdown's menu goes: [Space.xs] under [anchor], or over it when
/// it would not fit below; its edge on the anchor's nearer side, kept
/// [Space.lg] inside the screen.
class _DropPlace extends SingleChildLayoutDelegate {
  _DropPlace(this.anchor, this.pad);

  final Rect anchor;
  final EdgeInsets pad;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(
    minWidth: math.min(math.max(anchor.width, 180), c.maxWidth - 2 * Space.lg),
    maxWidth: c.maxWidth - 2 * Space.lg,
    maxHeight: c.maxHeight - pad.vertical - 2 * Space.lg,
  );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final below = anchor.bottom + Space.xs;
    final fits = below + child.height <= size.height - pad.bottom - Space.lg;
    final y = fits
        ? below
        : math.max(anchor.top - Space.xs - child.height, pad.top + Space.lg);
    final x = anchor.center.dx > size.width / 2
        ? anchor.right - child.width
        : anchor.left;
    return Offset(
      x.clamp(
        Space.lg,
        math.max(Space.lg, size.width - Space.lg - child.width),
      ),
      y,
    );
  }

  @override
  bool shouldRelayout(_DropPlace old) => old.anchor != anchor || old.pad != pad;
}
