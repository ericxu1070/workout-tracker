part of '../components.dart';

/// A picture that opens a page, on a card: [picture] rounded 8 dp inside
/// it over a short [label] and its [detail]. A screen reader hears [said],
/// or the label and detail, and offers [onLongPress] as [longPressLabel]. A
/// tile that is one of a choice has [selected]: when true it is ringed and
/// tinted in the accent, checked, and its picture springs forward. A
/// [beside] tile shows its picture as a square beside the text while the
/// label fits there on one line and no word of the detail breaks.
class VisualTile extends StatelessWidget {
  const VisualTile({
    super.key,
    required this.label,
    required this.picture,
    required this.onTap,
    this.detail,
    this.said,
    this.onLongPress,
    this.longPressLabel,
    this.selected,
    this.beside = false,
  });

  final String label;
  final Widget picture;
  final VoidCallback onTap;
  final String? detail;
  final String? said;
  final VoidCallback? onLongPress;
  final String? longPressLabel;
  final bool? selected;
  final bool beside;

  static const pictureHeight = 96.0;
  static const besideSide = 112.0;

  bool _fitsBeside(BuildContext context, double width) {
    final room = width - Space.sm * 4 - besideSide - Space.md;
    return textWidth(context, label, TextStyles.headline) <= room &&
        (detail == null ||
            widestWord(context, detail!, TextStyles.footnote) <= room);
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final on = selected == true;
    final spring = Motion.of(context, Motion.highlightSettle);
    final text = ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(label, TextStyles.headline),
          if (detail case final d?) Txt(d, TextStyles.footnote, color: p.fg2),
        ],
      ),
    );
    Widget shown(double? side) => Stack(
      fit: StackFit.passthrough,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.sm),
          child: SizedBox(
            width: side,
            height: side ?? pictureHeight,
            child: AnimatedScale(
              scale: on ? Motion.swellScale : 1,
              duration: spring,
              curve: Motion.highlightCurve,
              child: ExcludeSemantics(child: picture),
            ),
          ),
        ),
        if (selected != null)
          PositionedDirectional(
            top: Space.xs,
            end: Space.xs,
            child: AnimatedScale(
              scale: on ? 1 : 0,
              duration: spring,
              curve: Motion.highlightCurve,
              child: Container(
                width: Sizes.buttonGlyph,
                height: Sizes.buttonGlyph,
                decoration: ShapeDecoration(
                  color: p.accent,
                  shape: const CircleBorder(),
                ),
                child: GlyphIcon(
                  Glyph.check,
                  color: p.onAccent,
                  size: Sizes.chevron,
                ),
              ),
            ),
          ),
      ],
    );
    final under = Padding(
      padding: const EdgeInsets.all(Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          shown(null),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.sm,
              Space.sm,
              Space.sm,
              Space.xs,
            ),
            child: text,
          ),
        ],
      ),
    );
    return Pressable(
      onTap: () {
        if (selected == false) Haptics.selectionClick();
        onTap();
      },
      onLongPress: onLongPress,
      fill: on ? over(p.stepPill, _groupFill(context)) : _groupFill(context),
      border: on ? p.accent : null,
      selected: selected,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(Radii.lg)),
      ),
      label: said ?? [label, ?detail].join('\n'),
      actions: {
        if ((onLongPress, longPressLabel) case (final f?, final l?))
          CustomSemanticsAction(label: l): f,
      },
      child: !beside
          ? under
          : LayoutBuilder(
              builder: (context, c) => !_fitsBeside(context, c.maxWidth)
                  ? under
                  : Padding(
                      padding: const EdgeInsets.all(Space.sm),
                      child: Row(
                        children: [
                          shown(besideSide),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: Space.sm,
                              ),
                              child: text,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
    );
  }
}

/// [tiles] side by side, as tall as the tallest, while no word of a label
/// breaks; else one under another in the same order.
class TileRow extends StatelessWidget {
  const TileRow(this.tiles, {super.key});

  final List<VisualTile> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final room =
          (c.maxWidth - Space.md * (tiles.length - 1)) / tiles.length -
          Space.sm * 4;
      final beside = tiles.every(
        (t) => widestWord(context, t.label, TextStyles.headline) <= room,
      );
      return beside
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.md,
                children: [for (final t in tiles) Expanded(child: t)],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.md,
              children: tiles,
            );
    },
  );
}

/// [lead] with [trail] at the end beside it when [lead] fits whole on that
/// line with a gap between them, else [trail] on a line of its own under
/// [lead], at the end.
class BesideOrUnder extends StatelessWidget {
  const BesideOrUnder({super.key, required this.lead, required this.trail});

