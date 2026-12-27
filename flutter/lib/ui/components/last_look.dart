part of '../components.dart';

/// [child], and once it is null a picture of its last frame, so a page whose
/// subject is gone still shows as it closes. Only the picture is left: no
/// tap, screen reader action, timer or field of the page can still write.
class LastLook extends StatefulWidget {
  const LastLook({super.key, required this.child});

  final Widget? child;

  @override
  State<LastLook> createState() => _LastLookState();
}

class _LastLookState extends State<LastLook> {
  final _page = GlobalKey();
  ui.Image? _picture;

  @override
  void didUpdateWidget(LastLook old) {
    super.didUpdateWidget(old);
    if (widget.child != null) {
      _picture?.dispose();
      _picture = null;
    } else if (_page.currentContext?.findRenderObject()
        case final _RenderSeen seen) {
      _picture = seen.picture(MediaQuery.devicePixelRatioOf(context));
    }
  }

  @override
  void dispose() {
    _picture?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (widget.child) {
    final child? => _Seen(key: _page, child: child),
    null => SizedBox.expand(
      child: RawImage(image: _picture, fit: BoxFit.fill),
    ),
  };
}

class _Seen extends SingleChildRenderObjectWidget {
  const _Seen({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSeen();
}

class _RenderSeen extends RenderProxyBox {
  @override
  bool get isRepaintBoundary => true;

  /// What it last painted, even with a repaint due, when
  /// [RenderRepaintBoundary.toImageSync] refuses.
  ui.Image? picture(double ratio) => switch (layer) {
    final OffsetLayer seen => seen.toImageSync(
      Offset.zero & size,
      pixelRatio: ratio,
    ),
    _ => null,
  };
}
