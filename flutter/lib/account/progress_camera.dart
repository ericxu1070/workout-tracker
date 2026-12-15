import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

import '../exercises/library.dart' show filterSheet;
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';

/// The camera behind the progress photo guide: a live [preview] [aspect]
/// wide for each unit of height, held upright, and a [shoot] that hands
/// over the JPEG.
abstract interface class Lens {
  /// Opens the front camera when [front], else the back one; throws when
  /// the phone has none or the camera is not allowed.
  Future<void> open({required bool front});

  /// Whether the phone has both a front and a back camera to flip between.
  Future<bool> canFlip();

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
  Future<bool> canFlip() async {
    final sides = {for (final c in await availableCameras()) c.lensDirection};
    return sides.containsAll([
      CameraLensDirection.front,
      CameraLensDirection.back,
    ]);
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
/// strongest sixteenth.
const outlineShare = 0.0625;

/// How much of the last photo shows over the camera: its image faintly,
/// and its outline lighter than the live view under it (ADR 71).
const ghostOpacity = 0.15;
const outlineOpacity = 0.5;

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
Future<ui.Image?> outlineImage(File photo, {int width = 360}) async {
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
    final rgba = data.buffer.asUint8List();
    final edges = await Isolate.run(() => outlineOf(rgba, w, h));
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

/// The self-timer's choices, in seconds; 0 shoots at once.
const selfTimers = [0, 3, 5, 10];

/// Taking a progress photo that lines up with the last one: the camera's
/// view 3 wide by 4 high across the whole width, with [ghost], the last
/// photo of its category, faintly over it with its outline, and no guide
/// for a category's first photo. The controls lie over it: Back and the
/// self-timer's list at the top, the shutter and, on a phone with a front
/// and a back camera, the flip at the bottom. [onShot] gets the photo;
/// [onBack] leaves without one.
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
  var _flips = false;
  var _timing = false;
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
    widget.lens.canFlip().then(
      (v) => mounted ? setState(() => _flips = v) : null,
      onError: (_) {},
    );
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

  void _pickTimer(int? seconds) {
    _stop();
    setState(() {
      _timer = seconds ?? 0;
      _timing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final pad = MediaQuery.paddingOf(context);
    final ghost = widget.ghost;
    final edges = _edges;
    final timer = _timer == 0 ? 'Timer off' : '$_timer s timer';
    Widget mirrored(Widget child) =>
        _front ? Transform.flip(flipX: true, child: child) : child;
    Widget band(Alignment from, Widget child) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: from,
          end: -from,
          colors: [withAlpha(p.bg, 0.7), withAlpha(p.bg, 0)],
        ),
      ),
      child: child,
    );
    return ColoredBox(
      color: p.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: progressAspect,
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
                      opacity: ghostOpacity,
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
                        opacity: outlineOpacity,
                        child: mirrored(
                          RawImage(
                            image: edges,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                      ),
                  ],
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
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: band(
              Alignment.topCenter,
              Padding(
                padding: EdgeInsets.fromLTRB(
                  Space.lg,
                  pad.top,
                  Space.lg,
                  Space.lg,
                ),
                child: NavRow(
                  onBack: widget.onBack,
                  trailing: Semantics(
                    label: 'Self-timer: ${_timer == 0 ? 'Off' : '$_timer s'}',
                    excludeSemantics: true,
                    button: true,
                    onTap: () => setState(() => _timing = true),
                    child: FilterChip(
                      timer,
                      _timer != 0,
                      () => setState(() => _timing = true),
                      glyph: Glyph.chevronDown,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: band(
              Alignment.bottomCenter,
              Padding(
                padding: EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.lg,
                  Space.lg,
                  Space.lg + pad.bottom,
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final label = _count == null ? 'Take photo' : 'Stop timer';
                    final shutter = PillButton(
                      label,
                      _shutter,
                      primary: _count == null,
                      enabled: _ready,
                      glyph: _count == null ? Glyph.camera : Glyph.x,
                    );
                    if (!_flips) return shutter;
                    final flip = IconButton(
                      Glyph.switchCamera,
                      _front ? 'Use the back camera' : 'Use the front camera',
                      _flip,
                    );
                    final pill =
                        textWidth(context, label, TextStyles.headline) +
                        Sizes.smallGlyph +
                        Space.sm +
                        Space.xl * 2;
                    return pill + Space.md + Sizes.iconButton <= box.maxWidth
                        ? Row(
                            spacing: Space.md,
                            children: [
                              Expanded(child: shutter),
                              flip,
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: Space.sm,
                            children: [
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: flip,
                              ),
                              shutter,
                            ],
                          );
                  },
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _timing,
              onDismiss: () => setState(() => _timing = false),
              children: filterSheet<int>(
                context,
                title: 'Self-timer',
                all: 'Off',
                choices: [
                  for (final s in selfTimers)
                    if (s > 0) (s, '$s s'),
                ],
                set: _timer == 0 ? null : _timer,
                onPick: _pickTimer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
