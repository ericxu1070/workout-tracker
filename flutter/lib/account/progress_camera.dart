import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'film.dart';

/// The camera behind the progress photo guide: a live [preview] [aspect]
/// wide for each unit of height, held upright, and a [shoot] that hands
/// over the JPEG.
abstract interface class Lens {
  /// Opens the front camera when [front], else the back one; throws when
  /// the phone has none or the camera is not allowed. The flash is off.
  /// False when a later [open] or [close] came first: this one opened nothing.
  Future<bool> open({required bool front});

  /// Whether the open camera has a flash [flash] can turn on.
  bool get hasFlash;

  /// Fires the flash with each photo when [on], until the next [open].
  Future<void> flash(bool on);

  /// Whether the open camera's flash is on.
  bool get lit;

  /// Whether the phone has both a front and a back camera to flip between.
  Future<bool> canFlip();

  double get aspect;

  Widget preview();

  Future<File> shoot();

  Future<void> close();
}

/// The phone's cameras through the `camera` plugin, with no sound.
final class PluginLens implements Lens {
  /// The lens opened last. Closing any camera on Android closes them all, so
  /// another page's must be closed before this one opens, never after.
  static PluginLens? _last;

  /// The cameras still closing, of any lens: the next one opens after them.
  static Future<void> _closing = Future.value();

  /// Counts each [open] and [close], so an [open] under way sees a later one.
  var _turn = 0;

  CameraController? _camera;
  Future<XFile>? _shot;

  @override
  var hasFlash = false;

