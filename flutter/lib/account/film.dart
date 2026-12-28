import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'align.dart';
import 'framing.dart' show HeldImage, TileImage;
import 'progress_camera.dart' show progressAspect;
import 'progress_photos.dart' show PhotoAlbum;
import 'timelapse.dart';

/// The most empty frames one gap between photos shows, so an old photo does
/// not push the rest off the strip.
const maxMissed = 4;

/// The strip's frames for photos taken on [days], oldest first: each photo by
/// its place, null for a week without one, and a last null while this week
/// has none.
List<int?> filmFrames(List<Day> days, Day today) {
  int week(Day d) => d.monday.epochDay ~/ 7;
  Iterable<int?> missed(int from, int to) =>
      Iterable.generate((to - from - 1).clamp(0, maxMissed), (_) => null);
  final frames = <int?>[];
  for (final (i, d) in days.indexed) {
    if (i > 0) frames.addAll(missed(week(days[i - 1]), week(d)));
    frames.add(i);
  }
  if (days.isEmpty) return [null];
  if (week(days.last) < week(today)) {
    frames
      ..addAll(missed(week(days.last), week(today)))
      ..add(null);
  }
  return frames;
}

/// How [photo] moves to line up with the reference of [shots], or null when
/// it shows as it is or its size is still being read.
Similarity? lineUp(PhotoAlbum album, List<Meal> shots, File photo) {
  final ref = album.reference(shots);
  final points = album.anchors(photo);
  if (ref == null || points == null) return null;
  final size = knownSize(photo);
  final refSize = knownSize(ref);
  if (size == null || refSize == null) return null;
  return alignment(size, points, refSize, album.anchors(ref)!);
}

/// Reads the sizes [lineUp] needs for [shots]; one that cannot be read shows
/// as it is.
Future<void> readSizes(List<Meal> shots) => Future.wait([
  for (final s in shots)
    if (knownSize(s.file) == null)
      photoSize(s.file).then<void>((_) {}, onError: (_) {}),
]);

/// [photo] decoded for a [LinedPhoto] in [box] physical pixels, moved by
/// [align]; no sharper than the box when it is only [passing] by.
TileImage linedImage(
  File photo,
  Similarity? align,
  Size box, {
  bool passing = false,
}) {
  final scale = align == null ? 1.0 : Offset(align.a, align.b).distance;
  return TileImage(photo, box * (passing ? 1 : math.max(1, scale)));
}

/// [photo] filling a [progressAspect] frame, moved by [align]. The photo
/// before it stays, moved as it was, until this one has decoded.
class LinedPhoto extends StatefulWidget {
  const LinedPhoto(this.photo, this.align, {super.key, this.passing = false});

  final File photo;
  final Similarity? align;
  final bool passing;

  @override
  State<LinedPhoto> createState() => _LinedPhotoState();
}

class _LinedPhotoState extends State<LinedPhoto> with HeldImage {
  String? _path;
  Similarity? _align;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: LayoutBuilder(
      builder: (context, c) {
        final photo = widget.photo;
        hold(
          linedImage(
            photo,
            widget.align,
            c.biggest * MediaQuery.devicePixelRatioOf(context),
            passing: widget.passing,
          ),
          () {
            _path = photo.path;
            _align = widget.align;
          },
        );
        if (_path == photo.path) _align = widget.align;
        return Transform(
          transform: _align == null
              ? Matrix4.identity()
              : alignMatrix(_align!, c.maxWidth),
          child: SizedBox.expand(
            child: RawImage(
              image: held,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
            ),
          ),
        );
      },
    ),
  );
}

/// The page the photos, the camera and Compare share, so the photo and the
/// shutter stay in place between them: [title] and [actions] beside Back,
/// [photo], [line] and [strip] under it, and [controls] at the bottom. The
/// photo takes the height the rest leaves; where that is less than
/// [Sizes.filmPhoto], everything but [controls] scrolls.
class FilmFrame extends StatefulWidget {
  const FilmFrame({
    super.key,
    required this.onBack,
    required this.title,
    this.actions = const [],
    required this.photo,
    this.aspect = progressAspect,
    this.line,
    this.strip,
    this.controls,
  });

  final VoidCallback onBack;
  final Widget title;
  final List<Widget> actions;
  final Widget photo;

  /// The photo's shape, or null for one that takes the room it needs.
  final double? aspect;
  final Widget? line;
  final Widget? strip;
  final Widget? controls;

  @override
  State<FilmFrame> createState() => _FilmFrameState();
}

