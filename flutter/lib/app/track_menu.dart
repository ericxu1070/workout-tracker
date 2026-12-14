import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// One bubble of the Track menu: its caption, its glyph, and what it opens,
/// given the bubble's center on screen for the page to grow from. The middle
/// bubble's [more] bloom over it as smaller bubbles; with none it opens at
/// once. A bubble that opens a sheet rather than a [grows] page lets the
/// menu close as a tap outside does.
final class TrackOption {
  const TrackOption(
    this.label,
    this.glyph,
    this.open, {
    this.more = const [],
    this.grows = true,
  });

  final String label;
  final Glyph glyph;
  final ValueChanged<Offset> open;
  final List<TrackOption> more;
  final bool grows;
}

typedef _Span = ({int at, int ms});

/// When each ring of bubbles pops out, in ms from the press that opens the
/// menu: the outer pair, the inner pair, then the middle bubble.
final class _Plan {
  const _Plan({required this.held, required this.rings});

  final bool held;
  final List<_Span> rings;

  int get ms => [_scrim, ...rings].map((s) => s.at + s.ms).reduce(math.max);
}

const _scrim = (at: 0, ms: 220);

const _tap = _Plan(
  held: false,
  rings: [(at: 50, ms: 340), (at: 110, ms: 340), (at: 170, ms: 340)],
);

const _bloom = _Plan(
  held: true,
  rings: [(at: 0, ms: 220), (at: 0, ms: 220), (at: 0, ms: 220)],
);

const _arc = [
  (r: 152.0, deg: 162.0),
  (r: 152.0, deg: 124.0),
  (r: 158.0, deg: 90.0),
  (r: 152.0, deg: 56.0),
  (r: 152.0, deg: 18.0),
];
const _subs = [Offset(-88, -222), Offset(0, -256), Offset(88, -222)];
const _middle = 2;
const _subBloom = Duration(milliseconds: 300);
const _dwell = Duration(milliseconds: 180);
const _swell = 0.45;
const _spread = 50.0;
const _dim = 0.4;
const _blur = 2.0;

final _caption = TextStyles.weighted(TextStyles.footnote, 500);

int _ring(int i) => _middle - (i - _middle).abs();

/// A bubble at rest: its center in the menu's layer, its diameter, and the
/// caption under it as laid out within [wrap].
typedef _Spot = ({Offset at, double bubble, Size caption, double wrap});

_Spot _moved(_Spot s, Offset at) =>
    (at: at, bubble: s.bubble, caption: s.caption, wrap: s.wrap);

List<Rect> _shapes(_Spot s) => [
  Rect.fromCircle(center: s.at, radius: s.bubble / 2),
  Rect.fromLTWH(
    s.at.dx - s.caption.width / 2,
    s.at.dy + s.bubble / 2 + Space.xs,
    s.caption.width,
    s.caption.height,
  ),
];

Size _measure(String label, TextScaler text, double wrap) {
  final t = TextPainter(
    text: TextSpan(text: label, style: _caption),
    textScaler: text,
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
    textHeightBehavior: TextStyles.trim,
    textWidthBasis: TextWidthBasis.longestLine,
  )..layout(maxWidth: wrap);
  final size = t.size;
  t.dispose();
  return size;
}

