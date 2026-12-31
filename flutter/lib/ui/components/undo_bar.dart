part of '../components.dart';

/// A screen's [undoBar] and the undo it offers for 8 s.
mixin PendingUndo<T extends StatefulWidget> on State<T> {
  ({String label, VoidCallback run, VoidCallback? again})? _pending;
  Timer? _expiry;

  bool get undoOffered => _pending != null;

  /// Shows "[label] · Undo" in place of any undo still offered.
  void offerUndo(String label, VoidCallback run, {VoidCallback? again}) {
    _expiry?.cancel();
    _expiry = Timer(const Duration(seconds: 8), _dropUndo);
    setState(() => _pending = (label: label, run: run, again: again));
  }

  void _dropUndo() {
    _expiry?.cancel();
    setState(() => _pending = null);
  }

  /// The undo bar for what was just saved or deleted, for a screen to lay in
  /// a column above its bottom controls.
  Widget undoBar() => UndoBar(
    _pending?.label,
    () {
      final run = _pending?.run;
      _dropUndo();
      run?.call();
    },
    onDismiss: _dropUndo,
    onAgain: _pending?.again,
  );

  @override
  void dispose() {
    _expiry?.cancel();
    super.dispose();
  }
}

/// A "[text] · Undo" bar that rises while [text] is set and keeps its last
/// text while it leaves. It takes its own height as it rises, so laid in a
/// column above a screen's bottom controls it never covers them. Above 130%
/// text, or with [onAgain], which adds Again to repeat what was done, its
/// buttons go under the text, so the text keeps its words. A tap anywhere on
/// it stays on it. Swiping it down or its close button calls
/// [onDismiss], which hides it and keeps what was done.
class UndoBar extends StatefulWidget {
  const UndoBar(
    this.text,
    this.onUndo, {
    super.key,
    required this.onDismiss,
    this.onAgain,
  });

  final String? text;
  final VoidCallback onUndo;
  final VoidCallback onDismiss;
  final VoidCallback? onAgain;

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
  late VoidCallback? _again = widget.onAgain;
  final _bar = GlobalKey();

  double get _height =>
      (_bar.currentContext?.size?.height ?? 1).clamp(1, double.infinity);

  @override
  void didUpdateWidget(UndoBar old) {
    super.didUpdateWidget(old);
    if (widget.text case final t?) {
      _last = t;
      _again = widget.onAgain;
    }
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
    final stack =
        _again != null || MediaQuery.textScalerOf(context).scale(10) > 13;
    final text = Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Txt(
        _last,
        TextStyles.tabularOf(TextStyles.body),
        maxLines: stack ? 3 : 2,
      ),
    );
    Widget action(String label, VoidCallback onTap, {bool writes = false}) =>
        Pressable(
          onTap: onTap,
          writes: writes,
          label: label,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.md),
            child: ExcludeSemantics(
              child: Txt(label, TextStyles.headline, color: p.accent),
            ),
          ),
        );
    final undo = action('Undo', widget.onUndo);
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
      builder: (context, child) =>
          _c.isDismissed ? const SizedBox.shrink() : child!,
      child: Eased(
        animation: _c,
        curve: Motion.sheetEase,
        back: Motion.sheetEase.flipped,
        builder: (rise, child) => AnimatedBuilder(
          animation: rise,
          builder: (context, child) => Align(
            alignment: Alignment.bottomCenter,
            heightFactor: rise.value,
            child: child,
          ),
          child: SlideTransition(
            position: rise.drive(
              Tween(begin: const Offset(0, 1), end: Offset.zero),
            ),
            child: child,
          ),
        ),
        child: Eased(
          animation: _c,
          curve: Interval(
            0,
            Motion.undoFadeIn.inMicroseconds / inMs,
            curve: Motion.standard,
          ),
          back: Interval(
            1 - Motion.undoFadeOut.inMicroseconds / outMs,
            1,
            curve: Motion.standard.flipped,
          ),
          builder: (fade, child) => FadeTransition(opacity: fade, child: child),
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
                  clipper: const ShapeBorderClipper(shape: Radii.control),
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
                                  Row(
                                    children: [
                                      Expanded(child: text),
                                      close,
                                    ],
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      if (_again case final again?)
                                        action('Again', again, writes: true),
                                      undo,
                                    ],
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
