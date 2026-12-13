import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/theme.dart';

/// One way to start or log from the Track button, and the page it opens.
typedef TrackOption = ({String label, VoidCallback open});

/// How much a bubble swells while a held finger is over it.
const _swollen = 1.12;

/// The share of the rise each bubble waits for after the one under it.
const _stagger = 0.12;

/// The Track button's menu (`StartMenu.kt`, as bubbles): [options] rise over
/// the button, the first nearest it and filled in the accent. A tap on the
/// button opens or closes them. A hold opens them; a finger dragged onto a
/// bubble swells it with a tick, and lifting it there opens that page, while
/// lifting it anywhere else closes them. [open] is the menu's state, which
/// the shell also closes on Back, on a tab change and on a tap outside.
class TrackMenu extends StatefulWidget {
  const TrackMenu({
    super.key,
    required this.open,
    required this.options,
    required this.builder,
    this.lift = 0,
  });

  final ValueNotifier<bool> open;

  /// How far above the tab bar the bubbles start, to clear an undo bar.
  final double lift;
  final List<TrackOption> options;
  final Widget Function(BuildContext context, TrackHold hold) builder;

  @override
  State<TrackMenu> createState() => _TrackMenuState();
}

class _TrackMenuState extends State<TrackMenu>
    with SingleTickerProviderStateMixin {
  late final _t = AnimationController.unbounded(vsync: this)
    ..addListener(() => setState(() {}));
  late var _keys = [for (final _ in widget.options) GlobalKey()];
  var _held = false;
  int? _over;

  @override
  void initState() {
    super.initState();
    widget.open.addListener(_moved);
  }

  @override
  void didUpdateWidget(TrackMenu old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) {
      old.open.removeListener(_moved);
      widget.open.addListener(_moved);
    }
    if (old.options.length != widget.options.length) {
      _keys = [for (final _ in widget.options) GlobalKey()];
    }
  }

  @override
  void dispose() {
    widget.open.removeListener(_moved);
    _t.dispose();
    super.dispose();
  }

  void _moved() {
    final to = widget.open.value ? 1.0 : 0.0;
    if (!widget.open.value) {
      _held = false;
      _over = null;
    }
    if (!Motion.on(context)) {
      _t.value = to;
    } else {
      _t.animateWith(SpringSimulation(Motion.highlight, _t.value, to, 0));
    }
    setState(() {});
  }

  void _close() => widget.open.value = false;

  void _pick(int i) {
    _close();
    widget.options[i].open();
  }

  int? _at(Offset global) {
    for (final (i, k) in _keys.indexed) {
      final box = k.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      if ((box.localToGlobal(Offset.zero) & box.size).contains(global)) {
        return i;
      }
    }
    return null;
  }

  void _hold() {
    _held = true;
    widget.open.value = true;
  }

  void _pointer(PointerEvent e) {
    if (!_held) return;
    switch (e) {
      case PointerMoveEvent():
        final over = _at(e.position);
        if (over == _over) return;
        if (over != null) HapticFeedback.selectionClick();
        setState(() => _over = over);
      case PointerUpEvent():
        final over = _at(e.position);
        _held = false;
        _over = null;
        if (over != null) {
          _pick(over);
        } else {
          _close();
        }
      case PointerCancelEvent():
        _held = false;
        _over = null;
        _close();
      case _:
    }
  }

  Widget _layer(BuildContext context) {
    final t = _t.value.clamp(0.0, 1.0);
    if (!widget.open.value && !_t.isAnimating) return const SizedBox.shrink();
    final p = RepsilonTheme.of(context);
    final grow = Motion.of(context, Motion.pressOut);
    final step = Sizes.pill + Space.sm;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _close,
            child: Opacity(
              opacity: t,
              child: ColoredBox(color: p.scrim),
            ),
          ),
        ),
        Positioned(
          left: Space.lg,
          right: Space.lg,
          bottom: TabFrame.space(context) + Space.md + widget.lift,
          child: IgnorePointer(
            ignoring: !widget.open.value,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              verticalDirection: VerticalDirection.up,
              spacing: Space.sm,
              children: [
                for (final (i, o) in widget.options.indexed)
                  Builder(
                    builder: (context) {
                      final r = ((t - i * _stagger) / (1 - _stagger * 2)).clamp(
                        0.0,
                        1.0,
                      );
                      return Transform.translate(
                        offset: Offset(0, (1 - r) * step * (i + 1)),
                        child: Opacity(
                          opacity: r,
                          child: AnimatedScale(
                            scale: _over == i ? _swollen : 1,
                            duration: grow,
                            curve: Motion.standard,
                            child: _Bubble(
                              key: _keys[i],
                              label: o.label,
                              primary: i == 0,
                              hovered: _over == i,
                              onTap: () => _pick(i),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, (
    onHold: _hold,
    onPointer: _pointer,
    open: widget.open.value,
    layer: Builder(builder: _layer),
  ));
}

/// One option: a raised capsule, in the accent when [primary], stepped
/// while a held finger is over it ([hovered]).
class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.label,
    required this.primary,
    required this.hovered,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final bool hovered;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final fill = primary ? p.accent : p.elevated;
    final pressed = primary ? Shades.pressedTint : p.fillPressed;
    return PhysicalShape(
      clipper: const ShapeBorderClipper(shape: StadiumBorder()),
      elevation: Elevation.bar,
      color: fill,
      shadowColor: Shades.black,
      child: Pressable(
        onTap: onTap,
        shape: const StadiumBorder(),
        fill: hovered ? over(pressed, fill) : fill,
        pressedFill: pressed,
        label: label,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.pill),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.xl,
              vertical: Space.sm,
            ),
            child: Center(
              widthFactor: 1,
              child: ExcludeSemantics(
                child: Txt(
                  label,
                  TextStyles.headline,
                  color: primary ? p.onAccent : p.fg,
                  maxLines: 2,
                  align: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
