import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../ui/components.dart';
import '../ui/theme.dart';
import 'landmarks.dart';
import 'progress_camera.dart' show progressAspect;
import 'progress_photos.dart' show PhotoAlbum;

/// Two points on a photo, each from 0 to 1 across its width and down its
/// height, upright as it shows.
typedef Anchors = (Offset, Offset);

/// A turn, a uniform scale and a shift: it takes a point p to
/// (a p.x - b p.y + dx, b p.x + a p.y + dy).
typedef Similarity = ({double a, double b, double dx, double dy});

/// Where [s] takes [p].
Offset place(Similarity s, Offset p) =>
    Offset(s.a * p.dx - s.b * p.dy + s.dx, s.b * p.dx + s.a * p.dy + s.dy);

/// The similarity that takes [from]'s first point to [to]'s first and its
/// second to [to]'s second; null when [from]'s points all but meet.
Similarity? similarity(Anchors from, Anchors to) {
  final (p1, p2) = from;
  final (q1, q2) = to;
  final d = p2 - p1;
  final e = q2 - q1;
  final n = d.distanceSquared;
  if (n < 1e-6) return null;
  final a = (e.dx * d.dx + e.dy * d.dy) / n;
  final b = (e.dy * d.dx - e.dx * d.dy) / n;
  return (
    a: a,
    b: b,
    dx: q1.dx - (a * p1.dx - b * p1.dy),
    dy: q1.dy - (b * p1.dx + a * p1.dy),
  );
}

/// The timelapse frame, one wide, in the units [alignment] works in.
const alignFrame = Size(1, 1 / progressAspect);

/// Where a photo of [image]'s size sits when it fills [box], centered and
/// cropped, as the timelapse shows it.
Rect cover(Size box, Size image) {
  final s = [
    box.width / image.width,
    box.height / image.height,
  ].reduce((a, b) => a > b ? a : b);
  final w = image.width * s;
  final h = image.height * s;
  return Rect.fromLTWH((box.width - w) / 2, (box.height - h) / 2, w, h);
}

/// Where the point [p] of a photo of [image]'s size shows in [box].
Offset onFrame(Size box, Size image, Offset p) {
  final r = cover(box, image);
  return r.topLeft + Offset(p.dx * r.width, p.dy * r.height);
}

/// The point of a photo of [image]'s size that shows at [at] in [box].
Offset onPhoto(Size box, Size image, Offset at) {
  final r = cover(box, image);
  return Offset((at.dx - r.left) / r.width, (at.dy - r.top) / r.height);
}

final _frame = (Offset.zero & alignFrame).inflate(1e-6);

/// Whether the point [p] of a photo of [image]'s size shows in the
/// [alignFrame], not in what it crops off.
bool inFrame(Size image, Offset p) =>
    _frame.contains(onFrame(alignFrame, image, p));

/// [p], or when a photo of [image]'s size has it cropped off, the nearest
/// point that shows.
Offset intoFrame(Size image, Offset p) {
  if (inFrame(image, p)) return p;
  final at = onFrame(alignFrame, image, p);
  return onPhoto(
    alignFrame,
    image,
    Offset(at.dx.clamp(0, alignFrame.width), at.dy.clamp(0, alignFrame.height)),
  );
}

/// How a photo of [image]'s size with [points] moves in the [alignFrame]
/// so they land where the reference's [ref] show; null when its points all
/// but meet.
Similarity? alignment(Size image, Anchors points, Size refImage, Anchors ref) {
  Anchors shown(Size s, Anchors p) =>
      (onFrame(alignFrame, s, p.$1), onFrame(alignFrame, s, p.$2));
  return similarity(shown(image, points), shown(refImage, ref));
}

/// [s], worked out in the [alignFrame], for a frame [width] across.
Matrix4 alignMatrix(Similarity s, double width) => Matrix4(
  s.a,
  s.b,
  0,
  0,
  -s.b,
  s.a,
  0,
  0,
  0,
  0,
  1,
  0,
  s.dx * width,
  s.dy * width,
  0,
  1,
);

final _sizes = <String, Future<Size>>{};
final _known = <String, Size>{};

