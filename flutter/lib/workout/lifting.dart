import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../engine/plates.dart';
import '../log/app_state.dart';
import '../log/streak.dart';
import '../log/strength_state.dart';
import '../log/time.dart';
import '../ui/celebration.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'format.dart';
import 'parts.dart';
import 'upcoming.dart';

/// One way the Start or log menu offers, and the line that tells it apart.
typedef StartOption = ({String title, String hint, VoidCallback go});

const startOrLog = 'Start or log';

/// The lifting part with no workout open: the next workout's day, its
/// exercises and weights, the way to Upcoming, and the Start or log menu.
class LiftingScreen extends StatelessWidget {
  const LiftingScreen({
    super.key,
    required this.state,
    required this.today,
    required this.plates,
    required this.onStart,
    required this.onEditWeight,
    required this.onUseSuggestion,
    required this.onStartTop,
    required this.onQuickLog,
    required this.onUpcoming,
    required this.streakOf,
    required this.now,
    this.undo,
    this.onBack,
  });

  final AppState state;
  final Day today;
  final Plates plates;
  final VoidCallback onStart;
  final ValueChanged<Exercise> onEditWeight;
  final void Function(Exercise, int) onUseSuggestion;
  final VoidCallback onStartTop;
  final VoidCallback onQuickLog;
  final VoidCallback onUpcoming;
  final Streak Function(Day) streakOf;
  final Stamp Function() now;
  final Widget? undo;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final day = state.nextDay;
    final exercises = [
      for (final ex in state.exercisesOf(day)) plates.prescribe(ex),
    ];
    final model = state.strengthModel();
    return StartMenu(
      primary: 'Start workout',
      onPrimary: onStart,
      options: [
        (
          title: 'Quick log',
          hint: 'Counts toward your stats, never your program.',
          go: onQuickLog,
        ),
        (
          title: 'Log top sets',
          hint: 'Your best set of each exercise, no clock.',
          go: onStartTop,
        ),
      ],
      page: (button) => WorkoutPage(
        overlay: undo,
        bottom: BottomBar(children: [button]),
        children: [
          workoutTop(onBack),
          Semantics(header: true, child: Txt(day.title, TextStyles.largeTitle)),
          const SizedBox(height: Space.xs),
          StreakRow(streakOf: streakOf, now: now),
          const SizedBox(height: Space.xxl),
          Group(
            children: [
              for (final (i, ex) in exercises.indexed)
                GroupRow(
                  first: i == 0,
                  onTap: () => onEditWeight(ex),
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Txt(
                                      ex.name,
                                      TextStyles.headline,
                                      maxLines: 2,
                                    ),
                                    Txt(
                                      detail(ex),
                                      TextStyles.footnote,
                                      color: p.fg2,
                                      maxLines: 1,
                                    ),
                                  ],
                                ),
                              ),
                              Txt(
                                ex.weight == null
                                    ? 'Set weight'
                                    : lb(ex.weight!),
                                TextStyles.tabularOf(TextStyles.headline),
                                color: p.accent,
                              ),
                            ],
                          ),
                          if (state.strengthSuggestion(ex, model) case final w?
                              when state.shouldSuggest(ex, w))
                            Padding(
                              padding: const EdgeInsets.only(top: Space.xs),
                              child: Suggestion(
                                w,
                                () => onUseSuggestion(ex, w),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: Space.xxl),
          UpcomingRow(state: state, today: today, onOpen: onUpcoming),
        ],
      ),
    );
  }
}

const _panePad = Space.sm;

/// One button that opens into the ways to start or log a workout: [page]
/// gets the closed button for its bottom bar, and the options open over it
/// in a pane that grows out of the button (260 ms ease-out-quart open,
/// 180 ms close, settling from 0.97 scale over 200 ms) while the page dims
/// (240 ms in, 160 ms out) and holds still. A tap on the page, or Back,
/// closes it; [options] go top to bottom, then [primary] where the button
/// was.
class StartMenu extends StatefulWidget {
  const StartMenu({
    super.key,
    required this.page,
    required this.primary,
    required this.onPrimary,
    required this.options,
  });

