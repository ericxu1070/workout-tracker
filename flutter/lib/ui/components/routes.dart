part of '../components.dart';

/// How many overlays hold the swipeable pages around them still; while any
/// does, a drag never slides the page away beneath it.
class PageHolds extends InheritedNotifier<ValueNotifier<int>> {
  const PageHolds({super.key, required super.notifier, required super.child});

  static ValueNotifier<int>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageHolds>()?.notifier;
}

/// A pushed screen: it slides in from the right while the screen under it
/// fades out over the first two thirds, and Back reverses both. [cut] shows
/// it at once, for a screen swapped at its own depth.
class PushRoute<T> extends PageRouteBuilder<T> {
  PushRoute({
    required super.pageBuilder,
    required Duration forward,
    required Duration reverse,
    bool cut = false,
    super.settings,
  }) : super(
         transitionDuration: cut ? Duration.zero : forward,
         reverseTransitionDuration: reverse,
         transitionsBuilder: (context, animation, secondary, child) => _under(
           secondary,
           SlideTransition(
             position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                 .animate(
                   CurvedAnimation(
                     parent: animation,
                     curve: Motion.sheetEase,
                     reverseCurve: Motion.sheetEase.flipped,
                   ),
                 ),
             child: child,
           ),
         ),
       );

  @override
  DelegatedTransitionBuilder? get delegatedTransition => _delegate;

  static Widget? _delegate(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    bool snapshot,
    Widget? child,
  ) => _under(secondary, child ?? const SizedBox.shrink());

  static Widget _under(Animation<double> secondary, Widget child) =>
      FadeTransition(
        opacity: ReverseAnimation(
          CurvedAnimation(
            parent: secondary,
            curve: const Interval(0, 2 / 3, curve: Curves.fastOutSlowIn),
            reverseCurve: Curves.fastOutSlowIn.flipped,
          ),
        ),
        child: child,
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
