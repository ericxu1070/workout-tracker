import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../ui/theme.dart';

/// Where a progress photo sits in the editor's [frameShape] outline, kept
/// beside the photo and never written into it: [zoom] times the
/// size that shows the whole photo, moved by [x] and [y], each from -1 to 1
/// across the room that zoom leaves past the outline's edges.
typedef Framing = ({double x, double y, double zoom});

/// The whole photo, centered: every photo's framing until the user frames
/// it.
const Framing whole = (x: 0.0, y: 0.0, zoom: 1.0);

const maxZoom = 4.0;

/// The shape a photo is framed in, the grid tile's.
const frameShape = Size(3, 4);

Framing wholeFraming(File _) => whole;

/// [f] with its zoom from 1 to [maxZoom] and its pan from -1 to 1.
Framing clampFraming(Framing f) => (
  x: f.x.clamp(-1.0, 1.0),
  y: f.y.clamp(-1.0, 1.0),
  zoom: f.zoom.clamp(1.0, maxZoom),
);

/// Where [f] puts a photo of [image]'s size inside [box], a box of
/// [frameShape].
Rect _inFrame(Size box, Size image, Framing f) {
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

/// The part of a photo of [image]'s size, in its own pixels, that [f]
/// shows in the editor.
Rect framedPart(Size image, Framing f) {
  final r = _inFrame(frameShape, image, f);
  final s = r.width / image.width;
  final shown = r.intersect(Offset.zero & frameShape).shift(-r.topLeft);
  return Rect.fromLTRB(
    shown.left / s,
    shown.top / s,
    shown.right / s,
    shown.bottom / s,
  );
}

/// Where [f] puts a photo of [image]'s size inside [box] of any shape: the
/// [framedPart] fitted whole and centered, moved back where that would
/// leave a gap the photo could fill.
Rect framedRect(Size box, Size image, Framing f) {
  final part = framedPart(image, f);
  final s = math.min(box.width / part.width, box.height / part.height);
  double at(double room, double length, double center) => length <= room
      ? (room - length) / 2
      : (room / 2 - center * s).clamp(room - length, 0.0);
  return Rect.fromLTWH(
    at(box.width, image.width * s, part.center.dx),
    at(box.height, image.height * s, part.center.dy),
    image.width * s,
    image.height * s,
  );
}

/// [f] after a pinch or drag on a [box] of [frameShape] showing a photo of
/// [image]'s size: at [zoom] and moved by [moved].
Framing reframe(Size box, Size image, Framing f, double zoom, Offset moved) {
  zoom = zoom.clamp(1.0, maxZoom);
  final r = _inFrame(box, image, (x: 0, y: 0, zoom: zoom));
  double pan(double was, double by, double room) =>
      room <= 0 ? 0 : was + by * 2 / room;
  return clampFraming((
    x: pan(f.x, moved.dx, r.width - box.width),
    y: pan(f.y, moved.dy, r.height - box.height),
    zoom: zoom,
  ));
}

/// [file] decoded no larger than it is drawn in [box], a tile in physical
/// pixels: placed by [framing], or with null filling the tile. The stored
/// photo keeps its size.
class TileImage extends FileImage {
  TileImage(super.file, this.box, {this.framing})
    : _changed = file.statSync().modified;

  final Size box;
  final Framing? framing;
  final DateTime _changed;

  @override
  ImageStreamCompleter loadImage(FileImage key, ImageDecoderCallback decode) =>
      super.loadImage(
        key,
        (buffer, {getTargetSize}) => decode(
          buffer,
          getTargetSize: (width, height) {
            final image = Size(width.toDouble(), height.toDouble());
            final wide = switch (framing) {
              final f? => framedRect(box, image, f).width,
              null => math.max(box.width, box.height * image.aspectRatio),
            };
            return wide >= width
                ? ui.TargetImageSize(width: width, height: height)
                : ui.TargetImageSize(width: math.max(1, wide.ceil()));
          },
        ),
      );

  @override
  bool operator ==(Object other) =>
      super == other &&
      other is TileImage &&
      other.box == box &&
      other.framing == framing &&
      other._changed == _changed;

  @override
  int get hashCode => Object.hash(super.hashCode, box, framing, _changed);
}

/// Holds one decoded picture, the last one until the next has decoded.
mixin HeldImage<T extends StatefulWidget> on State<T> {
  ImageProvider? _provider;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _info;

  ui.Image? get held => _info?.image;

  /// Holds [image] once it has decoded, at once when it already has, and
  /// calls [onHeld] before it shows.
  void hold(ImageProvider image, VoidCallback onHeld) {
    if (image == _provider) return;
    _provider = image;
    final s = image.resolve(createLocalImageConfiguration(context));
    if (s.key == _stream?.key) return;
    final old = _listener;
    final listener = _listener = ImageStreamListener((info, now) {
      if (!mounted) return info.dispose();
      _info?.dispose();
      _info = info;
      onHeld();
      if (!now) setState(() {});
    }, onError: (_, _) {});
    s.addListener(listener);
    if (old != null) _stream?.removeListener(old);
    _stream = s;
  }

  @override
  void dispose() {
    if (_listener case final l?) _stream?.removeListener(l);
    _info?.dispose();
    super.dispose();
  }
}

/// [file] placed by [framing] in the space it is given, over the fill color
/// where the photo does not reach; decoded as large as it is drawn, or whole
/// when [full].
class FramedPhoto extends StatefulWidget {
  const FramedPhoto(
    this.file, {
    super.key,
    this.framing = whole,
    this.radius = 0,
    this.full = false,
    this.onSize,
  });

  final File file;
  final Framing framing;
  final double radius;
  final bool full;

  /// The photo's size once it is read.
  final ValueChanged<Size>? onSize;

  @override
  State<FramedPhoto> createState() => _FramedPhotoState();
}

class _FramedPhotoState extends State<FramedPhoto> with HeldImage {
  void _resolve(Size box) {
    final file = widget.file;
    final image = widget.full
        ? FileImage(file)
        : TileImage(
            file,
            box * MediaQuery.devicePixelRatioOf(context),
            framing: widget.framing,
          );
    hold(
      image,
      () => widget.onSize?.call(
        Size(held!.width.toDouble(), held!.height.toDouble()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: ColoredBox(
        color: RepsilonTheme.of(context).fill,
        child: LayoutBuilder(
          builder: (context, c) {
            _resolve(c.biggest);
            return Stack(
              fit: StackFit.expand,
              children: [
                if (held case final image?)
                  Positioned.fromRect(
                    rect: framedRect(
                      c.biggest,
                      Size(image.width.toDouble(), image.height.toDouble()),
                      widget.framing,
                    ),
                    child: RawImage(image: image, fit: BoxFit.fill),
                  ),
              ],
            );
          },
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

  Map<CustomSemanticsAction, VoidCallback> _actions(Size box) {
    final image = _image;
    if (image == null) return const {};
    final f = widget.framing;
    final r = _inFrame(box, image, f);
    void to(double zoom, Offset moved) =>
        widget.onChanged(reframe(box, image, f, zoom, moved));
    final step = box.shortestSide / 4;
    return {
      if (f.zoom < maxZoom)
        const CustomSemanticsAction(label: 'Zoom in'): () =>
            to(f.zoom * 1.25, Offset.zero),
      if (f.zoom > 1)
        const CustomSemanticsAction(label: 'Zoom out'): () =>
            to(f.zoom / 1.25, Offset.zero),
      if (r.height > box.height && f.y > -1)
        const CustomSemanticsAction(label: 'Move photo up'): () =>
            to(f.zoom, Offset(0, -step)),
      if (r.height > box.height && f.y < 1)
        const CustomSemanticsAction(label: 'Move photo down'): () =>
            to(f.zoom, Offset(0, step)),
      if (r.width > box.width && f.x > -1)
        const CustomSemanticsAction(label: 'Move photo left'): () =>
            to(f.zoom, Offset(-step, 0)),
      if (r.width > box.width && f.x < 1)
        const CustomSemanticsAction(label: 'Move photo right'): () =>
            to(f.zoom, Offset(step, 0)),
    };
  }

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: frameShape.aspectRatio,
      child: LayoutBuilder(
        builder: (context, c) => Semantics(
          container: true,
          label: 'Framed photo',
          customSemanticsActions: _actions(c.biggest),
          child: GestureDetector(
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
                  borderRadius: const BorderRadius.all(
                    Radius.circular(Radii.lg),
                  ),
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
                full: true,
                onSize: (s) {
                  if (s == _image) return;
                  _image = s;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() {});
                  });
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