/// Where the bubbles rest (ADR 49): the arc of [labels] around the + button's
/// center [plus], scaled by the width over 360 dp and pulled in until every
/// caption stays on screen; a bubble rises clear of the ring under it; the
/// whole rises until every caption clears [floor]. Then [subLabels] over the
/// middle bubble, the outer two spread to leave the middle one's caption
/// room and pulled in the same way, the outer pair and then the middle one
/// rising clear of what is under them;
/// they are drawn toward it only if they would cross [ceiling], and their
/// captions wrap only if that is not enough.
List<_Spot> _arrange({
  required double width,
  required Offset plus,
  required double floor,
  required double ceiling,
  required TextScaler text,
  required List<String> labels,
  required List<String> subLabels,
}) {
  final s = width / 360;
  _Spot spot(Offset at, double bubble, String label, double wrap) => (
    at: at,
    bubble: bubble,
    caption: _measure(label, text, wrap),
    wrap: wrap,
  );
  List<_Spot> fit(List<_Spot> row) {
    var k = 1.0;
    for (final p in row) {
      final dx = (p.at.dx - plus.dx).abs();
      final half = math.max(p.bubble, p.caption.width) / 2;
      if (dx > 0) {
        k = math.min(k, math.max(0, width / 2 - Space.xs - half) / dx);
      }
    }
    return [
      for (final p in row)
        _moved(p, Offset(plus.dx + (p.at.dx - plus.dx) * k, p.at.dy)),
    ];
  }

  _Spot above(_Spot p, Iterable<_Spot> under) {
    var rise = 0.0;
    for (final a in _shapes(p)) {
      for (final u in under) {
        for (final b in _shapes(u)) {
          if (a.left < b.right + Space.xs && b.left < a.right + Space.xs) {
            rise = math.max(rise, a.bottom + Space.xs - b.top);
          }
        }
      }
    }
    return _moved(p, p.at.translate(0, -rise));
  }

  var main = fit([
    for (final (i, a) in _arc.indexed)
      spot(
        plus +
            Offset(
                  math.cos(a.deg * math.pi / 180),
                  -math.sin(a.deg * math.pi / 180),
                ) *
                a.r *
                s,
        Sizes.bubble,
        labels[i],
        double.infinity,
      ),
  ]);
  for (final ring in [1, 2]) {
    for (final i in [
      for (var i = 0; i < main.length; i++)
        if (_ring(i) == ring) i,
    ]) {
      main[i] = above(main[i], [
        for (final (j, m) in main.indexed)
          if (_ring(j) < ring) m,
      ]);
    }
  }
  final low = main.expand(_shapes).map((r) => r.bottom).reduce(math.max);
  final rise = math.max(0.0, low - floor);
  main = [for (final m in main) _moved(m, m.at.translate(0, -rise))];
  if (subLabels.isEmpty) return main;

  final w = main[_middle].at;
  final room = 88 * s - Space.sm;
  List<_Spot> subs(double squeeze, {required bool wrap}) {
    double within(String label) =>
        wrap ? math.max(room, _longestWord(label, text)) : double.infinity;
    final middle = _measure(subLabels[1], text, within(subLabels[1]));
    final apart = math.max(
      1.0,
      (middle.width / 2 + Space.md + Sizes.subBubble / 2) / (_subs[2].dx * s),
    );
    final row = fit([
      for (final (j, o) in _subs.indexed)
        spot(
          w + Offset(o.dx * apart, (o.dy + _arc[_middle].r) * squeeze) * s,
          Sizes.subBubble,
          subLabels[j],
          within(subLabels[j]),
        ),
    ]);
    final risen = [above(row[0], main), above(row[2], main)];
    final top = math.min(risen[0].at.dy, risen[1].at.dy);
    final sides = [for (final p in risen) _moved(p, Offset(p.at.dx, top))];
    return [
      sides[0],
      above(row[1], [...main, ...sides]),
      sides[1],
    ];
  }

  for (final wrap in [false, true]) {
    for (var squeeze = 10; squeeze > 0; squeeze--) {
      final row = subs(squeeze / 10, wrap: wrap);
      if (row.expand(_shapes).every((r) => r.top >= ceiling)) {
        return [...main, ...row];
      }
    }
  }
  return [...main, ...subs(0, wrap: true)];
}

double _longestWord(String label, TextScaler text) => label
    .split(' ')
    .map((w) => _measure(w, text, double.infinity).width)
    .reduce(math.max);

/// The Track button's menu: five bubbles on an arc over the button, Workout
/// in the middle in the accent, each captioned. A tap on the button pops
/// them out one ring after another, the outer pair first; a hold blooms them
/// all at once, and the bubble under the held finger and its neighbours
/// magnify on their own springs, with a tick as the nearest one changes.
/// Lifting the finger on a bubble opens its page, anywhere else closes the
/// menu. Workout, tapped or held still for 180 ms, blooms its [TrackOption.more]
/// over it. [open] is the menu's state, which the shell also closes on Back,
/// on a tab change and on a tap outside.
class TrackMenu extends StatefulWidget {
  const TrackMenu({
    super.key,
    required this.open,
    required this.options,
    required this.builder,
    this.lift = 0,
  });

