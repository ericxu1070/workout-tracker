import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../ui/theme.dart';

/// Where a progress photo sits in its tile, kept beside the photo and never
/// written into it (ADR 104): [zoom] times the size that shows the whole
/// photo, moved by [x] and [y], each from -1 to 1 across the room that zoom
/// leaves past the tile's edges.
typedef Framing = ({double x, double y, double zoom});

/// The whole photo, centered: every photo's framing until the user frames
/// it.
const Framing whole = (x: 0.0, y: 0.0, zoom: 1.0);

const maxZoom = 4.0;

Framing wholeFraming(File _) => whole;

/// [f] with its zoom from 1 to [maxZoom] and its pan from -1 to 1.
Framing clampFraming(Framing f) => (
  x: f.x.clamp(-1.0, 1.0),
  y: f.y.clamp(-1.0, 1.0),
  zoom: f.zoom.clamp(1.0, maxZoom),
);

/// Where [f] puts a photo of [image]'s size inside [box].
Rect framedRect(Size box, Size image, Framing f) {
  final s =
      math.min(box.width / image.width, box.height / image.height) * f.zoom;
  final w = image.width * s;
  final h = image.height * s;
  return Rect.fromLTWH(
    (box.width - w) / 2 + f.x * math.max(0, w - box.width) / 2,
    (box.height - h) / 2 + f.y * math.max(0, h - box.height) / 2,
    w,
    h,
  );
}

/// [f] after a pinch or drag on a [box] showing a photo of [image]'s size:
/// at [zoom] and moved by [moved].
Framing reframe(Size box, Size image, Framing f, double zoom, Offset moved) {
  zoom = zoom.clamp(1.0, maxZoom);
  final r = framedRect(box, image, (x: 0, y: 0, zoom: zoom));
  double pan(double was, double by, double room) =>
      room <= 0 ? 0 : was + by * 2 / room;
  return clampFraming((
    x: pan(f.x, moved.dx, r.width - box.width),
    y: pan(f.y, moved.dy, r.height - box.height),
    zoom: zoom,
  ));
}

/// [file] placed by [framing] in the space it is given, over the fill color
/// where the photo does not reach.
class FramedPhoto extends StatefulWidget {
  const FramedPhoto(
    this.file, {
    super.key,
    this.framing = whole,
    this.radius = 0,
    this.onSize,
  });

  final File file;
  final Framing framing;
  final double radius;

  /// The photo's size once it is read.
  final ValueChanged<Size>? onSize;

  @override
  State<FramedPhoto> createState() => _FramedPhotoState();
}

class _FramedPhotoState extends State<FramedPhoto> {
  ImageStream? _stream;
  ImageInfo? _info;
  late final _listener = ImageStreamListener((info, _) {
    if (!mounted) return info.dispose();
    setState(() {
      _info?.dispose();
      _info = info;
    });
    widget.onSize?.call(
      Size(info.image.width.toDouble(), info.image.height.toDouble()),
    );
  }, onError: (_, _) {});

  void _resolve() {
    final s = FileImage(widget.file)
        .resolve(createLocalImageConfiguration(context));
    if (s.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = s..addListener(_listener);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(FramedPhoto old) {
    super.didUpdateWidget(old);
    if (old.file.path != widget.file.path) _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _info?.image;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: ColoredBox(
        color: RepsilonTheme.of(context).fill,
        child: LayoutBuilder(
          builder: (context, c) => Stack(
            fit: StackFit.expand,
            children: [
              if (image != null)
                Positioned.fromRect(
                  rect: framedRect(
                    c.biggest,
                    Size(image.width.toDouble(), image.height.toDouble()),
                    widget.framing,
                  ),
                  child: RawImage(image: image, fit: BoxFit.fill),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Frames [file] in a 3:4 tile's outline: a pinch zooms, a drag moves it.
class FrameEditor extends StatefulWidget {
  const FrameEditor(
    this.file,
    this.framing, {
    super.key,
    required this.onChanged,
  });

  final File file;
  final Framing framing;
  final ValueChanged<Framing> onChanged;

  @override
  State<FrameEditor> createState() => _FrameEditorState();
}

class _FrameEditorState extends State<FrameEditor> {
  Size? _image;
  var _zoom = 1.0;

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: 3 / 4,
      child: LayoutBuilder(
        builder: (context, c) => GestureDetector(
          onScaleStart: (_) => _zoom = widget.framing.zoom,
          onScaleUpdate: (d) {
            if (_image case final image?) {
              widget.onChanged(
                reframe(
                  c.biggest,
                  image,
                  widget.framing,
                  _zoom * d.scale,
                  d.focalPointDelta,
                ),
              );
            }
          },
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: ShapeDecoration(
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radius.circular(Radii.lg)),
                side: BorderSide(
                  color: RepsilonTheme.of(context).accent,
                  width: Sizes.focusRing,
                ),
              ),
            ),
            child: FramedPhoto(
              widget.file,
              framing: widget.framing,
              radius: Radii.lg,
              onSize: (s) => _image = s,
            ),
          ),
        ),
      ),
    ),
  );
}
