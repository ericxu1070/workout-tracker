part of '../components.dart';

/// How many overlays hold the swipeable pages around them still; while any
/// does, a drag never slides the page away beneath it.
class PageHolds extends InheritedNotifier<ValueNotifier<int>> {
  const PageHolds({super.key, required super.notifier, required super.child});

  static ValueNotifier<int>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageHolds>()?.notifier;
}

/// On iOS, a drag in from the left edge goes back. The page follows the
/// finger when nothing holds it open, and the route's transition should then
/// follow [animation] unbent ([popGestureInProgress]). A page that answers Back
/// itself gets that Back when the drag ends.
///
/// The page also stays in place while another opens or closes over it, faded
/// by [under]: every page route must share one [delegatedTransition], or
/// Flutter moves the page below to a new parent and builds all of it again.
mixin EdgeBack<T> on PageRoute<T> {
  var _fades = false;

  @override
  DelegatedTransitionBuilder get delegatedTransition => _inPlace;

  static Widget? _inPlace(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    bool snapshot,
    Widget? child,
  ) => child;

  @override
  void didChangeNext(Route<dynamic>? nextRoute) {
    _fades = nextRoute is PushRoute;
    super.didChangeNext(nextRoute);
  }

  @override
  void didPopNext(Route<dynamic> nextRoute) {
    _fades = nextRoute is PushRoute;
    super.didPopNext(nextRoute);
  }

  /// A page opened before the user turned motion off still leaves at once.
  @override
  bool didPop(T? result) {
    if (!Motion.on(navigator!.context)) {
      controller!.reverseDuration = Duration.zero;
    }
    return super.didPop(result);
  }

  /// [child] fading out as a [PushRoute] slides over it, and still under any
  /// other page.
  Widget under(
    BuildContext context,
    Animation<double> secondary,
    Widget child,
  ) => FadeTransition(
    opacity: ReverseAnimation(
      !_fades
          ? kAlwaysDismissedAnimation
          : Navigator.of(context).userGestureInProgress
          ? secondary
          : CurvedAnimation(
              parent: secondary,
              curve: const Interval(0, 2 / 3, curve: Curves.fastOutSlowIn),
              reverseCurve: Curves.fastOutSlowIn.flipped,
            ),
    ),
    child: child,
  );

  static const _edge = 20.0;
  static const _fling = 1.0;
  static const _settle = Duration(milliseconds: 350);

  void onEdgeBack(bool leaving) {}

  Widget edgeBack(Widget child) =>
      defaultTargetPlatform == TargetPlatform.iOS && !isFirst
      ? _EdgeDrag(route: this, child: child)
      : child;

  bool get _follows =>
      popGestureEnabled &&
      reverseTransitionDuration > Duration.zero &&
      Motion.on(navigator!.context);

  void _start() {
    onEdgeBack(true);
    navigator!.didStartUserGesture();
  }

  void _move(double at) => controller!.value = 1 - at;

  void _end(bool back) {
    final nav = navigator!;
    final c = controller!;
    if (isCurrent ? back : !isActive) {
      if (isCurrent) nav.pop();
      if (c.isAnimating) {
        c.animateBack(
          0,
          duration: _settle,
          curve: Curves.fastEaseInToSlowEaseOut,
        );
      }
    } else {
      onEdgeBack(false);
      c.animateTo(1, duration: _settle, curve: Curves.fastEaseInToSlowEaseOut);
    }
    if (!c.isAnimating) return nav.didStopUserGesture();
    late final AnimationStatusListener done;
    done = (_) {
      nav.didStopUserGesture();
      c.removeStatusListener(done);
    };
    c.addStatusListener(done);
  }
}

class _EdgeDrag extends StatefulWidget {
  const _EdgeDrag({required this.route, required this.child});

  final EdgeBack<dynamic> route;
  final Widget child;

  @override
  State<_EdgeDrag> createState() => _EdgeDragState();
}

