import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// The camera behind the progress photo guide: a live [preview] [aspect]
/// wide for each unit of height, held upright, and a [shoot] that hands
/// over the JPEG.
abstract interface class Lens {
  /// Opens the front camera when [front], else the back one; throws when
  /// the phone has none or the camera is not allowed.
  Future<void> open({required bool front});

  double get aspect;

  Widget preview();

  Future<File> shoot();

  Future<void> close();
}

/// The phone's cameras through the `camera` plugin, with no sound.
final class PluginLens implements Lens {
  CameraController? _camera;

  @override
  Future<void> open({required bool front}) async {
    await close();
    final want = front ? CameraLensDirection.front : CameraLensDirection.back;
    final all = await availableCameras();
    final camera = CameraController(
      all.firstWhere((c) => c.lensDirection == want, orElse: () => all.first),
      ResolutionPreset.veryHigh,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );
    _camera = camera;
    await camera.initialize();
  }

  @override
  double get aspect => 1 / (_camera?.value.aspectRatio ?? 4 / 3);

  @override
  Widget preview() => switch (_camera) {
    final c? when c.value.isInitialized => CameraPreview(c),
    _ => const SizedBox.expand(),
  };

  @override
  Future<File> shoot() async => File((await _camera!.takePicture()).path);

  @override
  Future<void> close() async {
    final c = _camera;
    _camera = null;
    await c?.dispose();
  }
}

/// The shape every progress photo is framed in, cropped to fill it: the
/// camera's view and its guide, the timelapse and its video
/// (`Timelapse.kt`), so photos lined up in one overlap in the others.
const progressAspect = 3 / 4;

/// The share of a photo's edge strengths that the outline keeps: the
/// strongest eighth.
const outlineShare = 0.125;

/// [rgba]'s edges, [width] by [height]: white where the Sobel gradient of
/// its brightness is among the strongest [outlineShare], clear elsewhere,
/// so the last photo's outline lies over the camera.
Uint8List outlineOf(Uint8List rgba, int width, int height) {
  final lum = Float64List(width * height);
  for (var i = 0; i < lum.length; i++) {
    lum[i] =
        0.299 * rgba[i * 4] + 0.587 * rgba[i * 4 + 1] + 0.114 * rgba[i * 4 + 2];
  }
  final mag = Float64List(width * height);
  double at(int x, int y) =>
      lum[y.clamp(0, height - 1) * width + x.clamp(0, width - 1)];
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final gx =
          at(x + 1, y - 1) +
          2 * at(x + 1, y) +
          at(x + 1, y + 1) -
          at(x - 1, y - 1) -
          2 * at(x - 1, y) -
          at(x - 1, y + 1);
      final gy =
          at(x - 1, y + 1) +
          2 * at(x, y + 1) +
          at(x + 1, y + 1) -
          at(x - 1, y - 1) -
          2 * at(x, y - 1) -
          at(x + 1, y - 1);
      mag[y * width + x] = math.sqrt(gx * gx + gy * gy);
    }
  }
  final sorted = Float64List.fromList(mag)..sort();
  final cut = math.max(
    sorted[((1 - outlineShare) * (sorted.length - 1)).round()],
    64.0,
  );
  final out = Uint8List(width * height * 4);
  for (var i = 0; i < mag.length; i++) {
    if (mag[i] < cut) continue;
    out.fillRange(i * 4, i * 4 + 4, 255);
  }
  return out;
}

/// [photo]'s outline ([outlineOf]) at [width] pixels across, or null when
/// it cannot be read.
Future<ui.Image?> outlineImage(File photo, {int width = 180}) async {
  try {
    final codec = await ui.instantiateImageCodec(
      await photo.readAsBytes(),
      targetWidth: width,
    );
    final frame = (await codec.getNextFrame()).image;
    final (w, h) = (frame.width, frame.height);
    final data = await frame.toByteData();
    frame.dispose();
    if (data == null) return null;
    final edges = outlineOf(data.buffer.asUint8List(), w, h);
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      edges,
      w,
      h,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return await done.future;
  } on Object {
    return null;
  }
}