/// [photo]'s size, upright as it shows, from its header; read once.
Future<Size> photoSize(File photo) => _sizes[photo.path] ??= () async {
  final bytes = await ui.ImmutableBuffer.fromFilePath(photo.path);
  final image = await ui.ImageDescriptor.encoded(bytes);
  final size = Size(image.width.toDouble(), image.height.toDouble());
  image.dispose();
  bytes.dispose();
  return _known[photo.path] = size;
}();

/// [photo]'s size once [photoSize] has read it, else null.
Size? knownSize(File photo) => _known[photo.path];

/// Where each points marker starts on a photo no earlier one has placed.
const startAnchors = (Offset(0.5, 0.35), Offset(0.5, 0.65));

/// Steps through [shots], oldest first, for the user to set two points on
/// each, with the reference photo as a ghost over it: Next and Back keep
/// the points, Skip leaves the photo unaligned, Done keeps them and closes,
/// and "Align to this photo" makes the photo the reference. With [find],
/// Keep fixed places both points on every photo it is sure of, all but
/// those the user set, which Replace takes too, and leaves the rest
/// unaligned until the user moves both.
class AlignEditor extends StatefulWidget {
  const AlignEditor({
    super.key,
    required this.album,
    required this.shots,
    required this.dateOf,
    required this.onClose,
    this.find,
  });

  final PhotoAlbum album;

  /// Oldest first.
  final List<Meal> shots;
  final String Function(Meal shot) dateOf;
  final VoidCallback onClose;
  final FindLandmarks? find;

  @override
  State<AlignEditor> createState() => _AlignEditorState();
}

class _AlignEditorState extends State<AlignEditor> {
  var _at = 0;
  late Anchors _points = _start(0, startAnchors);
  Size? _size;

  /// The points the user moved on this photo.
  final _moved = <int>{};

  /// What the page says until this photo has points.
  var _unset = _notAligned;
  static const _notAligned = 'Not aligned until you drag 1 and 2.';
  Fixed? _fixed;
  int? _placing;
  var _run = 0;
  final _changed = <String>{};

  File get _file => widget.shots[_at].file;

  Anchors _start(int i, Anchors before) =>
      widget.album.anchors(widget.shots[i].file) ?? before;

  @override
  void initState() {
    super.initState();
    _read();
  }

  void _read() {
    final file = _file;
    _sized(knownSize(file));
    if (_size != null) return;
    photoSize(file).then((s) {
      if (mounted && file.path == _file.path) setState(() => _sized(s));
    }, onError: (_) {});
  }

  void _sized(Size? s) {
    _size = s;
    if (s == null) return;
    _points = (intoFrame(s, _points.$1), intoFrame(s, _points.$2));
  }

  void _go(int to, {bool keep = true}) {
    if (!keep) {
      _changed.add(_file.path);
      widget.album.anchor(_file, null);
    } else {
      if (!_set && _moved.isNotEmpty) _changed.remove(_file.path);
      _keep();
    }
    if (to >= widget.shots.length) return widget.onClose();
    setState(() => _show(to));
    _read();
  }

  /// Whether the points showing are this photo's own. Once Keep fixed has
  /// run on these photos, one without points has only stand-ins until the
  /// user moves both; before that, leaving a photo that shows them confirms
  /// them.
  bool get _set => _moved.length == 2 || _own;

  bool get _own =>
      widget.album.anchors(_file) != null ||
      _size != null &&
          _fixed == null &&
          !widget.shots.any((s) => widget.album.passed(s.file));

  void _keep() {
    if (_moved.isEmpty && widget.album.anchors(_file) != null) return;
    if (_set) widget.album.anchor(_file, _points);
  }

  void _show(int i) {
    if (i != _at || widget.album.anchors(_file) != null) _moved.clear();
    _at = i;
    _points = _start(i, _points);
    _unset = _fixed == null || _changed.contains(_file.path)
        ? _notAligned
        : '${_fixed!.label} not found. $_notAligned';
  }

  /// Moves point [which] by [d] on the frame, never off it. A frame can
  /// bring several moves, so each starts from where the last one ended.
  void _move(int which, Size box, Size image, Offset d) => setState(() {
    final from = which == 1 ? _points.$1 : _points.$2;
    final at = onFrame(box, image, from) + d;
    final to = onPhoto(
      box,
      image,
      Offset(at.dx.clamp(0, box.width), at.dy.clamp(0, box.height)),
    );
    _points = which == 1 ? (to, _points.$2) : (_points.$1, to);
    _moved.add(which);
    _changed.add(_file.path);
  });