  final ValueNotifier<bool> open;

  /// How much higher the bubbles rest, to clear an undo bar.
  final double lift;
  final List<TrackOption> options;
  final Widget Function(BuildContext context, TrackHold hold) builder;

  @override
  State<TrackMenu> createState() => _TrackMenuState();
}

class _TrackMenuState extends State<TrackMenu> with TickerProviderStateMixin {
  late final _t = AnimationController(vsync: this);
  late final _out = AnimationController(
    vsync: this,
    duration: Motion.trackClose,
  )..addStatusListener(_gone);
  late final _sub = AnimationController(vsync: this, duration: _subBloom);
  late final _mags = [
    for (var i = 0; i < _arc.length + _subs.length; i++)
      AnimationController.unbounded(vsync: this, value: 1),
  ];
  late final _aims = List.filled(_mags.length, 1.0);
  late final _motion = TrackMotion._(_t, _out, _sub, _mags);
  final _bloomed = ValueNotifier(false);
  final _shown = ValueNotifier(false);
  final _page = GlobalKey();
  final _stage = GlobalKey();
  final _program = GlobalKey();
  final _blurred = ValueNotifier<ui.Image?>(null);
  List<_Spot> _spots = const [];
  Offset _plus = Offset.zero;
  var _held = false;
  var _snapping = false;
  int? _over;
  Timer? _resting;
  Timer? _leaving;
  var _covered = false;