/// A plain standing figure, facing the camera with its arms a little out,
/// in a box 3 wide by 4 high: the guide before there is a photo to line up
/// with.
Path bodyOutline(Size s) {
  final (w, h) = (s.width, s.height);
  Offset p(double x, double y) => Offset(w * x, h * y);
  final body = Path()
    ..moveTo(w * 0.5, h * 0.215)
    ..lineTo(w * 0.455, h * 0.225)
    ..quadraticBezierTo(w * 0.36, h * 0.235, w * 0.335, h * 0.27)
    ..quadraticBezierTo(w * 0.31, h * 0.36, w * 0.285, h * 0.5)
    ..lineTo(w * 0.265, h * 0.555)
    ..quadraticBezierTo(w * 0.265, h * 0.575, w * 0.285, h * 0.57)
    ..lineTo(w * 0.32, h * 0.505)
    ..quadraticBezierTo(w * 0.345, h * 0.4, w * 0.365, h * 0.33)
    ..quadraticBezierTo(w * 0.37, h * 0.42, w * 0.375, h * 0.5)
    ..quadraticBezierTo(w * 0.37, h * 0.53, w * 0.385, h * 0.57)
    ..quadraticBezierTo(w * 0.385, h * 0.75, w * 0.405, h * 0.9)
    ..lineTo(w * 0.395, h * 0.93)
    ..lineTo(w * 0.465, h * 0.93)
    ..lineTo(w * 0.47, h * 0.9)
    ..quadraticBezierTo(w * 0.48, h * 0.75, w * 0.49, h * 0.6)
    ..lineTo(w * 0.5, h * 0.585);
  final mirror = Matrix4.identity()
    ..translateByDouble(w, 0, 0, 1)
    ..scaleByDouble(-1, 1, 1, 1);
  final right = body.transform(mirror.storage);
  return Path()
    ..addOval(
      Rect.fromCenter(center: p(0.5, 0.15), width: w * 0.14, height: h * 0.12),
    )
    ..moveTo(w * 0.475, h * 0.205)
    ..lineTo(w * 0.475, h * 0.225)
    ..moveTo(w * 0.525, h * 0.205)
    ..lineTo(w * 0.525, h * 0.225)
    ..addPath(body, Offset.zero)
    ..addPath(right, Offset.zero);
}

/// [bodyOutline] stroked in [color] at the glyphs' weight.
class BodyOutline extends CustomPainter {
  const BodyOutline(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    bodyOutline(size),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = Sizes.glyphStroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round,
  );

  @override
  bool shouldRepaint(BodyOutline old) => old.color != color;
}

/// The self-timer's choices, in seconds; 0 shoots at once.
const selfTimers = [0, 3, 10];

/// Taking a progress photo that lines up with the last one: the camera's
/// view 3 wide by 4 high, with [ghost] over it at 30% and its outline, or a
/// plain standing figure where there is no photo yet. The camera flips
/// between back and front, and the shutter can wait 3 or 10 seconds.
/// [onShot] gets the photo; [onBack] leaves without one.
class CameraView extends StatefulWidget {
  const CameraView({
    super.key,
    required this.lens,
    required this.ghost,
    required this.onShot,
    required this.onBack,
    this.outline = outlineImage,
  });

  final Lens lens;
  final File? ghost;
  final ValueChanged<File> onShot;
  final VoidCallback onBack;
  final Future<ui.Image?> Function(File photo) outline;

  @override
  State<CameraView> createState() => _CameraViewState();
}

