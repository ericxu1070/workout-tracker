import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import 'theme.dart';

/// Draws one accent-tinted pill behind whichever [StepPill] inside it is
/// `on`, springing to the next current row on [Motion.highlight] (no
/// overshoot, settled in about 450 ms) and fading out where it was when none is. [surface]
/// is what the host sits on, so controls on the pill can be filled opaque
/// ([StepPill.fillOf]). [bleed] is how far the pill runs past the row each
/// side.
class StepPillHost extends StatefulWidget {
  const StepPillHost({
    super.key,
    required this.surface,
    this.bleed = Space.md,
    required this.child,
  });

  final Color surface;
  final double bleed;
  final Widget child;

  @override
  State<StepPillHost> createState() => StepPillHostState();
}

class StepPillHostState extends State<StepPillHost>
    with TickerProviderStateMixin {
  late final _sides = List.generate(
    4,
    (_) => AnimationController.unbounded(vsync: this),
  );
  late final _shown = AnimationController.unbounded(vsync: this);
  _StepPillState? _owner;
  Rect? _target;
  bool _animate = true;

  /// Where the current row sits in the host, while one is current.
  Rect? get target => _target;

  /// The pill's rectangle this frame, before [StepPillHost.bleed].
  Rect get rect => Rect.fromLTRB(
    _sides[0].value,
    _sides[1].value,
    _sides[2].value,
    _sides[3].value,
  );

  double get shown => _shown.value;

  void _report(_StepPillState owner, Rect? r) {
    if (!mounted) return;
    if (r == null) {
      if (_owner != owner) return;
      _owner = null;
    } else {
      _owner = owner;
    }
    if (r == _target) return;
    _target = r;
    final on = _animate;
    if (r == null) {
      _spring(_shown, 0, on);
      return;
    }
    final to = [r.left, r.top, r.right, r.bottom];
    final snap = _shown.value == 0 || !on;
    for (var i = 0; i < 4; i++) {
      if (snap) {
        _sides[i].value = to[i];
      } else {
        _sides[i].animateWith(
          SpringSimulation(
            Motion.highlight,
            _sides[i].value,
            to[i],
            _sides[i].velocity,
          ),
        );
      }
    }
    _spring(_shown, 1, on);
  }

  void _spring(AnimationController c, double to, bool on) {
    if (!on) {
      c.value = to;
      return;
    }
    c.animateWith(SpringSimulation(Motion.appear, c.value, to, c.velocity));
  }

  @override
  void dispose() {
    for (final c in _sides) {
      c.dispose();
    }
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _animate = Motion.on(context);
    return CustomPaint(
      painter: _PillPainter(
        Listenable.merge([..._sides, _shown]),
        this,
        RepsilonTheme.of(context).stepPill,
        widget.bleed,
      ),
      child: NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          if (_owner case final row?) {
            WidgetsBinding.instance.addPostFrameCallback(row._measure);
          }
          return true;
        },
        child: SizeChangedLayoutNotifier(
          child: _Scope(this, child: widget.child),
        ),
      ),
    );
  }
}

class _Scope extends InheritedWidget {
  const _Scope(this.host, {required super.child});
  final StepPillHostState host;

  @override
  bool updateShouldNotify(_Scope old) => old.host != host;
}

class _PillPainter extends CustomPainter {
  _PillPainter(Listenable repaint, this.host, this.color, this.bleed)
    : super(repaint: repaint);
  final StepPillHostState host;
  final Color color;
  final double bleed;

  @override
  void paint(Canvas canvas, Size size) {
    final a = host.shown.clamp(0.0, 1.0);
    if (a == 0) return;
    final r = host.rect;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          r.left - bleed,
          r.top - Space.xs,
          r.right + bleed,
          r.bottom + Space.xs,
        ),
        const Radius.circular(Radii.md),
      ),
      Paint()..color = color.withValues(alpha: color.a * a),
    );
  }

  @override
  bool shouldRepaint(_PillPainter old) =>
      old.color != color || old.bleed != bleed;
}

/// Marks [child] as the row the enclosing [StepPillHost] highlights while
/// [on], and as selected to a screen reader; outside a host it does nothing.
class StepPill extends StatefulWidget {
  const StepPill({super.key, required this.on, required this.child});

  final bool on;
  final Widget child;

  /// A control's fill on the current row: [Palette.fill] made opaque over the
  /// host's surface, so the pill's tint never shows through it.
  static Color fillOf(BuildContext context, bool on) {
    final p = RepsilonTheme.of(context);
    final host = context.dependOnInheritedWidgetOfExactType<_Scope>()?.host;
    return on && host != null ? over(p.fill, host.widget.surface) : p.fill;
  }

  @override
  State<StepPill> createState() => _StepPillState();
}

class _StepPillState extends State<StepPill> {
  StepPillHostState? _host;

  void _measure(Duration _) {
    final host = _host;
    if (!mounted || host == null || !widget.on) return;
    final box = context.findRenderObject() as RenderBox?;
    final hostBox = host.context.findRenderObject() as RenderBox?;
    if (box == null || hostBox == null || !box.hasSize) return;
    host._report(
      this,
      box.localToGlobal(Offset.zero, ancestor: hostBox) & box.size,
    );
  }

  @override
  void didUpdateWidget(StepPill old) {
    super.didUpdateWidget(old);
    if (old.on && !widget.on) _host?._report(this, null);
  }

  @override
  void dispose() {
    _host?._report(this, null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _host = context.dependOnInheritedWidgetOfExactType<_Scope>()?.host;
    final on = _host != null && widget.on;
    if (on) WidgetsBinding.instance.addPostFrameCallback(_measure);
    return Semantics(selected: on ? true : null, child: widget.child);
  }
}