class _FilmFrameState extends State<FilmFrame> {
  /// The height of the line and the strip, at first what they take at 100%.
  late double _under =
      (widget.line == null ? 0 : Sizes.row + 2 * Space.sm) +
      (widget.strip == null ? 0 : Sizes.tabBar);

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: RepsilonTheme.of(context).bg,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.lg + pad.left,
          pad.top + Space.xs,
          Space.lg + pad.right,
          pad.bottom + Space.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: Space.xs,
              children: [
                IconButton(Glyph.chevronLeft, 'Back', widget.onBack),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: widget.title,
                  ),
                ),
                ...widget.actions,
              ],
            ),
            const SizedBox(height: Space.sm),
            Expanded(
              child: LayoutBuilder(
                builder: (context, room) => SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: math.max(
                          Sizes.filmPhoto,
                          room.maxHeight - _under,
                        ),
                        child: switch (widget.aspect) {
                          final a? => Align(
                            alignment: Alignment.topCenter,
                            child: AspectRatio(
                              aspectRatio: a,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(Radii.lg),
                                child: widget.photo,
                              ),
                            ),
                          ),
                          null => widget.photo,
                        },
                      ),
                      Measured(
                        onHeight: (h) => setState(() => _under = h),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.line case final l?)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: Space.sm,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: Sizes.row,
                                  ),
                                  child: l,
                                ),
                              ),
                            ?widget.strip,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (widget.controls case final c?) ...[
              const SizedBox(height: Space.md),
              c,
            ],
          ],
        ),
      ),
    );
  }
}

/// The bottom row: the shutter between two tools, either of which may be
/// absent. The shutter is filled while a photo is wanted ([due]) and has a
/// camera on it until it takes the photo itself ([live]).
class FilmControls extends StatelessWidget {
  const FilmControls({
    super.key,
    this.start,
    this.middle,
    required this.label,
    required this.onShutter,
    this.enabled = true,
    this.due = true,
    this.live = false,
    this.glyph = Glyph.camera,
    this.end,
  });

  final Widget? start;

  /// Stands where the shutter does.
  final Widget? middle;
  final String label;
  final VoidCallback onShutter;
  final bool enabled;
  final bool due;
  final bool live;
  final Glyph glyph;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Row(
      children: [
        Expanded(child: start ?? const SizedBox.shrink()),
        if (middle case final m?)
          Expanded(flex: 2, child: m)
        else
          Pressable(
            onTap: onShutter,
            shape: const CircleBorder(),
            border: due ? p.accent : p.fg3,
            enabled: enabled,
            label: label,
            child: Padding(
              padding: const EdgeInsets.all(Space.xs + Sizes.hairline),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: due ? p.accent : p.fill,
                ),
                child: SizedBox.square(
                  dimension: Sizes.shutter,
                  child: live
                      ? null
                      : Center(
                          child: GlyphIcon(
                            glyph,
                            color: due ? p.onAccent : p.fg,
                            size: Sizes.bubbleGlyph,
                          ),
                        ),
                ),
              ),
            ),
          ),
        Expanded(child: end ?? const SizedBox.shrink()),
      ],
    );
  }
}

/// A glyph over its word, on either side of the shutter. Every word is as
/// large as the longest one, 'Compare', can be.
class FilmTool extends StatelessWidget {
  const FilmTool(this.glyph, this.text, this.onTap, {super.key, this.label});

