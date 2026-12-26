import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/haptics.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// One bubble of the Track menu: its caption, its glyph, and what it opens,
/// given the bubble's center on screen for the page to grow from. The middle
/// bubble's [more] bloom over it as smaller bubbles; with none it opens at
/// once. A bubble that opens a sheet rather than a [grows] page lets the
/// menu close as a tap outside does. A finger resting on a bubble with a
/// [rest] runs that instead and closes the menu, and a screen reader offers
/// it by its label.
final class TrackOption {
  const TrackOption(
    this.label,
    this.glyph,
    this.open, {
    this.more = const [],
    this.grows = true,
    this.rest,
  });

  final String label;
  final Glyph glyph;
  final ValueChanged<Offset> open;
  final List<TrackOption> more;
  final bool grows;
  final ({String label, VoidCallback run})? rest;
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
const _dwell = Duration(milliseconds: 180);

/// How long a finger rests on a bubble to run its [TrackOption.rest]: as long
/// as any long press, since it writes, so a slow lift still opens the page.
const _writeDwell = kLongPressTimeout;
const _swell = 0.3;
const _spread = 50.0;
const _capture = 1.45;
const _catch = 16.0;
const _letGo = 12.0;
const _finger = 40.0;
const _still = 12.0;
const _pullSpread = 110.0;
const _clear = Space.sm;
const _lean = 12.0;
const _long = 0.5;
const _thin = 0.18;
const _dim = 0.4;
const _blur = 2.0;

/// When each ring falls back into the + button as the menu closes, in ms
/// from the close: Workout and its three first, the outer pair last.
const _falls = [(at: 50, ms: 150), (at: 25, ms: 150), (at: 0, ms: 150)];

final _caption = TextStyles.weighted(TextStyles.footnote, 500);

int _ring(int i) => _middle - (i - _middle).abs();

/// A bubble's circle as drawn, from its rest center: its center, the unit
/// line it leans along, and its half lengths along that line and across.
typedef TrackEgg = ({
  Offset at,
  Offset dir,
  double back,
  double front,
  double b,
  Offset glyph,
});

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

/// Where the bubbles rest: the arc of [labels] around the + button's
/// center [plus], scaled by the screen's shorter side over 360 dp and pulled
/// in until every caption stays on screen; a bubble rises clear of the ring
/// under it; the whole rises until every caption clears [floor]. On a screen
/// wider than tall the bubbles spread evenly, and the arc flattens as far as
/// it must to fit under [ceiling]. Then [subLabels] over the middle bubble,
/// the outer two spread to leave the middle one's caption room and pulled in
/// the same way, the outer pair and then the middle one rising clear of what
/// is under them; they are drawn toward it only if they would cross
/// [ceiling], and on a tall screen their captions wrap only if that is not
/// enough. What still crosses it comes down over the bars [lift] clears.
List<_Spot> _arrange({
  required Size size,
  required Offset plus,
  required double floor,
  required double lift,
  required double ceiling,
  required TextScaler text,
  required List<String> labels,
  required List<String> subLabels,
}) {
  final width = size.width;
  final wide = width > size.height;
  final s = size.shortestSide / 360;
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

  final pitch = [
    _subs[2].dx * s,
    for (final l in labels) _measure(l, text, double.infinity).width + Space.sm,
  ].reduce(math.max);
  List<_Spot> arc(double bend) {
    final main = fit([
      for (final (i, a) in _arc.indexed)
        spot(
          plus +
              Offset(
                wide
                    ? (i - _middle) * pitch
                    : math.cos(a.deg * math.pi / 180) * a.r * s,
                -math.sin(a.deg * math.pi / 180) * a.r * s * bend,
              ),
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
    return [for (final m in main) _moved(m, m.at.translate(0, -rise))];
  }

  final room = 88 * s - Space.sm;
  List<_Spot> subs(List<_Spot> main, double squeeze, {required bool wrap}) {
    if (subLabels.isEmpty) return const [];
    final w = main[_middle].at;
    double within(String label) =>
        wrap ? math.max(room, _longestWord(label, text)) : double.infinity;
    final middle = _measure(subLabels[1], text, within(subLabels[1]));
    final side = [
      Sizes.subBubble + 2 * Space.sm,
      if (wide)
        for (final l in [subLabels[0], subLabels[2]])
          _measure(l, text, within(l)).width,
    ].reduce(math.max);
    final apart = math.max(
      1.0,
      (middle.width / 2 + Space.xs + side / 2) / (_subs[2].dx * s),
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

  bool fits(List<_Spot> all) =>
      all.expand(_shapes).every((r) => r.top >= ceiling);
  final bends = [for (var b = 4; b >= (wide ? 0 : 4); b--) arc(b / 4)];
  for (final wrap in [false, if (!wide) true]) {
    for (final main in bends) {
      for (var squeeze = 10; squeeze > 0; squeeze--) {
        final all = [...main, ...subs(main, squeeze / 10, wrap: wrap)];
        if (fits(all)) return all;
      }
    }
  }
  final all = [...bends.last, ...subs(bends.last, 0, wrap: !wide)];
  final top = all.expand(_shapes).map((r) => r.top).reduce(math.min);
  final drop = (ceiling - top).clamp(0.0, lift);
  return [for (final p in all) _moved(p, p.at.translate(0, drop))];
}

double _longestWord(String label, TextScaler text) => label
    .split(' ')
    .map((w) => _measure(w, text, double.infinity).width)
    .reduce(math.max);

double _gauss(double d, double spread) =>
    math.exp(-d * d / (2 * spread * spread));

double _segment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len = ab.distanceSquared;
  final t = len == 0
      ? 0.0
      : (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len).clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

bool _inside(Offset p, Offset a, Offset b, Offset c) {
  double side(Offset u, Offset v) =>
      (v.dx - u.dx) * (p.dy - u.dy) - (v.dy - u.dy) * (p.dx - u.dx);
  final s = [side(a, b), side(b, c), side(c, a)];
  return s.every((x) => x >= 0) || s.every((x) => x <= 0);
}

/// Whether [p] lies within [pad] of the convex hull of [points]: the hull of
/// four points is the union of the triangles of any three of them.
bool _near(Offset p, List<Offset> points, double pad) {
  for (var i = 0; i < points.length; i++) {
    for (var j = i + 1; j < points.length; j++) {
      if (_segment(p, points[i], points[j]) <= pad) return true;
      for (var k = j + 1; k < points.length; k++) {
        if (_inside(p, points[i], points[j], points[k])) return true;
      }
    }
  }
  return false;
}

/// A value that follows its target on a spring, from wherever it is and as
/// fast as it moves, or jumps there with animations off. Each frame steps
/// the spring by the time since the last, so a target moved on every frame
/// is still followed.
final class _Aimed extends ValueNotifier<double> {
  _Aimed(TickerProvider vsync, this._to) : super(_to) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  double _to;
  double _velocity = 0;
  SpringDescription? _spring;
  Duration _last = Duration.zero;

  void aim(double to, SpringDescription spring, {required bool on}) {
    if (!on) {
      rest(to);
      return;
    }
    _to = to;
    _spring = spring;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void rest(double at) {
    _ticker.stop();
    _spring = null;
    _velocity = 0;
    value = _to = at;
  }

  void _tick(Duration elapsed) {
    final spring = _spring;
    if (spring == null) return;
    final t = (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    final sim = SpringSimulation(spring, value, _to, _velocity);
    _velocity = sim.dx(t);
    value = sim.x(t);
    if (springRests(spring, value - _to, _velocity, sim.tolerance)) rest(_to);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// The bubble a finger at [p] captures: of the bubbles [shown], centered
/// [at], the nearest within its [edges], or the one already [held] until
/// the finger is [_letGo] further out or nearer another.
int? trackCaught(
  List<Offset> at,
  List<double> edges,
  List<bool> shown,
  int? held,
  Offset p,
) {
  double d(int i) => (p - at[i]).distance;
  int? best;
  for (var i = 0; i < at.length; i++) {
    if (shown[i] && d(i) < edges[i] && (best == null || d(i) < d(best))) {
      best = i;
    }
  }
  if (held != null &&
      shown[held] &&
      d(held) < edges[held] + _letGo &&
      (best == null || d(held) <= d(best))) {
    return held;
  }
  return best;
}

/// A circle of radius [r] magnified [m] and leaning [l] along [dir], from its
/// rest center, as an egg: its widest line, its half lengths behind that
/// line and toward [dir], its half width, and where its glyph sits. Only
/// the end toward [dir] reaches out: the back half keeps the circle's
/// length and the front half takes the whole stretch. It grows about its
/// center while its caption has [below] to move down by the growth, and
/// rises by the rest.
TrackEgg trackEgg(double r, double below, double m, Offset dir, double l) {
  final u = l / _lean;
  final sink = Offset(0, -math.max(0.0, (m - 1) * r - below));
  return (
    at: sink,
    dir: dir,
    back: m * r,
    front: m * r * (1 + 2 * _long * u),
    b: m * r * math.max(0.5, 1 - _thin * u),
    glyph: sink + dir * (m * l),
  );
}

/// How far below its rest circle of radius [r] the egg [e] reaches, which
/// its caption moves down by.
double trackDrop(double r, TrackEgg e) => math.max(
  0.0,
  e.at.dy +
      math.sqrt(
        math.pow(e.dir.dy < 0 ? e.back : e.front, 2) * e.dir.dy * e.dir.dy +
            e.b * e.b * e.dir.dx * e.dir.dx,
      ) -
      r,
);

/// The longest lean up to [len] along [dir] at which a circle of radius [r],
/// stretched and magnified [m] as drawn, stays [_clear] from the held
/// [finger] and [Space.xs] from the [round] captured bubble's front and from
/// every caption in [captions], all from its rest center, or no nearer than
/// with no lean where its size alone comes nearer, but never over any of
/// them, and its own caption, moved down under it, stays in [below]; a
/// bubble not free to lean keeps only the last.
double trackMost({
  required double r,
  required double below,
  required double m,
  required Offset dir,
  required double len,
  Offset? finger,
  ({Offset at, double front})? round,
  List<Rect> captions = const [],
}) {
  final across = Offset(-dir.dy, dir.dx);
  List<double> gaps(double l) {
    final e = trackEgg(r, below, m, dir, l);
    double clear(Offset q, double gap) {
      final v = q - e.at;
      final along = v.dx * dir.dx + v.dy * dir.dy;
      final x = along / ((along < 0 ? e.back : e.front) + gap);
      final y = (v.dx * across.dx + v.dy * across.dy) / (e.b + gap);
      return x * x + y * y;
    }

    return [
      for (final (q, gap) in [
        if (finger != null) (finger, _clear),
        if (round != null)
          switch (round.at) {
            final c when (c - e.at).distance > round.front => (
              c - (c - e.at) / (c - e.at).distance * round.front,
              Space.xs,
            ),
            _ => (null, 0.0),
          },
        for (final k in captions)
          switch (Offset(
            e.at.dx.clamp(k.left, k.right),
            e.at.dy.clamp(k.top, k.bottom),
          )) {
            final q when q != e.at => (q, Space.xs),
            _ => (null, 0.0),
          },
      ])
        ...q == null ? [0.0, 0.0] : [clear(q, gap), clear(q, 0)],
    ];
  }

  final rest = [for (final (k, g) in gaps(0).indexed) k.isOdd ? 1.0 : g];
  bool fits(double l) {
    if (trackDrop(r, trackEgg(r, below, m, dir, l)) > below) return false;
    final now = gaps(l);
    for (var k = 0; k < now.length; k++) {
      if (now[k] < math.min(1, rest[k])) return false;
    }
    return true;
  }

  if (fits(len)) return len;
  var lo = 0.0;
  var hi = len;
  for (var k = 0; k < 12; k++) {
    final mid = (lo + hi) / 2;
    if (fits(mid)) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return lo;
}

/// How far a caption [c] can move down: to [line], and to [Space.xs] over
/// anything in [under] that reaches lower and lies within [Space.xs] of it
/// across, and never less than none.
double trackRoom(Rect c, double line, Iterable<Rect> under) {
  var room = line - c.bottom;
  for (final r in under) {
    if (r.bottom > c.bottom &&
        r.left < c.right + Space.xs &&
        c.left < r.right + Space.xs) {
      room = math.min(room, r.top - Space.xs - c.bottom);
    }
  }
  return math.max(0, room);
}

/// The Track button's menu: five bubbles on an arc over the button, Workout
/// in the middle in the accent, each captioned. A tap on the button pops
/// them out one ring after another, the outer pair first; a hold blooms them
/// all at once. A held finger, or one dragged from anywhere on the open
/// menu, swells every bubble with nearness and draws each toward it; one
/// within reach of a bubble captures it, round and larger, with a tick, and
/// lifting there opens it, anywhere else closes the menu. Workout, tapped
/// or captured for 180 ms, blooms its [TrackOption.more] over it, which fall
/// back into it once the finger leaves them and the room between. Closing
/// drops the bubbles back into the button, Workout first. [open] is the
/// menu's state, which the shell also closes on Back, on a tab change and
/// on a tap outside. From the press on the button until the bubbles are back in
/// it, the page behind is one picture and its scrolls are held where they were,
/// so the blur never lies over a page that has moved on.
class TrackMenu extends StatefulWidget {
  const TrackMenu({
    super.key,
    required this.open,
    required this.options,
    required this.tab,
    required this.builder,
    this.lift = 0,
  });

  final ValueNotifier<bool> open;

  /// How much higher the bubbles rest, to clear an undo bar.
  final double lift;
  final List<TrackOption> options;

  /// The tab behind the menu: a new one shows at once, live.
  final Tab tab;
  final Widget Function(BuildContext context, TrackHold hold) builder;

  @override
  State<TrackMenu> createState() => _TrackMenuState();
}

class _TrackMenuState extends State<TrackMenu> with TickerProviderStateMixin {
  late final _t = AnimationController(vsync: this);
  late final _shut = AnimationController(
    vsync: this,
    duration: Motion.trackClose,
    value: 1,
  )..addStatusListener(_fallen);
  late final _sub = _Aimed(this, 0);
  late final _mags = [for (final _ in _all) _Aimed(this, 1)];
  late final _xs = [for (final _ in _all) _Aimed(this, 0)];
  late final _ys = [for (final _ in _all) _Aimed(this, 0)];
  late final _motion = TrackMotion._(_t, _shut, _sub, _mags, [
    for (final (i, x) in _xs.indexed) (x, _ys[i]),
  ]);
  final _bloomed = ValueNotifier(false);
  final _shown = ValueNotifier(false);
  final _page = GlobalKey();
  final _stage = GlobalKey();
  final _program = GlobalKey();
  final _blurred = ValueNotifier<ui.Image?>(null);
  final _frozen = SnapshotController();
  final _moving = <BuildContext>{};
  final _holds = <ScrollHoldController>{};
  List<_Spot> _spots = const [];
  Offset _plus = Offset.zero;
  var _held = false;
  PointerDownEvent? _press;
  var _dragging = false;
  var _snapping = false;
  Timer? _resting;
  Offset _restAt = Offset.zero;

  static const _all = [..._arc, ..._subs];

  List<TrackOption> get _more => widget.options[_middle].more;

  @override
  void initState() {
    super.initState();
    widget.open.addListener(_moved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.sizeOf(context);
    RepsilonTheme.of(context);
    _refreeze();
  }

  @override
  void didUpdateWidget(TrackMenu old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) {
      old.open.removeListener(_moved);
      widget.open.addListener(_moved);
    }
    if (old.tab != widget.tab) {
      _unfreeze();
    } else if (old.lift != widget.lift) {
      _refreeze();
    }
  }

  @override
  void dispose() {
    widget.open.removeListener(_moved);
    _resting?.cancel();
    _t.dispose();
    _shut.dispose();
    for (final a in [_sub, ..._mags, ..._xs, ..._ys]) {
      a.dispose();
    }
    _bloomed.dispose();
    _shown.dispose();
    _blurred.value?.dispose();
    _blurred.dispose();
    _frozen.dispose();
    super.dispose();
  }

  void _moved() {
    final on = Motion.on(context);
    if (widget.open.value) {
      Haptics.mediumImpact();
      _motion
        .._plan = _held ? _bloom : _tap
        .._kept = null;
      _t.duration = Duration(milliseconds: _motion._plan.ms);
      _shut.value = 0;
      _sub.rest(0);
      _restAll();
      _bloomed.value = false;
      _freeze();
      _shown.value = true;
      if (on) {
        _t.forward(from: 0);
      } else {
        _t.value = 1;
      }
      return;
    }
    _held = false;
    _press = null;
    _dragging = false;
    _resting?.cancel();
    _motion._over = null;
    _t.stop();
    final kept = _motion._kept;
    for (var i = 0; i < _all.length; i++) {
      if (i == kept) continue;
      final p = on ? _motion.pull(i) : Offset.zero;
      _mags[i].aim(1, Motion.magnify, on: on);
      _xs[i].rest(p.dx);
      _ys[i].rest(p.dy);
    }
    _motion._fingers.fillRange(0, _all.length, null);
    if ((kept ?? 0) < _arc.length) _sub.aim(0, Motion.collapse, on: on);
    _bloomed.value = false;
    if (on) {
      _shut.forward(from: 0);
    } else {
      _shut.value = 1;
    }
  }

  void _fallen(AnimationStatus s) {
    if (s.isCompleted && !widget.open.value) _hide();
  }

  void _hide() {
    _shown.value = false;
    _bloomed.value = false;
    _motion._kept = null;
    _sub.rest(0);
    _restAll();
    _unfreeze();
    for (final h in _holds.toList()) {
      h.cancel();
    }
  }

  /// Stops the page's scrolls where they are and shows it as one picture, the
  /// one the blur is made from.
  void _freeze() {
    if (_frozen.allowSnapshotting) return;
    for (final c in _moving.toList()) {
      if (!c.mounted) continue;
      late final ScrollHoldController h;
      h = Scrollable.of(c).position.hold(() => _holds.remove(h));
      _holds.add(h);
    }
    _moving.clear();
    _frozen.allowSnapshotting = true;
    _snapNext();
  }

  void _refreeze() {
    if (!_frozen.allowSnapshotting) return;
    _frozen.clear();
    _snapNext();
  }

  void _unfreeze() {
    _frozen.allowSnapshotting = false;
    _blurred.value?.dispose();
    _blurred.value = null;
  }

  bool _scrolled(ScrollNotification n) {
    if (n.context case final c?) {
      if (n is ScrollStartNotification) _moving.add(c);
      if (n is ScrollEndNotification) _moving.remove(c);
    }
    return false;
  }

  Widget _framed(Widget page) => RepaintBoundary(
    key: _page,
    child: SnapshotWidget(
      controller: _frozen,
      mode: SnapshotMode.permissive,
      child: ColoredBox(
        color: RepsilonTheme.of(context).bg,
        child: Listener(
          onPointerDown: (_) {
            if (!widget.open.value) _unfreeze();
          },
          child: NotificationListener(onNotification: _scrolled, child: page),
        ),
      ),
    ),
  );

  void _restAll() {
    for (var i = 0; i < _all.length; i++) {
      _mags[i].rest(1);
      _xs[i].rest(0);
      _ys[i].rest(0);
    }
    _motion._fingers.fillRange(0, _all.length, null);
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
    if (!mounted || !_frozen.allowSnapshotting) return;
    if (page is! RenderRepaintBoundary) return;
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
    if (!widget.open.value) return;
    final box = _stage.currentContext?.findRenderObject() as RenderBox?;
    final at = box == null ? _plus : box.localToGlobal(_spots[i].at);
    final o = _option(i);
    _motion._kept = o.grows && Motion.on(context) ? i : null;
    _close();
    o.open(at);
  }

  void _tapped(int i) {
    if (!widget.open.value) return;
    Haptics.mediumImpact();
    if (i == _middle && _more.isNotEmpty && !_bloomed.value) {
      _bloomSubs(focus: true);
    } else {
      _pick(i);
    }
  }

  void _bloomSubs({bool focus = false, bool tick = false}) {
    if (_more.isEmpty || _bloomed.value || !widget.open.value) return;
    _bloomed.value = true;
    if (tick) Haptics.lightImpact();
    _sub.aim(1, Motion.bloom, on: Motion.on(context));
    if (!focus) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final c = _program.currentContext;
      if (c != null && c.mounted) Focus.of(c).requestFocus();
    });
  }

  void _collapse() {
    _bloomed.value = false;
    _sub.aim(0, Motion.collapse, on: Motion.on(context));
  }

  bool _visible(int i) => i < _arc.length || _bloomed.value;

  double _edge(int i) => _spots[i].bubble / 2 + _catch;

  int? _caught(Offset local) => trackCaught(
    [for (final s in _spots) s.at],
    [for (var i = 0; i < _spots.length; i++) _edge(i)],
    [for (var i = 0; i < _spots.length; i++) _visible(i)],
    _motion._over,
    local,
  );

  bool _inCorridor(Offset local) => _near(local, [
    for (var i = _middle; i < _spots.length; i++)
      if (i == _middle || i >= _arc.length) _spots[i].at,
  ], Sizes.bubble / 2 + _finger);

  void _aimAt(int i, double mag, Offset pull, bool on) {
    _mags[i].aim(mag, Motion.magnify, on: on);
    _xs[i].aim(pull.dx, Motion.magnify, on: on);
    _ys[i].aim(pull.dy, Motion.magnify, on: on);
  }

  void _follow(Offset local, {bool lift = false}) {
    final on = Motion.on(context);
    if (_bloomed.value && !_inCorridor(local)) _collapse();
    final caught = _caught(local);
    final reach = Curves.easeOut.transform(
      (((local - _plus).distance - Sizes.trackButton / 2) / Sizes.trackButton)
          .clamp(0.0, 1.0),
    );
    final drawn = [for (var i = 0; i < _spots.length; i++) _motion.pull(i)];
    final changed = caught != _motion._over;
    _motion._over = caught;
    bool free(int i) => on && i != caught && _visible(i);
    for (final (i, s) in _spots.indexed) {
      _motion._fingers[i] = free(i) ? local - s.at : null;
      _xs[i].value = drawn[i].dx;
      _ys[i].value = drawn[i].dy;
    }
    for (final (i, s) in _spots.indexed) {
      final v = local - s.at;
      final d = v.distance;
      final mag = i == caught
          ? _capture
          : free(i) && caught == null
          ? 1 + _swell * reach * _gauss(d, _spread)
          : 1.0;
      final pull = free(i) && d > 0
          ? v /
                d *
                _motion._most(i, v / d, _lean * reach * _gauss(d, _pullSpread))
          : Offset.zero;
      _aimAt(i, mag, pull, on);
    }
    if (!changed) {
      if (caught != null && (local - _restAt).distance > _still) {
        _rest(caught, local);
      }
      return;
    }
    _resting?.cancel();
    if (caught != null && !lift) Haptics.lightImpact();
    if (caught == null) return;
    caught == _middle && _sub.value > 0 ? _bloomSubs() : _rest(caught, local);
  }

  void _rest(int i, Offset local) {
    _restAt = local;
    _resting?.cancel();
    if (i == _middle) {
      _resting = Timer(_dwell, () => _bloomSubs(tick: true));
    } else if (_option(i).rest != null) {
      _resting = Timer(_writeDwell, () => _runRest(i));
    }
  }

  void _runRest(int i) {
    if (!widget.open.value) return;
    Haptics.heavyClick();
    _close();
    _option(i).rest?.run();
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
      _freeze();
    }
    if (e is PointerUpEvent || e is PointerCancelEvent) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.open.value && _shut.value >= 1) _hide();
      });
    }
    if (_held) _drive(e);
  }

  void _onStage(PointerEvent e) {
    if (_held) return;
    if (e is PointerDownEvent) {
      if (_press != null) return;
      _press = e;
      final at = _local(e.position);
      if (_caught(at) case final i? when i != _middle) _rest(i, at);
      return;
    }
    final down = _press;
    if (down == null || e.pointer != down.pointer) return;
    if (e is PointerUpEvent || e is PointerCancelEvent) {
      _press = null;
      if (!_dragging) {
        _resting?.cancel();
        return;
      }
      _dragging = false;
    } else if (!_dragging) {
      if (_caught(_local(e.position)) != _caught(_local(down.position))) {
        _resting?.cancel();
      }
      final slop = computeHitSlop(
        e.kind,
        MediaQuery.gestureSettingsOf(context),
      );
      if ((e.position - down.position).distance <= slop) return;
      _dragging = true;
    }
    _drive(e);
  }

  void _drive(PointerEvent e) {
    switch (e) {
      case PointerMoveEvent():
        _follow(_local(e.position));
      case PointerUpEvent():
        _follow(_local(e.position), lift: true);
        final over = _motion._over;
        _held = false;
        if (over != null) {
          Haptics.heavyClick();
          _pick(over);
        } else {
          _close();
        }
      case PointerCancelEvent():
        _held = false;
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
      size: size,
      plus: _plus,
      floor:
          size.height -
          space -
          widget.lift -
          Space.xs -
          (_capture - 1) * Sizes.bubble / 2,
      lift: widget.lift,
      ceiling: MediaQuery.paddingOf(context).top + Space.sm,
      text: MediaQuery.textScalerOf(context),
      labels: [for (final o in widget.options) o.label],
      subLabels: [for (final o in _more) o.label],
    );
    final line = size.height - space - widget.lift - Space.xs;
    final plus = Rect.fromCircle(center: _plus, radius: Sizes.trackButton / 2);
    double below(int i) => trackRoom(_shapes(_spots[i])[1], line, [
      for (final (j, o) in _spots.indexed)
        if (j != i) ...[
          Rect.fromCircle(center: o.at, radius: _capture * o.bubble / 2),
          _shapes(o)[1],
        ],
      plus,
    ]);

    _motion
      .._centers = [for (final s in _spots) s.at]
      .._captions = [for (final s in _spots) _shapes(s)[1]]
      .._radii = [for (final s in _spots) s.bubble / 2]
      .._below = [for (var i = 0; i < _spots.length; i++) below(i)];
    Widget bubble(int i) {
      final s = _spots[i];
      final slot = math.max(s.bubble, s.caption.width + 1);
      final sub = i >= _arc.length;
      final child = _Bubble(
        motion: _motion,
        index: i,
        from: (sub ? _spots[_middle].at : _plus) - s.at,
        ride: sub ? _plus - _spots[_middle].at : Offset.zero,
        spot: s,
        slot: slot,
        option: _option(i),
        primary: i == _middle || i == _arc.length + 1,
        focus: i == _arc.length + 1 ? _program : null,
        onTap: () => _tapped(i),
        onRest: () => _runRest(i),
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

    return Listener(
      onPointerDown: _onStage,
      onPointerMove: _onStage,
      onPointerUp: _onStage,
      onPointerCancel: _onStage,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: _close,
              child: CustomPaint(
                painter: TrackScrim(_motion, _blurred, p.scrim),
              ),
            ),
          ),
          Positioned.fill(
            child: RepaintBoundary(
              child: Stack(
                key: _stage,
                children: [
                  for (var i = 0; i < _spots.length; i++)
                    if (i != _middle) bubble(i),
                  bubble(_middle),
                ],
              ),
            ),
          ),
        ],
      ),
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
    page: _framed,
    layer: Builder(builder: _layer),
  ));
}

/// Where the Track menu's opening or closing stands, read by the scrim and
/// every bubble on each frame: bubbles 0 to 4 on the arc, then Workout's
/// three.
final class TrackMotion {
  TrackMotion._(this._t, this._shut, this._sub, this._mags, this._xy)
    : fade = Listenable.merge([_t, _shut]),
      tick = Listenable.merge([
        _t,
        _shut,
        _sub,
        ..._mags,
        for (final (x, y) in _xy) ...[x, y],
      ]);

  final AnimationController _t;
  final AnimationController _shut;
  final _Aimed _sub;
  final List<_Aimed> _mags;
  final List<(_Aimed, _Aimed)> _xy;

  /// What moves the scrim, and what moves any bubble.
  final Listenable fade;
  final Listenable tick;
  _Plan _plan = _tap;
  int? _kept;
  int? _over;

  /// The bubble a held finger has captured, if any.
  int? get captured => _over;
  late final _fingers = List<Offset?>.filled(_mags.length, null);
  List<Offset> _centers = const [];
  List<Rect> _captions = const [];
  List<double> _radii = const [];
  List<double> _below = const [];

  /// Whether the menu opened on a hold, as a quick bloom.
  bool get held => _plan.held;

  double get _ms => _t.value * _plan.ms;
  double _at(_Span s) => ((_ms - s.at) / s.ms).clamp(0.0, 1.0);

  double get scrim =>
      Motion.standard.transform(_at(_scrim)) * (1 - _shut.value);

  /// Workout's three, from 0 (folded into it) to 1 (in place), past 1 as
  /// they overshoot.
  double get bloom => _sub.value;

  /// Bubble [i]'s opening on a straight clock, from 0 to 1.
  double appear(int i) => i < _arc.length ? _at(_plan.rings[_ring(i)]) : bloom;

  /// How far bubble [i] has fallen back into the + button as the menu
  /// closes, on a straight clock from 0 to 1; Workout's three fall with it,
  /// and a bubble whose page grows from it stays.
  double fall(int i) {
    if (i == _kept) return 0;
    final s = _falls[_ring(i < _arc.length ? i : _middle)];
    final ms = _shut.value * Motion.trackClose.inMilliseconds;
    return ((ms - s.at) / s.ms).clamp(0.0, 1.0);
  }

  double _left(int i) => 1 - Motion.trackFall.transform(fall(i));

  double _spring(int i) {
    if (i >= _arc.length) return bloom;
    final r = appear(i);
    return r <= 0
        ? 0
        : r >= 1
        ? 1
        : Motion.overshoot.transform(r);
  }

  /// How far bubble [i] has travelled from where it pops out: the + button,
  /// or Workout for its three.
  double travel(int i) => _spring(i) * (i < _arc.length ? _left(i) : 1);

  /// How far one of Workout's three is carried along as Workout falls
  /// back into the + button.
  double ride(int i) => i < _arc.length || i == _kept ? 0 : 1 - travel(_middle);

  /// Bubble [i]'s size as it pops out or falls back, as a share of its rest
  /// size.
  double grow(int i) =>
      ui.lerpDouble(0.3, 1, _spring(i).clamp(0.0, 1.15))! *
      ui.lerpDouble(0.3, 1, _left(i))!;

  /// Bubble [i]'s magnify under a held finger.
  double magnify(int i) => _mags[i].value;

  /// How far bubble [i] leans toward a held finger, in dp, never so far
  /// that its circle reaches the finger even while its spring lags behind
  /// it; it stretches along that line in step, and both shrink away as it
  /// falls.
  Offset pull(int i) {
    final p = _leant(i);
    final len = p.distance;
    return len > 0 ? p / len * _most(i, p / len, len) : p;
  }

  /// Bubble [i]'s lean as its springs have it, before [_most] bounds it.
  Offset _leant(int i) => Offset(_xy[i].$1.value, _xy[i].$2.value) * _left(i);

  TrackEgg _ellipse(int i, double m, Offset dir, double l) =>
      trackEgg(_radii[i], _below[i], m, dir, l);

  /// Bubble [i]'s circle as drawn this frame.
  TrackEgg _drawn(int i) {
    final p = pull(i);
    final l = p.distance;
    final dir = l > 0 ? p / l : const Offset(0, 1);
    return _ellipse(i, magnify(i), dir, l);
  }

  double _drop(int i, TrackEgg e) => trackDrop(_radii[i], e);

  /// The furthest bubble [j]'s caption can move down this frame: its drop
  /// at no lean or at the whole lean its springs have, as the drop between
  /// is never more than at either end, and never past its room.
  double _sag(int j) {
    final p = _leant(j);
    final l = p.distance;
    final dir = l > 0 ? p / l : const Offset(0, 1);
    final m = magnify(j);
    return math.min(
      _below[j],
      math.max(
        _drop(j, _ellipse(j, m, dir, 0)),
        _drop(j, _ellipse(j, m, dir, l)),
      ),
    );
  }

  double _most(int i, Offset dir, double len) {
    final finger = _fingers[i];
    final by = _over;
    final round = finger == null || by == null ? null : _drawn(by);
    final at = _centers[i];
    return trackMost(
      r: _radii[i],
      below: _below[i],
      m: magnify(i),
      dir: dir,
      len: len,
      finger: finger,
      round: round == null
          ? null
          : (at: _centers[by!] - at + round.at, front: round.front),
      captions: [
        if (finger != null)
          for (var j = 0; j < _captions.length; j++)
            if (j != i && (j < _arc.length || bloom > 0))
              Rect.fromLTRB(
                _captions[j].left,
                _captions[j].top,
                _captions[j].right,
                _captions[j].bottom + _sag(j),
              ).shift(-at),
      ],
    );
  }

  /// Bubble [i]'s circle magnified and stretched toward the finger: longer
  /// along the line to it and narrower across, its far edge kept, and
  /// risen as far as its caption has no room to move down.
  Matrix4 stretch(int i) {
    final e = _drawn(i);
    final r = _radii[i];
    return Matrix4.translationValues(e.at.dx, e.at.dy, 0)
      ..rotateZ(e.dir.direction)
      ..scaleByDouble(e.back / r, e.b / r, 1, 1)
      ..rotateZ(-e.dir.direction);
  }

  /// Bubble [i]'s outline in its own box of [size], before [stretch]: the
  /// circle's back half, and a front half longer by the whole stretch.
  Path egg(int i, Size size) {
    final e = _drawn(i);
    final r = size.width / 2;
    final f = r * e.front / e.back;
    return (Path()
          ..addArc(Rect.fromLTRB(-r, -r, r, r), math.pi / 2, math.pi)
          ..arcTo(Rect.fromLTRB(-f, -r, f, r), -math.pi / 2, math.pi, false)
          ..close())
        .transform(
          (Matrix4.translationValues(
            r,
            r,
            0,
          )..rotateZ(e.dir.direction)).storage,
        );
  }

  /// The inverse of [stretch]'s shape, so the glyph in the circle stays
  /// upright and true, moved to where its lean puts it.
  Matrix4 unstretch(int i) {
    final e = _drawn(i);
    final m = magnify(i);
    final to = (e.glyph - e.at) * (_radii[i] / e.back);
    return Matrix4.translationValues(to.dx, to.dy, 0)
      ..rotateZ(e.dir.direction)
      ..scaleByDouble(1, m * _radii[i] / e.b, 1, 1)
      ..rotateZ(-e.dir.direction);
  }

  /// Bubble [i]'s caption moved down as far as its circle reaches below its
  /// rest bottom, so the circle never passes over it.
  Matrix4 lower(int i) => Matrix4.translationValues(0, _drop(i, _drawn(i)), 0);

  double opacity(int i) {
    final shown = i < _arc.length
        ? (appear(i) * 2.2).clamp(0.0, 1.0)
        : (bloom * 2).clamp(0.0, 1.0);
    final left = ((1 - fall(i)) * 2.5).clamp(0.0, 1.0);
    final dim = i < _arc.length && i != _middle
        ? ui.lerpDouble(1, _dim, bloom.clamp(0.0, 1.0))!
        : 1.0;
    return shown * left * dim;
  }

  /// Bubble [i]'s circle's whole scale.
  double scale(int i) => grow(i) * magnify(i);
}

/// One bubble on its way: drawn [from] its rest center toward it as far as
/// [motion] has it, carried along [ride] with Workout as it falls, scaled
/// about its own center, its circle leaning and stretched toward a held
/// finger.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.motion,
    required this.index,
    required this.from,
    required this.ride,
    required this.spot,
    required this.slot,
    required this.option,
    required this.primary,
    required this.focus,
    required this.onTap,
    required this.onRest,
  });

  final TrackMotion motion;
  final int index;
  final Offset from;
  final Offset ride;
  final _Spot spot;
  final double slot;
  final TrackOption option;
  final bool primary;
  final GlobalKey? focus;
  final VoidCallback onTap;
  final VoidCallback onRest;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final fill = primary ? p.accent : p.elevated;
    final d = spot.bubble;
    Widget moved(Matrix4 Function(int i) m, Widget child) => AnimatedBuilder(
      animation: motion.tick,
      builder: (context, child) => Transform(
        transform: m(index),
        alignment: Alignment.center,
        child: child,
      ),
      child: child,
    );
    final content = RepaintBoundary(
      child: GestureDetector(
        onTap: onTap,
        excludeFromSemantics: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.xs,
          children: [
            moved(
              motion.stretch,
              PhysicalShape(
                clipper: _EggClip(motion, index),
                elevation: Elevation.bar,
                color: fill,
                shadowColor: Shades.black,
                child: Pressable(
                  onTap: onTap,
                  shape: const CircleBorder(),
                  fill: fill,
                  pressedFill: primary ? Shades.pressedTint : p.fillPressed,
                  label: option.label,
                  actions: {
                    if (option.rest case final r?)
                      CustomSemanticsAction(label: r.label): onRest,
                  },
                  scale: Motion.smallPressScale,
                  child: SizedBox.square(
                    dimension: d,
                    child: Center(
                      child: KeyedSubtree(
                        key: focus,
                        child: moved(
                          motion.unstretch,
                          RepaintBoundary(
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
                ),
              ),
            ),
            moved(
              motion.lower,
              RepaintBoundary(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: slot),
                  child: ExcludeSemantics(
                    child: DefaultTextStyle.merge(
                      textWidthBasis: TextWidthBasis.longestLine,
                      child: Txt(
                        option.label,
                        _caption,
                        align: TextAlign.center,
                      ),
                    ),
                  ),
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
        final t =
            from * (1 - motion.travel(index)) + ride * motion.ride(index) + o;
        final s = motion.grow(index);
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
/// the menu opens at a quarter of the screen's pixels, so no frame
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

class _EggClip extends CustomClipper<Path> {
  _EggClip(this.motion, this.index) : super(reclip: motion.tick);

  final TrackMotion motion;
  final int index;

  @override
  Path getClip(Size size) => motion.egg(index, size);

  @override
  bool shouldReclip(_EggClip old) => old.motion != motion || old.index != index;
}