  final Widget Function(Widget button) page;
  final String primary;
  final VoidCallback onPrimary;
  final List<StartOption> options;

  @override
  State<StartMenu> createState() => _StartMenuState();
}

class _StartMenuState extends State<StartMenu> with TickerProviderStateMixin {
  late final _t = AnimationController(vsync: this)..addListener(_redraw);
  late final _dim = AnimationController(vsync: this)..addListener(_redraw);
  late final _settle = AnimationController(vsync: this, value: 1)
    ..addListener(_redraw);
  final _button = GlobalKey();
  final _stack = GlobalKey();
  final _focus = FocusNode();
  Rect _anchor = Rect.zero;
  bool _open = false;
  bool _picked = false;

  void _redraw() => setState(() {});

  bool get _shown => _open || _t.value > 0;

  void _show() {
    final b = _button.currentContext?.findRenderObject() as RenderBox?;
    final s = _stack.currentContext?.findRenderObject() as RenderBox?;
    if (b == null || s == null) return;
    _anchor = b.localToGlobal(Offset.zero, ancestor: s) & b.size;
    final on = Motion.on(context);
    setState(() {
      _open = true;
      _picked = false;
    });
    if (!on) {
      _t.value = 1;
      _dim.value = 1;
      _settle.value = 1;
      return;
    }
    _t.animateTo(
      1,
      duration: const Duration(milliseconds: 260),
      curve: Motion.easeOutQuart,
    );
    _dim.animateTo(1, duration: Motion.scrimIn);
    _settle.value = 0.97;
    _settle.animateTo(
      1,
      duration: const Duration(milliseconds: 200),
      curve: Motion.standard,
    );
  }

  void _close({bool picked = false}) {
    if (!_open) return;
    setState(() {
      _open = false;
      _picked = picked;
    });
    if (!picked) _focus.requestFocus();
    if (!Motion.on(context)) {
      _t.value = 0;
      _dim.value = 0;
      return;
    }
    _t.animateTo(
      0,
      duration: const Duration(milliseconds: 180),
      curve: Motion.easeOutQuart,
    );
    _dim.animateTo(0, duration: picked ? Motion.scrimIn : Motion.scrimOut);
  }

  void _pick(VoidCallback go) {
    if (!_open) return;
    _close(picked: true);
    go();
  }

