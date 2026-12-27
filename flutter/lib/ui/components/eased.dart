part of '../components.dart';

/// [animation] bent by [curve] on its way in and by [back] on its way out.
/// The bend is picked as the motion leaves rest and kept until it rests
/// again, so one turned back half way goes on from where it is; a
/// [CurvedAnimation] made while building picks again at each build and jumps.
/// [straight] leaves it unbent, for a page that follows the finger.
class Eased extends StatefulWidget {
  const Eased({
    super.key,
    required this.animation,
    required this.curve,
    required this.back,
    this.straight = false,
    required this.builder,
    this.child,
  });

  final Animation<double> animation;
  final Curve curve;
  final Curve back;
  final bool straight;
  final Widget Function(Animation<double> eased, Widget? child) builder;
  final Widget? child;

  @override
  State<Eased> createState() => _EasedState();
}

class _EasedState extends State<Eased> {
  late var _bent = _bend();
  late var _straight = widget.straight;
  late var _rested = !widget.animation.isAnimating;

  CurvedAnimation _bend() => CurvedAnimation(
    parent: widget.animation,
    curve: widget.curve,
    reverseCurve: widget.back,
  );

  @override
  void didUpdateWidget(Eased old) {
    super.didUpdateWidget(old);
    if (old.animation != widget.animation) {
      _bent.dispose();
      _bent = _bend();
      _rested = true;
    }
    if (_rested) _straight = widget.straight;
    _rested = !widget.animation.isAnimating;
  }

  @override
  void dispose() {
    _bent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(_straight ? widget.animation : _bent, widget.child);
}
