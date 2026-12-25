part of '../components.dart';

/// Two pills pinned to a screen's bottom over a hairline, in equal halves,
/// or sharing the width by each label and its padding where a label would
/// wrap in its half and both fit; above 130% text, or where a word of a
/// label would break in its half, they stack, one a row, labels whole.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: Glass.scrollEdge, child: ScrollEdge.fade(p, up: true)),
        ColoredBox(
          color: p.bg,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              0,
              Space.lg,
              Space.lg + MediaQuery.paddingOf(context).bottom,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final share =
                    (box.maxWidth - Space.md * (children.length - 1)) /
                        children.length -
                    Space.xl * 2;
                double widthOf(Widget c) => c is PillButton
                    ? textWidth(context, c.text, c.style) +
                          (c.glyph == null ? 0 : Sizes.smallGlyph + Space.sm)
                    : share;
                final wraps =
                    children.any((c) => widthOf(c) > share) &&
                    children.fold(0.0, (w, c) => w + widthOf(c)) <=
                        share * children.length;
                final stack =
                    MediaQuery.textScalerOf(context).scale(10) > 13 ||
                    children.whereType<PillButton>().any(
                      (b) =>
                          widestWord(context, b.text, b.style) +
                              (b.glyph == null
                                  ? 0
                                  : Sizes.smallGlyph + Space.sm) >
                          share,
                    );
                if (children.length == 1) return children.single;
                return stack
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: Space.sm,
                        children: children,
                      )
                    : IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: Space.md,
                          children: [
                            for (final c in children)
                              Expanded(
                                flex: wraps
                                    ? ((widthOf(c) + Space.xl * 2) * 10).round()
                                    : 1,
                                child: c,
                              ),
                          ],
                        ),
                      );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Pinned top controls on the page color, fading out below them over
/// [Space.lg] outside their own height, so rows scrolling under them leave
/// no seam.
class ScrollEdge extends StatelessWidget {
  const ScrollEdge({super.key, required this.child});

  final Widget child;

  /// The page color fading to clear downward, or upward when [up].
  static Widget fade(Palette p, {bool up = false}) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: up ? Alignment.bottomCenter : Alignment.topCenter,
          end: up ? Alignment.topCenter : Alignment.bottomCenter,
          colors: [p.bg, withAlpha(p.bg, 0)],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ColoredBox(color: p.bg, child: child),
        Positioned(
          left: 0,
          right: 0,
          bottom: -Space.lg,
          height: Space.lg,
          child: fade(p),
        ),
      ],
    );
  }
}

/// The page color under the status bar, fading out below it as a pinned
/// control does ([ScrollEdge]), so rows scrolling up pass under the clock
/// with no edge (DESIGN rule 11); for a [Stack] over a page that scrolls
/// to the top of the screen.
class StatusEdge extends StatelessWidget {
  const StatusEdge({super.key});

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    top: 0,
    child: IgnorePointer(
      child: ScrollEdge(
        child: SizedBox(
          width: double.infinity,
          height: MediaQuery.paddingOf(context).top,
        ),
      ),
    ),
  );
}

/// Reports its child's height to [onHeight] after each layout that changes
/// it, the first included.
class Measured extends SingleChildRenderObjectWidget {
  const Measured({super.key, required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasured(onHeight);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderMeasured).onHeight = onHeight;
}

class _RenderMeasured extends RenderProxyBox {
  _RenderMeasured(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h == _last) return;
    _last = h;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight(h);
    });
  }
}

/// A screen's [body] filling it, with [bottom] floating over the body's end,
/// so the page runs under its bottom controls. [body] gets the height that
/// [bottom] or the keyboard over it takes, to pad its end by so its last
/// row scrolls clear.
class OverBottom extends StatefulWidget {
  const OverBottom({super.key, required this.body, this.bottom});

  final Widget Function(double room) body;
  final Widget? bottom;

  @override
  State<OverBottom> createState() => _OverBottomState();
}

class _OverBottomState extends State<OverBottom> {
  double _room = 0;

  @override
  Widget build(BuildContext context) {
    final bottom = widget.bottom;
    final room = math.max(
      bottom == null ? 0.0 : _room,
      MediaQuery.viewInsetsOf(context).bottom,
    );
    return Stack(
      children: [
        Positioned.fill(child: BottomRoom(room, child: widget.body(room))),
        if (bottom != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Measured(
              onHeight: (h) {
                if (mounted && h != _room) setState(() => _room = h);
              },
              child: bottom,
            ),
          ),
      ],
    );
  }
}

/// The height of the controls or keyboard over the end of the page around it,
/// for what has to scroll clear of them.
class BottomRoom extends InheritedWidget {
  const BottomRoom(this.room, {super.key, required super.child});

  final double room;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BottomRoom>()?.room ?? 0;

  @override
  bool updateShouldNotify(BottomRoom oldWidget) => room != oldWidget.room;
}