class _CameraViewState extends State<CameraView> {
  var _front = false;
  var _ready = false;
  var _failed = false;
  var _timer = 0;
  int? _count;
  Timer? _tick;
  ui.Image? _edges;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _open();
    if (widget.ghost case final g?) {
      widget.outline(g).then((e) {
        if (mounted) {
          setState(() => _edges = e);
        } else {
          e?.dispose();
        }
      });
    }
    _life = AppLifecycleListener(
      onHide: () {
        _stop();
        setState(() => _ready = false);
        widget.lens.close();
      },
      onShow: _open,
    );
  }

  @override
  void dispose() {
    _life.dispose();
    _tick?.cancel();
    _edges?.dispose();
    widget.lens.close();
    super.dispose();
  }

  Future<void> _open() async {
    setState(() {
      _ready = false;
      _failed = false;
    });
    try {
      await widget.lens.open(front: _front);
      if (mounted) setState(() => _ready = true);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _flip() {
    _stop();
    _front = !_front;
    _open();
  }

  void _stop() {
    _tick?.cancel();
    _tick = null;
    if (_count != null) setState(() => _count = null);
  }

  void _shutter() {
    if (_count != null) return _stop();
    if (_timer == 0) {
      _shoot();
      return;
    }
    setState(() => _count = _timer);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final left = _count! - 1;
      if (left > 0) return setState(() => _count = left);
      _stop();
      _shoot();
    });
  }

  Future<void> _shoot() async {
    try {
      final shot = await widget.lens.shoot();
      if (mounted) widget.onShot(shot);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final pad = MediaQuery.paddingOf(context);
    final ghost = widget.ghost;
    final edges = _edges;
    Widget mirrored(Widget child) =>
        _front ? Transform.flip(flipX: true, child: child) : child;
    return ColoredBox(
      color: p.bg,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          pad.top,
          Space.lg,
          Space.lg + pad.bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.md,
          children: [
            NavRow(
              onBack: widget.onBack,
              trailing: IconButton(
                Glyph.camera,
                _front ? 'Use the back camera' : 'Use the front camera',
                _flip,
              ),
            ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: progressAspect,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.lg),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const ColoredBox(color: Shades.black),
                        if (_ready)
                          FittedBox(
                            fit: BoxFit.cover,
                            clipBehavior: Clip.hardEdge,
                            child: SizedBox(
                              width: 300,
                              height: 300 / widget.lens.aspect,
                              child: widget.lens.preview(),
                            ),
                          ),
                        if (ghost != null) ...[
                          Opacity(
                            opacity: 0.3,
                            child: mirrored(
                              Image.file(
                                ghost,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                                semanticLabel: 'Last progress photo',
                              ),
                            ),
                          ),
                          if (edges != null)
                            Opacity(
                              opacity: 0.8,
                              child: mirrored(
                                RawImage(
                                  image: edges,
                                  fit: BoxFit.cover,
                                  filterQuality: FilterQuality.medium,
                                ),
                              ),
                            ),
                        ] else
                          Semantics(
                            label: 'Body outline',
                            image: true,
                            child: CustomPaint(
                              painter: BodyOutline(
                                withAlpha(Shades.white, 0.8),
                              ),
                            ),
                          ),
                        if (_count case final n?)
                          Center(
                            child: Txt(
                              '$n',
                              TextStyles.tabularOf(TextStyles.largeTitle),
                              color: Shades.white,
                            ),
                          ),
                        if (_failed)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.all(Space.lg),
                              child: Txt(
                                'The camera could not start. Allow it in '
                                "the phone's settings, or choose a photo "
                                'instead.',
                                TextStyles.body,
                                color: Shades.white,
                                align: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            ChipRows(
              [for (final s in selfTimers) s == 0 ? 'No timer' : '$s s timer'],
              selfTimers.indexOf(_timer),
              (i) {
                _stop();
                setState(() => _timer = selfTimers[i]);
              },
            ),
            PillButton(
              _count == null ? 'Take photo' : 'Stop timer',
              _shutter,
              primary: _count == null,
              enabled: _ready,
              glyph: _count == null ? Glyph.camera : Glyph.x,
            ),
          ],
        ),
      ),
    );
  }
}