  final Glyph glyph;
  final String text;
  final VoidCallback onTap;
  final String? label;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    label: label,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Sizes.row),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: Space.xs,
        children: [
          GlyphIcon(
            glyph,
            color: RepsilonTheme.of(context).fg,
            size: Sizes.buttonGlyph,
          ),
          ExcludeSemantics(
            excluding: label != null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.sm),
              child: LayoutBuilder(
                builder: (context, c) => Txt(
                  text,
                  fitLabels(
                    context,
                    ['Compare', text],
                    TextStyles.footnote,
                    c.maxWidth,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// [shots] as a strip of film, one of [frames] each. A tap or a finger drawn
/// along it picks the photo under it; past the screen's width the strip runs
/// ahead so the whole of it is under the finger. The last empty frame, this
/// week's, has a plus and calls [onAdd], and is the one lit when [at] is null.
/// A screen reader steps from photo to photo, past [skip].
class FilmStrip extends StatefulWidget {
  const FilmStrip({
    super.key,
    required this.shots,
    required this.frames,
    required this.at,
    required this.dateOf,
    this.skip,
    this.onPick,
    this.onAdd,
  });

  final List<Meal> shots;
  final List<int?> frames;
  final int? at;
  final String Function(Meal shot) dateOf;
  final int? skip;
  final ValueChanged<int>? onPick;
  final VoidCallback? onAdd;

  @override
  State<FilmStrip> createState() => _FilmStripState();
}

class _FilmStripState extends State<FilmStrip> {
  double? _finger;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final FilmStrip(:shots, :frames, :at, :dateOf, :onPick, :onAdd) = widget;
    final n = frames.length;
    final lit = at == null ? n - 1 : frames.indexOf(at);
    const gap = Sizes.knobInset;
    const tall = Sizes.tabBar;
    final can = at != null && onPick != null;
    int? step(int by) {
      if (!can) return null;
      final to = at + by == widget.skip ? at + 2 * by : at + by;
      return to < 0 || to >= shots.length ? null : to;
    }

    final next = step(1);
    final before = step(-1);
    return Semantics(
      container: true,
      slider: can,
      label: 'Photos',
      value: at == null ? null : dateOf(shots[at]),
      increasedValue: next == null ? null : dateOf(shots[next]),
      decreasedValue: before == null ? null : dateOf(shots[before]),
      onIncrease: next == null ? null : () => onPick!(next),
      onDecrease: before == null ? null : () => onPick!(before),
      excludeSemantics: true,
      child: SizedBox(
        height: tall,
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth;
            final w = ((wide - gap * (n - 1)) / n).clamp(
              Sizes.filmFrame,
              tall * progressAspect,
            );
            final step = w + gap;
            final all = step * n - gap;
            final along = _finger ?? (lit + 0.5) / n;
            final off = all <= wide ? (all - wide) / 2 : along * (all - wide);
            void pick(double x, {bool tap = false}) {
              final k = ((off + x) / step).floor();
              if (k < 0 || k >= n) return;
              if (frames[k] case final i?) {
                if (i != at) onPick?.call(i);
              } else if (tap && k == n - 1) {
                onAdd?.call();
              }
            }

            void drag(double x) {
              if (onPick == null) return;
              final f = (x / wide).clamp(0.0, 1.0);
              setState(() => _finger = f);
              final o = all <= wide ? off : f * (all - wide);
              final k = ((o + x.clamp(0.0, wide)) / step).floor();
              if (frames[k.clamp(0, n - 1)] case final i? when i != at) {
                onPick(i);
              }
            }

            final first = (off / step).floor().clamp(0, n - 1);
            final last = ((off + wide) / step).floor().clamp(0, n - 1);
            Widget frame(int k) {
              final on = k == lit;
              final i = frames[k];
              return Positioned(
                left: k * step - off,
                top: on ? 0 : Space.xs + gap,
                bottom: on ? 0 : Space.xs + gap,
                width: w,
                child: Container(
                  foregroundDecoration: BoxDecoration(
                    border: on
                        ? Border.all(color: p.accent, width: Sizes.focusRing)
                        : i == null
                        ? Border.all(color: p.fg3)
                        : null,
                    borderRadius: BorderRadius.circular(Radii.xs),
                  ),
                  child: i != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(Radii.xs),
                          child: Image(
                            image: TileImage(
                              shots[i].file,
                              Size(w, tall) *
                                  MediaQuery.devicePixelRatioOf(context),
                            ),
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          ),
                        )
                      : k == n - 1
                      ? Center(
                          child: GlyphIcon(
                            Glyph.plus,
                            color: p.fg2,
                            size: Sizes.chevron,
                          ),
                        )
                      : null,
                ),
              );
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => pick(d.localPosition.dx, tap: true),
              onHorizontalDragStart: (d) => drag(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => drag(d.localPosition.dx),
              onHorizontalDragEnd: (_) => setState(() => _finger = null),
              onHorizontalDragCancel: () => setState(() => _finger = null),
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [for (var k = first; k <= last; k++) frame(k)],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Two photos of [shots] in one frame with a line to drag between them, the
/// first and the latest to begin with; the strip changes the side picked over
/// it. Two photos with points line up; others show whole, neither cropped nor
/// stretched, in the shape of the taller one.
class CompareView extends StatefulWidget {
  const CompareView({
    super.key,
    required this.album,
    required this.shots,
    required this.frames,
    required this.dateOf,
    required this.onBack,
  });

  final PhotoAlbum album;

  /// Oldest first.
  final List<Meal> shots;
  final List<int?> frames;
  final String Function(Meal shot) dateOf;
  final VoidCallback onBack;

  @override
  State<CompareView> createState() => _CompareViewState();
}

class _CompareViewState extends State<CompareView> {
  late var _pair = (0, widget.shots.length - 1);
  var _side = 1;
  var _x = 0.5;

  /// Short of the edges, where a drag is the phone's own Back.
  static const _least = 0.1;

  @override
  void initState() {
    super.initState();
    readSizes(widget.shots).then((_) => mounted ? setState(() {}) : null);
  }

  void _to(double x) => setState(() => _x = x.clamp(_least, 1 - _least));

  void _pick(int i) {
    final (a, b) = _pair;
    final other = _side == 0 ? b : a;
    if (i == other) return;
    setState(() {
      _pair = i < other ? (i, other) : (other, i);
      _side = i < other ? 0 : 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final (a, b) = _pair;
    final pair = [widget.shots[a], widget.shots[b]];
    final dates = [for (final s in pair) widget.dateOf(s)];
    final lines = [for (final s in pair) lineUp(widget.album, pair, s.file)];
    final lined = lines.every((l) => l != null);
    final sizes = [for (final s in pair) ?knownSize(s.file)];
    final aspect = lined || sizes.length < 2
        ? progressAspect
        : math.min(sizes[0].aspectRatio, sizes[1].aspectRatio);
    Widget photo(int i) => lined
        ? LinedPhoto(pair[i].file, lines[i])
        : ColoredBox(
            color: p.elevated,
            child: Image.file(
              pair[i].file,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            ),
          );
    String said(double x) => '${(x * 100).round()}% ${dates[0]}';
    return FilmFrame(
      onBack: widget.onBack,
      title: FitTxt('Compare', TextStyles.title2),
      aspect: aspect,
      photo: Semantics(
        container: true,
        slider: true,
        label: 'Line between ${dates[0]} and ${dates[1]}',
        value: said(_x),
        increasedValue: said(math.min(_x + 0.1, 1 - _least)),
        decreasedValue: said(math.max(_x - 0.1, _least)),
        onIncrease: () => _to(_x + 0.1),
        onDecrease: () => _to(_x - 0.1),
        child: LayoutBuilder(
          builder: (context, c) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: (d) => _to(d.localPosition.dx / c.maxWidth),
            onHorizontalDragUpdate: (d) => _to(d.localPosition.dx / c.maxWidth),
            child: Stack(
              fit: StackFit.expand,
              children: [
                photo(1),
                ClipRect(clipper: _Before(_x), child: photo(0)),
                Positioned(
                  left: c.maxWidth * _x - Sizes.focusRing / 2,
                  top: 0,
                  bottom: 0,
                  width: Sizes.focusRing,
                  child: const ColoredBox(color: Shades.white),
                ),
                Positioned(
                  left: c.maxWidth * _x - Sizes.sliderKnob / 2,
                  top: c.maxHeight * 0.7,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: Shades.white,
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: Sizes.sliderKnob,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          GlyphIcon(
                            Glyph.chevronLeft,
                            color: Shades.black,
                            size: Space.md,
                          ),
                          GlyphIcon(
                            Glyph.chevronRight,
                            color: Shades.black,
                            size: Space.md,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      line: Segmented(dates, _side, (i) => setState(() => _side = i)),
      strip: FilmStrip(
        shots: widget.shots,
        frames: [
          ...widget.frames.take(
            widget.frames.lastIndexWhere((f) => f != null) + 1,
          ),
        ],
        at: _side == 0 ? a : b,
        skip: _side == 0 ? b : a,
        dateOf: widget.dateOf,
        onPick: _pick,
      ),
    );
  }
}

class _Before extends CustomClipper<Rect> {
  const _Before(this.x);

  final double x;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * x, size.height);

  @override
  bool shouldReclip(_Before old) => old.x != x;
}

/// The first and the latest of [shots] side by side as a PNG, each
/// [progressAspect] and [width] across, moved to line up.
Future<File> firstAndLast(
  PhotoAlbum album,
  List<Meal> shots, {
  int width = 1080,
}) async {
  final pair = [shots.first, shots.last];
  await readSizes(pair);
  final box = Size(width.toDouble(), width / progressAspect);
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec)..drawPaint(Paint()..color = Shades.black);
  for (final (i, s) in pair.indexed) {
    final to = lineUp(album, pair, s.file);
    final zoom = to == null ? 1.0 : Offset(to.a, to.b).distance;
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromFilePath(s.file.path),
      getTargetSize: (w, h) {
        final drawn = cover(box, Size(w.toDouble(), h.toDouble())).width * zoom;
        return ui.TargetImageSize(
          width: math.min(w, math.max(1, drawn.ceil())),
        );
      },
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    canvas
      ..save()
      ..translate(i * box.width, 0)
      ..clipRect(Offset.zero & box);
    if (to != null) canvas.transform(alignMatrix(to, box.width).storage);
    paintImage(
      canvas: canvas,
      rect: Offset.zero & box,
      image: image,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
    );
    canvas.restore();
    image.dispose();
  }
  final picture = rec.endRecording();
  final image = await picture.toImage(width * 2, box.height.round());
  picture.dispose();
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return File(
    '${Directory.systemTemp.path}/first-and-last-${DateTime.now().millisecondsSinceEpoch}.png',
  )..writeAsBytesSync(png!.buffer.asUint8List());
}

enum Shared { timelapse, firstAndLast, photo }

/// The share sheet's choices for [shots] with [shot] open: what to share,
/// and for a timelapse its speed, which the page plays too, and the video's
/// cut.
class ShareChoices extends StatelessWidget {
  const ShareChoices({
    super.key,
    required this.album,
    required this.shots,
    required this.shot,
    required this.kinds,
    required this.kind,
    required this.onKind,
    required this.speed,
    required this.onSpeed,
    required this.fade,
    required this.onFade,
    required this.busy,
    required this.note,
    required this.onSend,
    this.onSave,
  });

  final PhotoAlbum album;
  final List<Meal> shots;
  final Meal shot;
  final List<Shared> kinds;
  final Shared kind;
  final ValueChanged<Shared> onKind;
  final int speed;
  final ValueChanged<int> onSpeed;
  final bool fade;
  final ValueChanged<bool> onFade;
  final bool busy;
  final String? note;
  final VoidCallback onSend;
  final VoidCallback? onSave;

  static const _names = {
    Shared.timelapse: 'Timelapse',
    Shared.firstAndLast: 'First and last',
    Shared.photo: 'This photo',
  };

  Widget _picture(Shared k) => switch (k) {
    Shared.timelapse => Stack(
      fit: StackFit.expand,
      children: [
        LinedPhoto(shots.last.file, lineUp(album, shots, shots.last.file)),
        const Center(
          child: GlyphIcon(
            Glyph.play,
            color: Shades.white,
            size: Sizes.tileGlyph,
          ),
        ),
      ],
    ),
    Shared.firstAndLast => Center(
      child: AspectRatio(
        aspectRatio: progressAspect * 2,
        child: Row(
          children: [
            for (final s in [shots.first, shots.last])
              Expanded(
                child: LinedPhoto(
                  s.file,
                  lineUp(album, [shots.first, shots.last], s.file),
                ),
              ),
          ],
        ),
      ),
    ),
    Shared.photo => LayoutBuilder(
      builder: (context, c) => Image(
        image: TileImage(
          shot.file,
          c.biggest * MediaQuery.devicePixelRatioOf(context),
        ),
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        if (kinds.length > 1)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.sm,
            children: [
              for (final k in kinds)
                Expanded(
                  child: Pressable(
                    onTap: () => onKind(k),
                    selected: k == kind,
                    child: Column(
                      spacing: Space.xs,
                      children: [
                        Container(
                          foregroundDecoration: BoxDecoration(
                            border: k == kind
                                ? Border.all(
                                    color: p.accent,
                                    width: Sizes.focusRing,
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(Radii.md),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(Radii.md),
                            child: AspectRatio(
                              aspectRatio: progressAspect,
                              child: ColoredBox(
                                color: p.fill,
                                child: _picture(k),
                              ),
                            ),
                          ),
                        ),
                        LayoutBuilder(
                          builder: (context, c) => Txt(
                            _names[k]!,
                            fitLabels(
                              context,
                              [_names[Shared.timelapse]!],
                              TextStyles.weighted(
                                TextStyles.footnote,
                                k == kind ? 600 : 400,
                              ),
                              c.maxWidth,
                            ),
                            align: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        if (kind == Shared.timelapse) ...[
          Segmented([for (final (n, _) in timelapseSpeeds) n], speed, onSpeed),
          Segmented(
            const ['Hard cut', 'Crossfade'],
            fade ? 1 : 0,
            (i) => onFade(i == 1),
          ),
        ],
        if (note case final n?) Txt(n, TextStyles.footnote, color: p.red),
        if (onSave case final save? when kind == Shared.timelapse)
          TwoUp(
            fit: TwoUpFit.halvesOrStacked,
            gap: Space.md,
            children: [
              PillButton('Save video', save, onSurface: true, enabled: !busy),
              PillButton(
                busy ? 'Making video' : 'Send',
                onSend,
                primary: true,
                enabled: !busy,
              ),
            ],
          )
        else
          PillButton('Send', onSend, primary: true, enabled: !busy),
      ],
    );
  }
}
