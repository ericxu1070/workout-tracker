import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/theme.dart';

class RowZoomRoute extends PageRouteBuilder<void> with EdgeBack<void> {
  RowZoomRoute({
    required this.row,
    required super.pageBuilder,
    required BuildContext context,
    super.settings,
  }) : super(
         transitionDuration: Motion.of(context, Motion.sheetIn),
         reverseTransitionDuration: Motion.of(context, Motion.sheetIn),
       );

  final GlobalKey row;
  final figure = GlobalKey();
  final leaving = ValueNotifier(false);
  late final _back = _Back(this);

  static const tolerance = Tolerance(distance: 0.01, velocity: 0.625);
  static const fadeEnd = 3 / 10;
  static const dim = 1 / 5;
  static const inset = 3 / 40;
  static const titleStart = 4 / 10;

  @override
  void onEdgeBack(bool leaving) => this.leaving.value = leaving;

  @override
  void install() {
    super.install();
    WidgetsBinding.instance.addObserver(_back);
  }

  @override
  bool didPop(void result) {
    final popped = super.didPop(result);
    if (popped) leaving.value = true;
    return popped;
  }

  @override
  void dispose() {
    leaving.dispose();
    WidgetsBinding.instance.removeObserver(_back);
    super.dispose();
  }

  @override
  Simulation? createSimulation({required bool forward}) =>
      transitionDuration == Duration.zero || (!forward && popGestureInProgress)
      ? null
      : SpringSimulation(
          Motion.zoom,
          controller!.value,
          forward ? 1 : 0,
          0,
          snapToEnd: true,
          tolerance: tolerance,
        );

  @override
  DelegatedTransitionBuilder get delegatedTransition => _still;

  static Widget? _still(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    bool snapshot,
    Widget? child,
  ) => child;

  Rect _source(Rect whole) {
    final box = row.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.attached && box.hasSize) {
      final bounds = MatrixUtils.transformRect(
        box.getTransformTo(navigator!.overlay!.context.findRenderObject()),
        Offset.zero & box.size,
      );
      if (!bounds.isEmpty && whole.overlaps(bounds)) return bounds;
    }
    return Rect.fromCenter(
      center: whole.center,
      width: whole.width * (1 - 2 * inset),
      height: whole.height * (1 - 2 * inset),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return LayoutBuilder(
      builder: (context, box) {
        final whole = Offset.zero & box.biggest;
        return AnimatedBuilder(
          animation: animation,
          child: edgeBack(child),
          builder: (context, page) {
            final p = animation.value;
            final frame = p == 1 ? whole : Rect.lerp(_source(whole), whole, p)!;
            return ColoredBox(
              color: Color.fromRGBO(0, 0, 0, dim * p),
              child: ClipRRect(
                clipBehavior: p == 1 ? Clip.none : Clip.antiAlias,
                clipper: _Frame(frame, p),
                child: Transform(
                  transform: Matrix4.identity()
                    ..translateByDouble(frame.left, frame.top, 0, 1)
                    ..scaleByDouble(
                      frame.width / whole.width,
                      frame.width / whole.width,
                      1,
                      1,
                    ),
                  child: Opacity(
                    opacity: (p / fadeEnd).clamp(0, 1),
                    child: page,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Frame extends CustomClipper<RRect> {
  const _Frame(this.frame, this.p);
  final Rect frame;
  final double p;
  @override
  RRect getClip(Size size) =>
      RRect.fromRectAndRadius(frame, Radius.circular(Radii.lg * (1 - p)));
  @override
  bool shouldReclip(_Frame old) => old.frame != frame || old.p != p;
}

class _Back with WidgetsBindingObserver {
  _Back(this.route);
  final RowZoomRoute route;

  @override
  bool handleStartBackGesture(PredictiveBackEvent event) {
    if (event.isButtonEvent ||
        !route.isCurrent ||
        !route.popGestureEnabled ||
        route.transitionDuration == Duration.zero) {
      return false;
    }
    route.leaving.value = true;
    route.handleStartBackGesture(progress: 1 - event.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent event) =>
      route.handleUpdateBackGestureProgress(progress: 1 - event.progress);

  @override
  void handleCancelBackGesture() {
    route.handleUpdateBackGestureProgress(progress: 1);
    route.leaving.value = false;
    route.handleCancelBackGesture();
  }

  @override
  void handleCommitBackGesture() {
    final nav = route.navigator;
    if (route.isCurrent) nav?.pop();
    nav?.didStopUserGesture();
  }
}

Widget sharedFigure(GlobalKey? row, Widget child) => row == null
    ? child
    : Hero(
        tag: row,
        curve: Curves.linear,
        transitionOnUserGestures: true,
        flightShuttleBuilder: (_, _, direction, from, to) {
          final page = direction == HeroFlightDirection.push ? to : from;
          return (page.widget as Hero).child;
        },
        createRectTween: (begin, end) => RectTween(begin: begin, end: end),
        child: child,
      );

Widget liftName(RowZoomRoute? route, Widget child) => route == null
    ? child
    : FadeTransition(
        opacity: route.animation!.drive(
          CurveTween(
            curve: const Interval(
              RowZoomRoute.titleStart,
              RowZoomRoute.titleStart + RowZoomRoute.fadeEnd,
            ),
          ),
        ),
        child: child,
      );