  List<TrackOption> get _more => widget.options[_middle].more;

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
    if (old.lift != widget.lift && _shown.value) _snapNext();
  }

  @override
  void dispose() {
    widget.open.removeListener(_moved);
    _resting?.cancel();
    _leaving?.cancel();
    for (final c in [_t, _out, _sub, ..._mags]) {
      c.dispose();
    }
    _bloomed.dispose();
    _shown.dispose();
    _blurred.value?.dispose();
    _blurred.dispose();
    super.dispose();
  }

  void _moved() {
    final on = Motion.on(context);
    if (widget.open.value) {
      _leaving?.cancel();
      _motion._plan = _held ? _bloom : _tap;
      _t.duration = Duration(milliseconds: _motion._plan.ms);
      _out.value = 1;
      _sub.value = 0;
      _bloomed.value = false;
      if (_blurred.value == null) _snapNext();
      _shown.value = true;
      if (on) {
        _t.forward(from: 0);
      } else {
        _t.value = 1;
      }
      return;
    }
    _held = false;
    _t.stop();
    _sub.stop();
    if (_covered) {
      _covered = false;
      _resting?.cancel();
      _over = null;
      for (final m in _mags) {
        m.stop();
      }
      _leaving = Timer(Motion.rippleIn, () => _out.value = 0);
      return;
    }
    _settle();
    if (on && _out.value > 0) {
      _out.reverse();
    } else {
      _out.value = 0;
    }
  }

  void _gone(AnimationStatus s) {
    if (!s.isDismissed || widget.open.value || _out.value > 0) return;
    _shown.value = false;
    _bloomed.value = false;
    _sub.value = 0;
    for (final (i, m) in _mags.indexed) {
      m.value = _aims[i] = 1;
    }
    _drop();
  }

  void _drop() {
    _blurred.value?.dispose();
    _blurred.value = null;
  }

  void _snapNext() {
    if (_snapping) return;
    _snapping = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _snapping = false;
      _snap();
    });
  }

  void _snap() {
    final page = _page.currentContext?.findRenderObject();
    if (!mounted || page is! RenderRepaintBoundary) return;
    final scale = MediaQuery.devicePixelRatioOf(context) / 4;
    final sharp = page.toImageSync(pixelRatio: scale);
    final r = ui.PictureRecorder();
    Canvas(r).drawImage(
      sharp,
      Offset.zero,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: _blur * scale,
          sigmaY: _blur * scale,
          tileMode: TileMode.clamp,
        ),
    );
    final picture = r.endRecording();
    _blurred.value?.dispose();
    _blurred.value = picture.toImageSync(sharp.width, sharp.height);
    picture.dispose();
    sharp.dispose();
  }

  void _close() => widget.open.value = false;

  TrackOption _option(int i) =>
      i < _arc.length ? widget.options[i] : _more[i - _arc.length];

  void _pick(int i) {
    final box = _stage.currentContext?.findRenderObject() as RenderBox?;
    final at = box == null ? _plus : box.localToGlobal(_spots[i].at);
    final o = _option(i);
    _covered = o.grows && Motion.on(context);
    _close();
    o.open(at);
  }

  void _tapped(int i) {
    if (i == _middle && _more.isNotEmpty && !_bloomed.value) {
      _bloomSubs(focus: true);
    } else {
      _pick(i);
    }
  }

  void _bloomSubs({bool focus = false}) {
    if (_more.isEmpty || _bloomed.value) return;
    _bloomed.value = true;
    if (Motion.on(context)) {
      _sub.forward(from: 0);
    } else {
      _sub.value = 1;
    }
    if (!focus) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final c = _program.currentContext;
      if (c != null && c.mounted) Focus.of(c).requestFocus();
    });
  }

  bool _visible(int i) => i < _arc.length || _bloomed.value;

  int? _nearest(Offset local) {
    int? best;
    var near = Sizes.bubbleReach;
    for (final (i, s) in _spots.indexed) {
      final d = (local - s.at).distance;
      if (_visible(i) && d < near) {
        near = d;
        best = i;
      }
    }
    return best;
  }

  void _aim(int i, double to) {
    final c = _mags[i];
    if (!Motion.on(context)) {
      c.value = _aims[i] = to;
      return;
    }
    if ((_aims[i] - to).abs() < 1e-4) return;
    _aims[i] = to;
    c.animateWith(SpringSimulation(Motion.magnify, c.value, to, c.velocity));
  }

  void _settle() {
    _resting?.cancel();
    _over = null;
    for (var i = 0; i < _mags.length; i++) {
      _aim(i, 1);
    }
  }

  void _follow(Offset local) {
    final reach = Curves.easeOut.transform(
      (((local - _plus).distance - Sizes.trackButton / 2) / Sizes.trackButton)
          .clamp(0.0, 1.0),
    );
    for (final (i, s) in _spots.indexed) {
      final d = (local - s.at).distance;
      _aim(
        i,
        _visible(i)
            ? 1 + _swell * reach * math.exp(-d * d / (2 * _spread * _spread))
            : 1,
      );
    }
    final over = _nearest(local);
    if (over == _over) return;
    _over = over;
    _resting?.cancel();
    if (over != null) HapticFeedback.selectionClick();
    if (over == _middle) _resting = Timer(_dwell, _bloomSubs);
  }

  void _hold() {
    _held = true;
    widget.open.value = true;
  }

  Offset _local(Offset global) {
    final box = _stage.currentContext?.findRenderObject() as RenderBox?;
    return box == null ? global : box.globalToLocal(global);
  }

  void _pointer(PointerEvent e) {
    if (e is PointerDownEvent && !_shown.value) {
      _shown.value = true;
      _snapNext();
    }
    if (e is PointerUpEvent || e is PointerCancelEvent) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.open.value) _gone(AnimationStatus.dismissed);
      });
    }
    if (!_held) return;
    switch (e) {
      case PointerMoveEvent():
        _follow(_local(e.position));
      case PointerUpEvent():
        final over = _nearest(_local(e.position));
        _held = false;
        _settle();
        if (over != null) {
          _pick(over);
        } else {
          _close();
        }
      case PointerCancelEvent():
        _held = false;
        _settle();
        _close();
      case _:
    }
  }

  Widget _bubbles(BuildContext context, BoxConstraints box) {
    final p = RepsilonTheme.of(context);
    final size = box.biggest;
    final space = TabFrame.space(context);
    _plus = Offset(
      size.width / 2,
      size.height - space + Sizes.tabBar / 2 - Sizes.trackRise,
    );
    _spots = _arrange(
      width: size.width,
      plus: _plus,
      floor: size.height - space - Space.sm - widget.lift,
      ceiling: MediaQuery.paddingOf(context).top + Space.sm,
      text: MediaQuery.textScalerOf(context),
      labels: [for (final o in widget.options) o.label],
      subLabels: [for (final o in _more) o.label],
    );
    Widget bubble(int i) {
      final s = _spots[i];
      final slot = math.max(s.bubble, s.caption.width + 1);
      final sub = i >= _arc.length;
      final child = _Bubble(
        motion: _motion,
        index: i,
        from: (sub ? _spots[_middle].at : _plus) - s.at,
        spot: s,
        slot: slot,
        option: _option(i),
        primary: i == _middle || i == _arc.length + 1,
        focus: i == _arc.length + 1 ? _program : null,
        onTap: () => _tapped(i),
      );
      return Positioned(
        left: s.at.dx - slot / 2,
        top: s.at.dy - s.bubble / 2,
        width: slot,
        child: sub
            ? ValueListenableBuilder(
                valueListenable: _bloomed,
                builder: (context, on, child) => ExcludeSemantics(
                  excluding: !on,
                  child: ExcludeFocus(
                    excluding: !on,
                    child: IgnorePointer(ignoring: !on, child: child),
                  ),
                ),
                child: child,
              )
            : child,
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _close,
            child: CustomPaint(painter: TrackScrim(_motion, _blurred, p.scrim)),
          ),
        ),
        Positioned.fill(
          child: RepaintBoundary(
            child: Stack(
              key: _stage,
              children: [for (var i = 0; i < _spots.length; i++) bubble(i)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _layer(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_shown, widget.open]),
    builder: (context, menu) => Offstage(
      offstage: !_shown.value,
      child: ExcludeFocus(
        excluding: !_shown.value,
        child: IgnorePointer(ignoring: !widget.open.value, child: menu),
      ),
    ),
    child: RepaintBoundary(child: LayoutBuilder(builder: _bubbles)),
  );

  @override
  Widget build(BuildContext context) => widget.builder(context, (
    onHold: _hold,
    onPointer: _pointer,
    open: widget.open,
    page: _page,
    layer: Builder(builder: _layer),
  ));
}

/// Where the Track menu's opening or closing stands, read by the scrim and
/// every bubble on each frame: bubbles 0 to 4 on the arc, then Workout's
/// three.
final class TrackMotion {
  TrackMotion._(this._t, this._out, this._sub, this._mags)
    : fade = Listenable.merge([_t, _out]),
      tick = Listenable.merge([_t, _out, _sub, ..._mags]);

  final AnimationController _t;
  final AnimationController _out;
  final AnimationController _sub;
  final List<AnimationController> _mags;

  /// What moves the scrim, and what moves any bubble.
  final Listenable fade;
  final Listenable tick;
  _Plan _plan = _tap;

  /// Whether the menu opened on a hold, as a quick bloom.
  bool get held => _plan.held;

  double get _ms => _t.value * _plan.ms;
  double get _o => Motion.standard.transform(_out.value);
  double _at(_Span s) => ((_ms - s.at) / s.ms).clamp(0.0, 1.0);

  double get scrim => Motion.standard.transform(_at(_scrim)) * _o;

  /// Workout's three, from 0 (folded into it) to 1 (in place).
  double get bloom => _sub.value * _o;

  /// Bubble [i]'s opening on a straight clock, from 0 to 1.
  double appear(int i) => i < _arc.length ? _at(_plan.rings[_ring(i)]) : bloom;

  double _spring(int i) {
    final r = i < _arc.length ? appear(i) : _sub.value;
    return r <= 0
        ? 0
        : r >= 1
        ? 1
        : Motion.overshoot.transform(r);
  }

  /// How far bubble [i] has travelled from where it pops out.
  double travel(int i) => _spring(i) * ui.lerpDouble(0.5, 1, _o)!;

  /// Bubble [i]'s size as it pops out, as a share of its rest size.
  double grow(int i) =>
      ui.lerpDouble(0.3, 1, _spring(i).clamp(0.0, 1.15))! *
      ui.lerpDouble(0.6, 1, _o)!;

  /// Bubble [i]'s magnify under a held finger.
  double magnify(int i) => _mags[i].value;

  double opacity(int i) {
    final shown = i < _arc.length
        ? (appear(i) * 2.2).clamp(0.0, 1.0) * _o
        : (_sub.value * 2).clamp(0.0, 1.0) * _o;
    final dim = i < _arc.length && i != _middle
        ? ui.lerpDouble(1, _dim, _sub.value)!
        : 1.0;
    return shown * dim;
  }

  /// Bubble [i]'s whole scale.
  double scale(int i) => grow(i) * magnify(i);
}

/// One bubble on its way: drawn [from] its rest center toward it as far as
/// [motion] has it, scaled about its own center.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.motion,
    required this.index,
    required this.from,
    required this.spot,
    required this.slot,
    required this.option,
    required this.primary,
    required this.focus,
    required this.onTap,
  });

  final TrackMotion motion;
  final int index;
  final Offset from;
  final _Spot spot;
  final double slot;
  final TrackOption option;
  final bool primary;
  final GlobalKey? focus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final fill = primary ? p.accent : p.elevated;
    final d = spot.bubble;
    final content = RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        excludeFromSemantics: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.xs,
          children: [
            PhysicalShape(
              clipper: const ShapeBorderClipper(shape: CircleBorder()),
              elevation: Elevation.bar,
              color: fill,
              shadowColor: Shades.black,
              child: Pressable(
                onTap: onTap,
                shape: const CircleBorder(),
                fill: fill,
                pressedFill: primary ? Shades.pressedTint : p.fillPressed,
                label: option.label,
                scale: Motion.smallPressScale,
                child: SizedBox.square(
                  dimension: d,
                  child: Center(
                    child: KeyedSubtree(
                      key: focus,
                      child: GlyphIcon(
                        option.glyph,
                        color: primary ? p.onAccent : p.accent,
                        size: d == Sizes.bubble
                            ? Sizes.bubbleGlyph
                            : Sizes.buttonGlyph,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: slot),
              child: ExcludeSemantics(
                child: DefaultTextStyle.merge(
                  textWidthBasis: TextWidthBasis.longestLine,
                  child: Txt(option.label, _caption, align: TextAlign.center),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final o = Offset(slot / 2, d / 2);
    return AnimatedBuilder(
      animation: motion.tick,
      builder: (context, child) {
        final t = from * (1 - motion.travel(index)) + o;
        final s = motion.scale(index);
        return Transform(
          transform: Matrix4.translationValues(t.dx, t.dy, 0)
            ..scaleByDouble(s, s, 1, 1)
            ..translateByDouble(-o.dx, -o.dy, 0, 1),
          child: Opacity(opacity: motion.opacity(index), child: child),
        );
      },
      child: content,
    );
  }
}

/// The page dimmed and slightly blurred behind the menu, as far as [motion]
/// has its scrim: the blur is [blurred], a still of the page blurred once as
/// the menu opens at a quarter of the screen's pixels (ADR 19), so no frame
/// blurs the page again.
class TrackScrim extends CustomPainter {
  TrackScrim(this.motion, this.blurred, this.color)
    : super(repaint: Listenable.merge([motion.fade, blurred]));

  final TrackMotion motion;
  final ValueNotifier<ui.Image?> blurred;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = motion.scrim;
    if (shown <= 0) return;
    final rect = Offset.zero & size;
    if (blurred.value case final b?) {
      canvas.drawImageRect(
        b,
        Offset.zero & Size(b.width.toDouble(), b.height.toDouble()),
        rect,
        Paint()
          ..color = withAlpha(Shades.black, shown)
          ..filterQuality = FilterQuality.low,
      );
    }
    canvas.drawRect(rect, Paint()..color = withAlpha(color, color.a * shown));
  }

  @override
  bool shouldRepaint(TrackScrim old) =>
      old.motion != motion || old.blurred != blurred || old.color != color;
}
