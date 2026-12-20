part of '../components.dart';

/// A list in edit mode: each row has a red remove button, its [names] entry
/// with its [trailing] text, and a grip to drag it to a new place. Remove
/// asks once more with a red Delete in place of the grip; a screen reader
/// moves a row with the grip's Move up and Move down. [keys] name the rows
/// in the same order. A null [onMove] shows no grip, for a fixed order.
/// With [onTap] a tap on a row's name opens it, spoken as [tapLabel].
class EditRows extends StatefulWidget {
  const EditRows({
    super.key,
    required this.names,
    required this.keys,
    required this.onRemove,
    this.trailing,
    this.removable = true,
    this.onMove,
    this.onTap,
    this.tapLabel,
  });

  final List<String> names;
  final List<String> keys;
  final String? Function(int index)? trailing;
  final bool removable;
  final void Function(int from, int to)? onMove;
  final ValueChanged<int> onRemove;
  final ValueChanged<int>? onTap;
  final String Function(String name)? tapLabel;

  @override
  State<EditRows> createState() => _EditRowsState();
}

const _snug = (Sizes.tapTarget - Sizes.buttonGlyph) / 2;
const _rise = (Sizes.row - Sizes.tapTarget) / 2;

class _EditRowsState extends State<EditRows> {
  var _from = -1;
  var _dy = 0.0;
  var _rowPx = 1.0;
  String? _armed;

  int get _to => _from < 0
      ? -1
      : (_from + (_dy / _rowPx).round()).clamp(0, widget.keys.length - 1);

  Widget _tappable(int i, String name, Widget child) => switch (widget.onTap) {
    final tap? => Pressable(
      onTap: () => tap(i),
      label: widget.tapLabel?.call(name),
      shape: const RoundedRectangleBorder(),
      scale: 1,
      child: child,
    ),
    null => child,
  };

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final EditRows(:names, :keys, :onMove) = widget;
    final count = keys.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, name) in names.indexed)
          Builder(
            key: ValueKey(keys[i]),
            builder: (context) {
              final to = _to;
              final shift = _from < 0
                  ? 0.0
                  : i == _from
                  ? _dy
                  : i > _from && i <= to
                  ? -_rowPx
                  : i >= to && i < _from
                  ? _rowPx
                  : 0.0;
              final armed = _armed == keys[i];
              final trail = widget.trailing?.call(i);
              return Transform.translate(
                offset: Offset(0, shift),
                child: ColoredBox(
                  color: i == _from ? p.elevated : Shades.clear,
                  child: GroupRow(
                    first: i == 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.lg - _snug,
                      vertical: _rise,
                    ),
                    children: [
                      Pressable(
                        onTap: () =>
                            setState(() => _armed = armed ? null : keys[i]),
                        shape: _circle,
                        enabled: widget.removable,
                        label: 'Remove $name',
                        scale: Motion.smallPressScale,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: p.red,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: GlyphIcon(
                              Glyph.minus,
                              color: p.onRed,
                              size: Sizes.chevron,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: Space.md - _snug),
                      Expanded(
                        child: _tappable(
                          i,
                          name,
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: Space.sm - _rise,
                            ),
                            child: trail == null
                                ? Txt(name, TextStyles.body)
                                : BesideOrUnder(
                                    lead: Txt(name, TextStyles.body),
                                    trail: Txt(
                                      trail,
                                      TextStyles.tabularOf(TextStyles.body),
                                      color: p.fg2,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      if (armed) ...[
                        const SizedBox(width: Space.sm),
                        Pressable(
                          onTap: () {
                            setState(() => _armed = null);
                            widget.onRemove(i);
                          },
                          shape: _stadium,
                          fill: p.red,
                          label: 'Delete $name',
                          writes: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Space.lg,
                              vertical: Space.sm,
                            ),
                            child: ExcludeSemantics(
                              child: Txt(
                                'Delete',
                                TextStyles.weighted(TextStyles.subhead, 600),
                                color: p.onRed,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: _snug),
                      ] else if (onMove != null) ...[
                        const SizedBox(width: Space.lg - _snug),
                        Semantics(
                          label: 'Reorder $name',
                          customSemanticsActions: {
                            if (i > 0)
                              const CustomSemanticsAction(
                                label: 'Move up',
                              ): () =>
                                  onMove(i, i - 1),
                            if (i < count - 1)
                              const CustomSemanticsAction(
                                label: 'Move down',
                              ): () =>
                                  onMove(i, i + 1),
                          },
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: (_) => setState(() {
                              _rowPx = context.size?.height ?? 1;
                              _from = i;
                              _dy = 0;
                              _armed = null;
                            }),
                            onVerticalDragUpdate: (d) =>
                                setState(() => _dy += d.delta.dy),
                            onVerticalDragEnd: (_) {
                              final f = _from;
                              final t = _to;
                              setState(() {
                                _from = -1;
                                _dy = 0;
                              });
                              if (t != f) onMove(f, t);
                            },
                            onVerticalDragCancel: () => setState(() {
                              _from = -1;
                              _dy = 0;
                            }),
                            child: SizedBox.square(
                              dimension: Sizes.tapTarget,
                              child: Center(
                                child: GlyphIcon(
                                  Glyph.grip,
                                  color: p.fg3,
                                  size: Sizes.buttonGlyph,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ] else
                        const SizedBox(width: _snug),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
