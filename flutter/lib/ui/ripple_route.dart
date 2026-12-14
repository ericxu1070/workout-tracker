import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import 'theme.dart';

/// A page that opens as a circle growing from [center], in global
/// coordinates, until it covers the screen, and shrinks back into it; the
/// page under it stays still, and the open page is not clipped (ADR 49).
class RippleRoute<T> extends PageRouteBuilder<T> {
  RippleRoute({
    required this.center,
    required super.pageBuilder,
    required Duration forward,
    required Duration reverse,
    super.settings,
  }) : super(
         transitionDuration: forward,
         reverseTransitionDuration: reverse,
         transitionsBuilder: (context, animation, _, child) {
           final grown = CurvedAnimation(
             parent: animation,
             curve: Motion.rippleEase,
             reverseCurve: Motion.rippleEase.flipped,
           );
           return AnimatedBuilder(
             animation: animation,
             builder: (context, page) => ClipOval(
               clipBehavior: animation.isCompleted ? Clip.none : Clip.antiAlias,
               clipper: _Circle(center, grown),
               child: page,
             ),
             child: RepaintBoundary(child: child),
           );
         },
       );

  final Offset center;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => _still;

  static Widget? _still(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    bool snapshot,
    Widget? child,
  ) => child;
}

class _Circle extends CustomClipper<Rect> {
  _Circle(this.center, this.grown) : super(reclip: grown);

  final Offset center;
  final Animation<double> grown;

  @override
  Rect getClip(Size size) {
    final full = [
      Offset.zero,
      size.topRight(Offset.zero),
      size.bottomLeft(Offset.zero),
      size.bottomRight(Offset.zero),
    ].map((c) => (c - center).distance).reduce(math.max);
    return Rect.fromCircle(
      center: center,
      radius: lerpDouble(Sizes.bubble / 2, full, grown.value)!,
    );
  }

  @override
  bool shouldReclip(_Circle old) => old.center != center || old.grown != grown;
}