  @override
  Future<bool> open({required bool front}) async {
    final turn = ++_turn;
    final before = _last;
    _last = this;
    try {
      if (before != this) await before?.close();
      await _shut();
      final want = front ? CameraLensDirection.front : CameraLensDirection.back;
      final all = await availableCameras();
      if (turn != _turn) return false;
      final camera = CameraController(
        all.firstWhere((c) => c.lensDirection == want, orElse: () => all.first),
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      _camera = camera;
      await camera.initialize();
      if (turn != _turn) return false;
      // The plugin starts a camera that has a flash on auto. On iOS it refuses
      // any flash mode, off too, for a camera without one.
      // shortcut: the plugin cannot say on Android, so only the back camera
      // counts; ask CameraCharacteristics if a phone without one turns up.
      var flash = !Platform.isAndroid || !front;
      try {
        await camera.setFlashMode(FlashMode.off);
      } on CameraException {
        flash = false;
      }
      if (turn != _turn) return false;
      hasFlash = flash;
      return true;
    } on Object {
      if (turn != _turn) return false;
      rethrow;
    }
  }

  @override
  Future<void> flash(bool on) =>
      _camera!.setFlashMode(on ? FlashMode.always : FlashMode.off);

  @override
  bool get lit => _camera?.value.flashMode == FlashMode.always;

  @override
  Future<bool> canFlip() async {
    final sides = {for (final c in await availableCameras()) c.lensDirection};
    return sides.containsAll([
      CameraLensDirection.front,
      CameraLensDirection.back,
    ]);
  }

  @override
  double get aspect => switch (_camera?.value) {
    final v? when v.isInitialized => 1 / v.aspectRatio,
    _ => 3 / 4,
  };

  @override
  Widget preview() => switch (_camera) {
    final c? when c.value.isInitialized => CameraPreview(c),
    _ => const SizedBox.expand(),
  };

  @override
  Future<File> shoot() async {
    final shot = _shot = _camera!.takePicture();
    return File((await shot).path);
  }

  @override
  Future<void> close() {
    _turn++;
    return _shut();
  }

  /// Closes the open camera once a photo being taken is done.
  Future<void> _shut() {
    final (c, shot) = (_camera, _shot);
    _camera = null;
    final done = _closing.then((_) async {
      await shot
          ?.then<void>((_) {}, onError: (_) {})
          .timeout(const Duration(seconds: 3), onTimeout: () {});
      await c?.dispose();
    });
    _closing = done.then((_) {}, onError: (_) {});
    return done;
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
/// and its outline lighter than the live view under it.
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
/// view where the page shows its photo ([FilmFrame]), with [ghost], the last
/// photo of its category, faintly over it with its outline, and no guide
/// for a category's first photo. Under it are the flash, off until it is
/// turned on, on a camera that has one, the self-timer, [strip], and
/// the shutter between the library and, on a phone with a front and a back
/// camera, the flip. [onShot] gets the photo; [onBack] leaves without one.
class CameraView extends StatefulWidget {
  const CameraView({
    super.key,
    required this.lens,
    required this.ghost,
    required this.onShot,
    required this.onLibrary,
    required this.onBack,
    required this.title,
    this.strip,
    this.outline = outlineImage,
  });

  final Lens lens;
  final File? ghost;
  final ValueChanged<File> onShot;
  final VoidCallback onLibrary;
  final VoidCallback onBack;
  final String title;
  final Widget? strip;
  final Future<ui.Image?> Function(File photo) outline;

  @override
  State<CameraView> createState() => _CameraViewState();
}

class _CameraViewState extends State<CameraView> {
  var _front = false;
  var _flips = false;
  var _ready = false;
  var _failed = false;
  var _timer = 0;
  int? _count;
  Timer? _tick;
  ui.Image? _edges;
  var _covered = false;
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
      onShow: () {
        if (!_covered) _open();
      },
    );
  }

  /// A page over this one may have taken the camera, so it opens again.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = !(ModalRoute.isCurrentOf(context) ?? true);
    if (_covered && !covered) _open();
    _covered = covered;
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
      final open = await widget.lens.open(front: _front);
      if (mounted && open) setState(() => _ready = true);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _flip() {
    _stop();
    _front = !_front;
    _open();
  }

  Future<void> _flashTo(bool on) async {
    try {
      await widget.lens.flash(on);
      if (mounted) setState(() {});
    } on Object {
      debugPrint('Flash not changed');
    }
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
      if (mounted) return widget.onShot(shot);
      if (shot.existsSync()) shot.deleteSync();
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _pickTimer(int seconds) {
    _stop();
    setState(() => _timer = seconds);
  }

  @override
  Widget build(BuildContext context) {
    final ghost = widget.ghost;
    final edges = _edges;
    Widget mirrored(Widget child) =>
        _front ? Transform.flip(flipX: true, child: child) : child;
    return FilmFrame(
      onBack: widget.onBack,
      title: FitTxt(widget.title, TextStyles.title2),
      photo: Stack(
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
          if (ghost != null && !_failed) ...[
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
              child: SingleChildScrollView(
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
      line: Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          if (_ready && widget.lens.hasFlash)
            FilterChip(
              widget.lens.lit ? 'Flash on' : 'Flash off',
              widget.lens.lit,
              () => _flashTo(!widget.lens.lit),
            ),
          Dropdown(
            label: 'Self-timer',
            text: _timer == 0 ? 'Timer off' : '$_timer s timer',
            options: [for (final s in selfTimers) (s, s == 0 ? 'Off' : '$s s')],
            selected: _timer,
            onPick: _pickTimer,
            active: _timer != 0,
          ),
        ],
      ),
      strip: widget.strip,
      controls: FilmControls(
        start: FilmTool(Glyph.image, 'Library', () {
          _stop();
          widget.onLibrary();
        }),
        label: _count == null ? 'Take photo' : 'Stop timer',
        onShutter: _shutter,
        enabled: _ready,
        live: _count == null,
        glyph: Glyph.x,
        end: _flips
            ? FilmTool(
                Glyph.switchCamera,
                'Flip',
                _flip,
                label: _front ? 'Use the back camera' : 'Use the front camera',
              )
            : null,
      ),
    );
  }
}