  @override
  void dispose() {
    _t.dispose();
    _dim.dispose();
    _settle.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final t = _t.value.clamp(0.0, 1.0);
    final button = Opacity(
      opacity: _shown ? 0 : 1,
      child: Semantics(
        expanded: false,
        excludeSemantics: _shown,
        child: _Pill(
          key: _button,
          focus: _focus,
          onTap: _show,
          child: const _ClosedLabel(),
        ),
      ),
    );
    final scrim = p.scrim.a;
    final dim = _dim.value;
    return PopScope(
      canPop: !_open,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          key: _stack,
          children: [
            Positioned.fill(child: widget.page(button)),
            if (dim > 0)
              Positioned.fill(
                top: MediaQuery.paddingOf(context).top,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: _close,
                  child: Opacity(
                    opacity: _picked
                        ? ((1 - (1 - scrim) / (1 - scrim * (1 - dim))) / scrim)
                              .clamp(0.0, 1.0)
                        : dim,
                    child: ColoredBox(color: p.scrim),
                  ),
                ),
              ),
            if (_shown)
              Positioned(
                left: _anchor.left,
                width: _anchor.width,
                bottom: box.maxHeight - _anchor.bottom,
                child: _pane(context, t),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pane(BuildContext context, double t) {
    final p = RepsilonTheme.of(context);
    final room = math.max(
      _anchor.bottom - MediaQuery.paddingOf(context).top - Space.lg,
      _anchor.height,
    );
    final pad = _panePad * t;
    return Transform.scale(
      scale: _settle.value,
      alignment: Alignment.bottomCenter,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: startOrLog,
        onDismiss: _close,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () {},
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Sizes.pill / 2 + _panePad),
            child: ColoredBox(
              color: p.elevated,
              child: _Grow(
                t: t,
                from: _anchor.height,
                room: room,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: Opacity(
                        opacity: ((t - 0.3) / 0.5).clamp(0.0, 1.0),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(top: Space.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (i, o) in widget.options.indexed)
                                GroupRow(
                                  first: i == 0,
                                  onTap: () => _pick(o.go),
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Txt(o.title, TextStyles.headline),
                                          Txt(
                                            o.hint,
                                            TextStyles.footnote,
                                            color: p.fg2,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.all(pad),
                      child: _Pill(
                        onTap: () => _pick(widget.onPrimary),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            ExcludeSemantics(
                              child: Opacity(
                                opacity: (1 - 2 * t).clamp(0.0, 1.0),
                                child: const _ClosedLabel(),
                              ),
                            ),
                            Opacity(
                              opacity: (2 * t - 1).clamp(0.0, 1.0),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Space.xl,
                                ),
                                child: Txt(
                                  widget.primary,
                                  TextStyles.headline,
                                  color: p.onAccent,
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.onTap,
    required this.child,
    this.focus,
  });

  final VoidCallback onTap;
  final Widget child;
  final FocusNode? focus;

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focus,
    skipTraversal: true,
    child: Pressable(
      onTap: onTap,
      shape: const StadiumBorder(),
      fill: RepsilonTheme.of(context).accent,
      pressedFill: Shades.pressedTint,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.pill),
        child: Center(widthFactor: 1, child: child),
      ),
    ),
  );
}

class _ClosedLabel extends StatelessWidget {
  const _ClosedLabel();

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.xl),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Txt(
              startOrLog,
              TextStyles.headline,
              color: p.onAccent,
              maxLines: 1,
            ),
          ),
          const SizedBox(width: Space.sm),
          Transform.rotate(
            angle: -math.pi / 2,
            child: GlyphIcon(
              Glyph.chevronRight,
              color: p.onAccent,
              size: Sizes.smallGlyph,
            ),
          ),
        ],
      ),
    );
  }
}

/// [child] laid out as tall as it wants, up to [room], shown [from] tall at
/// [t] 0 and whole at 1, its bottom edge fixed.
class _Grow extends SingleChildRenderObjectWidget {
  const _Grow({
    required this.t,
    required this.from,
    required this.room,
    required super.child,
  });

  final double t;
  final double from;
  final double room;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGrow(t, from, room);

  @override
  void updateRenderObject(BuildContext context, _RenderGrow r) => r
    ..t = t
    ..from = from
    ..room = room;
}

class _RenderGrow extends RenderShiftedBox {
  _RenderGrow(this._t, this._from, this._room) : super(null);

  double _t;
  double _from;
  double _room;

  set t(double v) {
    if (v == _t) return;
    _t = v;
    markNeedsLayout();
  }

  set from(double v) {
    if (v == _from) return;
    _from = v;
    markNeedsLayout();
  }

  set room(double v) {
    if (v == _room) return;
    _room = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = child!;
    c.layout(
      BoxConstraints.tightFor(width: constraints.maxWidth)
          .copyWith(minHeight: 0, maxHeight: _room),
      parentUsesSize: true,
    );
    final h = math.min(lerpDouble(_from, c.size.height, _t)!, _room);
    size = constraints.constrain(Size(constraints.maxWidth, h));
    (c.parentData! as BoxParentData).offset = Offset(
      0,
      size.height - c.size.height,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) => context.pushClipRect(
    needsCompositing,
    offset,
    Offset.zero & size,
    super.paint,
  );
}
