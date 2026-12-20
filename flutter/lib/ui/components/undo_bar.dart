part of '../components.dart';

/// A "[text] · Undo" bar that rises while [text] is set and keeps its last
/// text while it leaves. It takes its own height as it rises, so laid in a
/// column above a screen's bottom controls it never covers them. Above 130%
/// text its buttons go under the text, so the text keeps its words. A tap
/// anywhere on it stays on it. Swiping it down or its close button calls
/// [onDismiss], which hides it and keeps what was done.
class UndoBar extends StatefulWidget {
  const UndoBar(this.text, this.onUndo, {super.key, required this.onDismiss});

  final String? text;
  final VoidCallback onUndo;
  final VoidCallback onDismiss;

  @override
  State<UndoBar> createState() => _UndoBarState();
}

class _UndoBarState extends State<UndoBar> with TickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Motion.sheetIn,
    reverseDuration: Motion.sheetOut,
    value: widget.text == null ? 0 : 1,
  );
  late final _drag = AnimationController.unbounded(vsync: this, value: 0);
  late String _last = widget.text ?? '';
  final _bar = GlobalKey();

  double get _height =>
      (_bar.currentContext?.size?.height ?? 1).clamp(1, double.infinity);

  @override
  void didUpdateWidget(UndoBar old) {
    super.didUpdateWidget(old);
    if (widget.text case final t?) _last = t;
    if ((old.text == null) == (widget.text == null)) return;
    if (!Motion.on(context)) {
      _c.value = widget.text == null ? 0 : 1;
    } else if (widget.text == null) {
      _c.reverse();
    } else {
      _c.forward();
    }
    if (widget.text != null) _drag.value = 0;
  }

  void _dragged(DragUpdateDetails d) =>
      _drag.value = math.max(0, _drag.value + d.delta.dy);

  void _let(DragEndDetails d) {
    final h = _height;
    if (sheetCloses(_drag.value / h, d.velocity.pixelsPerSecond.dy / h)) {
      widget.onDismiss();
    } else if (Motion.on(context)) {
      _drag.animateWith(
        SpringSimulation(Motion.sheetSettle, _drag.value, 0, 0),
      );
    } else {
      _drag.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _drag.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final inMs = Motion.sheetIn.inMicroseconds;
    final outMs = Motion.sheetOut.inMicroseconds;
    final rise = CurvedAnimation(
      parent: _c,
      curve: Motion.sheetEase,
      reverseCurve: Motion.sheetEase.flipped,
    );
    final stack = MediaQuery.textScalerOf(context).scale(10) > 13;
    final text = Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Txt(
        _last,
        TextStyles.tabularOf(TextStyles.body),
        maxLines: stack ? 3 : 2,
      ),
    );
    final undo = Pressable(
      onTap: widget.onUndo,
      shape: _stadium,
      label: 'Undo',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.md),
        child: ExcludeSemantics(
          child: Txt('Undo', TextStyles.headline, color: p.accent),
        ),
      ),
    );
    final close = Pressable(
      onTap: widget.onDismiss,
      shape: _circle,
      label: 'Dismiss',
      child: SizedBox.square(
        dimension: Sizes.tapTarget,
        child: Center(
          child: GlyphIcon(Glyph.x, color: p.fg2, size: Sizes.icon),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => _c.isDismissed
          ? const SizedBox.shrink()
          : Align(
              alignment: Alignment.bottomCenter,
              heightFactor: rise.value,
              child: child,
            ),
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(rise),
        child: FadeTransition(
          opacity: CurvedAnimation(
            parent: _c,
            curve: Interval(
              0,
              Motion.undoFadeIn.inMicroseconds / inMs,
              curve: Motion.standard,
            ),
            reverseCurve: Interval(
              1 - Motion.undoFadeOut.inMicroseconds / outMs,
              1,
              curve: Motion.standard.flipped,
            ),
          ),
          child: AnimatedBuilder(
            animation: _drag,
            builder: (context, child) => Transform.translate(
              offset: Offset(0, _drag.value),
              child: child,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                Space.sm,
                Space.lg,
                Space.sm,
              ),
              child: Semantics(
                liveRegion: true,
                child: PhysicalShape(
                  key: _bar,
                  clipper: ShapeBorderClipper(shape: stack ? _card : _stadium),
                  elevation: Elevation.bar,
                  color: p.dark ? over(p.fillPressed, p.elevated) : p.elevated,
                  shadowColor: Shades.black,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    onVerticalDragUpdate: _dragged,
                    onVerticalDragEnd: _let,
                    excludeFromSemantics: true,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: Sizes.row),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: Space.xl,
                          end: Space.xs,
                        ),
                        child: stack
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      top: Space.sm,
                                      end: Space.md,
                                    ),
                                    child: text,
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [undo, close],
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(child: text),
                                  undo,
                                  close,
                                ],
                              ),
                      ),
                    ),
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