class _EdgeDragState extends State<_EdgeDrag> {
  late final _drag = HorizontalDragGestureRecognizer(debugOwner: this)
    ..onStart = _start
    ..onUpdate = _update
    ..onEnd = ((d) => _end(d.velocity.pixelsPerSecond.dx / context.size!.width))
    ..onCancel = (() => _end(0));

  double? _at;
  bool _follows = false;

  void _start(DragStartDetails _) {
    _at = 0;
    _follows = widget.route._follows;
    if (_follows) widget.route._start();
  }

  void _update(DragUpdateDetails d) {
    _at = _at! + d.primaryDelta! / context.size!.width;
    if (_follows && widget.route.isCurrent) {
      widget.route._move(_at!);
    }
  }

  void _end(double velocity) {
    final at = _at;
    if (at == null) return;
    _at = null;
    final back = velocity.abs() >= EdgeBack._fling ? velocity > 0 : at > 0.5;
    if (_follows) {
      widget.route._end(back);
    } else if (back) {
      widget.route.navigator?.maybePop();
    }
  }

  void _down(PointerDownEvent e) {
    if (widget.route.isCurrent && widget.route.animation!.isCompleted) {
      _drag.addPointer(e);
    }
  }

  @override
  void dispose() {
    _drag.dispose();
    if (_at != null && _follows) {
      final nav = widget.route.navigator;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (nav?.mounted ?? false) nav!.didStopUserGesture();
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      widget.child,
      Positioned(
        left: 0,
        top: 0,
        bottom: 0,
        width: math.max(EdgeBack._edge, MediaQuery.paddingOf(context).left),
        child: Listener(
          onPointerDown: _down,
          behavior: HitTestBehavior.translucent,
        ),
      ),
    ],
  );
}

/// A pushed screen: it slides in from the right while the screen under it
/// fades out over the first two thirds, and Back reverses both. [cut] shows
/// it at once, for a screen swapped at its own depth.
class PushRoute<T> extends PageRouteBuilder<T> with EdgeBack<T> {
  PushRoute({
    required super.pageBuilder,
    required Duration forward,
    required Duration reverse,
    bool cut = false,
    super.settings,
  }) : super(
         transitionDuration: cut ? Duration.zero : forward,
         reverseTransitionDuration: reverse,
       );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => under(
    context,
    secondaryAnimation,
    SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(
        popGestureInProgress
            ? animation
            : CurvedAnimation(
                parent: animation,
                curve: Motion.sheetEase,
                reverseCurve: Motion.sheetEase.flipped,
              ),
      ),
      child: edgeBack(child),
    ),
  );
}

/// Page physics that settle a swipe on [Motion.pages].
class SpringPages extends PageScrollPhysics {
  const SpringPages({super.parent});

  @override
  SpringPages applyTo(ScrollPhysics? ancestor) =>
      SpringPages(parent: buildParent(ancestor));

  @override
  SpringDescription get spring => Motion.pages;

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final sim = super.createBallisticSimulation(position, velocity);
    if (sim is! ScrollSpringSimulation ||
        (velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return sim;
    }
    final tolerance = toleranceFor(position);
    final page =
        position.pixels / position.viewportDimension +
        (velocity < -tolerance.velocity
            ? -0.5
            : velocity > tolerance.velocity
            ? 0.5
            : 0);
    final target = page.roundToDouble() * position.viewportDimension;
    if (target > position.minScrollExtent &&
        target < position.maxScrollExtent) {
      return sim;
    }
    return ScrollSpringSimulation(
      Motion.pagesEdge,
      position.pixels,
      target,
      landingSpeed(Motion.pagesEdge, position.pixels - target, velocity),
      tolerance: tolerance,
    );
  }
}

/// A horizontal drag that a closed row claims only when it heads left, so a
/// rightward drag stays with the pages around it.
class _LeftDrag extends HorizontalDragGestureRecognizer {
  _LeftDrag(this.open);

  final bool Function() open;
  double _dx = 0;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _dx = 0;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) _dx += event.delta.dx;
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      (open() || _dx < 0) &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      );
}