  int get _byHand =>
      widget.shots.where((s) => widget.album.setByHand(s.file)).length;

  FutureOr<Size?> _sizeOf(File photo) =>
      knownSize(photo) ??
      photoSize(photo).then<Size?>((s) => s, onError: (_) => null);

  /// Places [fixed]'s points on every photo, then shows the first one left
  /// without any, or stays put when the user changed a photo meanwhile,
  /// which keeps that change. A later pick, or leaving, drops one still
  /// running.
  Future<void> _place(Fixed fixed, {bool replaceHand = false}) async {
    final run = ++_run;
    _changed.clear();
    setState(() {
      _fixed = fixed;
      _placing = 0;
    });
    final found = <File, Anchors?>{};
    for (final (i, shot) in widget.shots.indexed) {
      final marks = await widget.find!(shot.file, face: fixed == Fixed.face);
      final points = anchorsFor(fixed, marks);
      final size = points == null ? null : await _sizeOf(shot.file);
      if (!mounted || run != _run) return;
      found[shot.file] =
          size != null && inFrame(size, points!.$1) && inFrame(size, points.$2)
          ? points
          : null;
      setState(() => _placing = i + 1);
    }
    if (_moved.isNotEmpty) _keep();
    widget.album.anchorAll(found, replaceHand: replaceHand, changed: _changed);
    final left = widget.shots.indexWhere(
      (s) => widget.album.anchors(s.file) == null,
    );
    setState(() {
      _placing = null;
      _show(left < 0 || _changed.isNotEmpty ? _at : left);
    });
    _read();
  }