  final Widget lead;
  final Widget trail;

  @override
  Widget build(BuildContext context) => TwoUp(
    fit: TwoUpFit.besideOrUnder,
    gap: Space.xs,
    children: [lead, trail],
  );
}

/// How a [TwoUp] lays out its two children.
enum TwoUpFit { besideOrUnder, halvesOrStacked, mainAndRound }

/// Two children side by side while they fit, else stacked: [TwoUpFit.besideOrUnder]
/// for a label and its value, [TwoUpFit.halvesOrStacked] for two equal pills
/// (the second, the primary, goes on top when stacked),
/// [TwoUpFit.mainAndRound] for a pill with a square as high as it at its end.
class TwoUp extends MultiChildRenderObjectWidget {
  const TwoUp({
    super.key,
    required this.fit,
    required this.gap,
    required super.children,
  });

  final TwoUpFit fit;
  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTwoUp(fit, gap);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderTwoUp)
        ..fit = fit
        ..gap = gap;
}

class _TwoUpData extends ContainerBoxParentData<RenderBox> {}

class _RenderTwoUp extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _TwoUpData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _TwoUpData> {
  _RenderTwoUp(this._fit, this._gap);

  TwoUpFit _fit;
  set fit(TwoUpFit v) {
    if (v == _fit) return;
    _fit = v;
    markNeedsLayout();
  }

  double _gap;
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TwoUpData) child.parentData = _TwoUpData();
  }

  void _at(RenderBox c, double x, double y) =>
      (c.parentData! as _TwoUpData).offset = Offset(x, y);

  @override
  void performLayout() {
    final w = constraints.maxWidth;
    final a = firstChild!;
    final b = childAfter(a)!;
    if (_fit == TwoUpFit.halvesOrStacked) {
      final half = (w - _gap) / 2;
      if (a.getMaxIntrinsicWidth(double.infinity) <= half &&
          b.getMaxIntrinsicWidth(double.infinity) <= half) {
        final h = math.max(
          a.getMaxIntrinsicHeight(half),
          b.getMaxIntrinsicHeight(half),
        );
        final each = BoxConstraints(
          minWidth: half,
          maxWidth: half,
          minHeight: h,
        );
        a.layout(each, parentUsesSize: true);
        b.layout(each, parentUsesSize: true);
        _at(a, 0, 0);
        _at(b, half + _gap, 0);
        size = constraints.constrain(
          Size(w, math.max(a.size.height, b.size.height)),
        );
      } else {
        b.layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
        a.layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
        _at(b, 0, 0);
        _at(a, 0, b.size.height + _gap);
        size = constraints.constrain(
          Size(w, b.size.height + _gap + a.size.height),
        );
      }
      return;
    }
    if (_fit == TwoUpFit.mainAndRound) {
      var side = b.getMaxIntrinsicWidth(double.infinity);
      // Twice: a wider square narrows the pill, which can wrap its label.
      for (var i = 0; i < 2; i++) {
        side = math.max(side, a.getMaxIntrinsicHeight(w - _gap - side));
      }
      a.layout(
        BoxConstraints.tightFor(width: w - _gap - side)
            .copyWith(minHeight: side),
        parentUsesSize: true,
      );
      b.layout(BoxConstraints.tight(Size.square(side)), parentUsesSize: true);
      _at(a, 0, 0);
      _at(b, w - side, 0);
      size = constraints.constrain(Size(w, a.size.height));
      return;
    }
    b.layout(BoxConstraints(maxWidth: w), parentUsesSize: true);
    final between = b.size.width == 0 ? 0 : Space.sm;
    if (a.getMaxIntrinsicWidth(double.infinity) + between + b.size.width <= w) {
      a.layout(
        BoxConstraints(maxWidth: w - between - b.size.width),
        parentUsesSize: true,
      );
      final h = [
        a.size.height,
        b.size.height,
        constraints.minHeight,
      ].reduce(math.max);
      _at(a, 0, (h - a.size.height) / 2);
      _at(b, w - b.size.width, (h - b.size.height) / 2);
      size = constraints.constrain(Size(w, h));
    } else {
      a.layout(BoxConstraints(maxWidth: w), parentUsesSize: true);
      final under = a.size.height + (b.size.height == 0 ? 0 : _gap);
      _at(a, 0, 0);
      _at(b, w - b.size.width, under);
      size = constraints.constrain(
        Size(w, math.max(under + b.size.height, constraints.minHeight)),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