  String? get _status {
    final all = widget.shots.length;
    if (_placing case final n?) return 'Placing points, $n of $all';
    if (!_set) return _size == null ? null : _unset;
    if (_fixed == null) return null;
    final set = widget.shots.where(
      (s) => s.file.path == _file.path || widget.album.anchors(s.file) != null,
    );
    return 'Points on ${set.length} of $all';
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final pad = MediaQuery.paddingOf(context);
    final shot = widget.shots[_at];
    final ref = widget.album.reference(widget.shots);
    final last = _at == widget.shots.length - 1;
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    final status = TextStyles.tabularOf(TextStyles.footnote);
    Widget photo(File f) => Image.file(
      f,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );
    final image = Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Center(
        child: AspectRatio(
          aspectRatio: progressAspect,
          child: LayoutBuilder(
            builder: (context, c) {
              final box = c.biggest;
              final size = _size;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Semantics(
                      label: 'Progress photo, ${widget.dateOf(shot)}',
                      image: true,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(Radii.lg),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            photo(shot.file),
                            if (ref != null && ref.path != shot.file.path)
                              Opacity(opacity: 0.5, child: photo(ref)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (size != null)
                    for (final which in [1, 2])
                      _Marker(
                        which,
                        box,
                        size,
                        which == 1 ? _points.$1 : _points.$2,
                        (d) => _move(which, box, size, d),
                        placed: _own || _moved.contains(which),
                      ),
                ],
              );
            },
          ),
        ),
      ),
    );
    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: NavRow(onBack: widget.onClose),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: FitTxt('Align', TextStyles.largeTitle),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 0),
          child: Txt(
            '${widget.dateOf(shot)}, ${_at + 1} of ${widget.shots.length}'
            '${ref?.path == shot.file.path ? ', the reference' : ''}',
            TextStyles.tabularOf(TextStyles.footnote),
            color: p.fg2,
          ),
        ),
        if (widget.find != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
            child: Wrap(
              spacing: Space.md,
              runSpacing: Space.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Dropdown<Fixed?>(
                  label: 'Keep fixed',
                  text: _fixed?.label ?? 'Keep fixed',
                  options: [for (final f in Fixed.values) (f, f.label)],
                  selected: _fixed,
                  onPick: (f) => _place(f!),
                  active: _fixed != null,
                ),
                if (_status case final s?)
                  Semantics(
                    liveRegion: _placing == null,
                    child: Stack(
                      children: [
                        // Holds the photo still while a drag changes the text.
                        if (_placing == null && _size != null && !_own)
                          Visibility(
                            visible: false,
                            maintainSize: true,
                            maintainAnimation: true,
                            maintainState: true,
                            child: Txt(_unset, status),
                          ),
                        Txt(s, status, color: p.fg2),
                      ],
                    ),
                  ),
                if (_fixed case final f? when _placing == null && _byHand > 0)
                  SmallPill(
                    'Replace $_byHand set by hand',
                    () => _place(f, replaceHand: true),
                  ),
              ],
            ),
          ),
        large ? image : Expanded(child: image),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          child: PillButton(
            'Align to this photo',
            () => setState(() {
              _keep();
              _moved.clear();
              widget.album.makeReference(widget.shots, shot.file);
            }),
            enabled: _set && ref?.path != shot.file.path,
          ),
        ),
      ],
    );
    return ColoredBox(
      color: p.bg,
      child: Padding(
        padding: EdgeInsets.only(top: pad.top),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: large ? SingleChildScrollView(child: page) : page),
            BottomBar(
              children: [
                PillButton('Back', () => _go(_at - 1), enabled: _at > 0),
                PillButton('Skip', () => _go(_at + 1, keep: false)),
                PillButton(
                  last ? 'Done' : 'Next',
                  () => _go(_at + 1),
                  primary: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Point [which] at [at] on a photo of [image]'s size filling [box]: a drag
/// moves it, as do its screen-reader actions, never off the frame.
class _Marker extends StatelessWidget {
  const _Marker(
    this.which,
    this.box,
    this.image,
    this.at,
    this.onMove, {
    required this.placed,
  });

  final int which;
  final Size box;
  final Size image;
  final Offset at;
  final ValueChanged<Offset> onMove;

  /// Whether the point is the photo's own; a stand-in shows faded.
  final bool placed;

  Offset get _shown => onFrame(box, image, at);

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final shown = _shown;
    final step = box.shortestSide / 20;
    const half = Sizes.touchTarget / 2;
    final dot = Sizes.sliderKnob;
    return Positioned(
      left: shown.dx - half,
      top: shown.dy - half,
      width: Sizes.touchTarget,
      height: Sizes.touchTarget,
      child: Semantics(
        container: true,
        label: 'Point $which',
        customSemanticsActions: {
          if (shown.dy > 0)
            CustomSemanticsAction(label: 'Move Point $which up'): () =>
                onMove(Offset(0, -step)),
          if (shown.dy < box.height)
            CustomSemanticsAction(label: 'Move Point $which down'): () =>
                onMove(Offset(0, step)),
          if (shown.dx > 0)
            CustomSemanticsAction(label: 'Move Point $which left'): () =>
                onMove(Offset(-step, 0)),
          if (shown.dx < box.width)
            CustomSemanticsAction(label: 'Move Point $which right'): () =>
                onMove(Offset(step, 0)),
        },
        child: _Grip(
          onMove: onMove,
          child: Center(
            child: Opacity(
              opacity: placed ? 1 : 0.5,
              child: Container(
                width: dot,
                height: dot,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: which == 1 ? p.accent : p.bg,
                  border: Border.all(color: p.accent, width: Sizes.focusRing),
                ),
                child: ExcludeSemantics(
                  child: Txt(
                    '$which',
                    TextStyles.footnote,
                    color: which == 1 ? p.onAccent : p.accent,
                    fixed: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Follows a finger ahead of the page's own scroll, once it has moved far
/// enough not to be a touch.
class _Grip extends StatefulWidget {
  const _Grip({required this.onMove, required this.child});

  final ValueChanged<Offset> onMove;
  final Widget child;

  @override
  State<_Grip> createState() => _GripState();
}

class _GripState extends State<_Grip> {
  var _from = Offset.zero;
  var _dragging = false;

  void _moved(PointerMoveEvent e) {
    if (_dragging) return widget.onMove(e.localDelta);
    final slop = computeHitSlop(
      e.kind,
      MediaQuery.maybeGestureSettingsOf(context),
    );
    final moved = e.position - _from;
    if (moved.distance <= slop) return;
    _dragging = true;
    widget.onMove(moved);
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    gestures: {
      EagerGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
            EagerGestureRecognizer.new,
            (_) {},
          ),
    },
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        _from = e.position;
        _dragging = false;
      },
      onPointerMove: _moved,
      child: widget.child,
    ),
  );
}
