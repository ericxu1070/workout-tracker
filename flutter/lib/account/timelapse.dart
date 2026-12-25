import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'align.dart';
import 'progress_camera.dart' show progressAspect;

/// The timelapse speeds and how long each plays the whole loop.
const timelapseSpeeds = [
  ('Slow', Duration(seconds: 10)),
  ('Normal', Duration(seconds: 5)),
  ('Fast', Duration(milliseconds: 2500)),
];

/// How long each of [count] photos holds so they play in [loop]: to the
/// nearest hundredth of a second, from 0.15 s to 1.6 s.
Duration timelapseSlot(Duration loop, int count) => Duration(
  milliseconds: 10 * (loop.inMilliseconds ~/ 10 / count).round().clamp(15, 160),
);

/// [slot] in seconds, to two places and no trailing zero: 0.4 s, 1.13 s.
String slotSeconds(Duration slot) =>
    '${(slot.inMilliseconds / 1000).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} s';

/// Where a timelapse of [count] photos, [slot] each and looping, is at
/// [t]: the photo showing, and how far it has faded in over the one before
/// it, from 0 to 1 over the first half of its slot with [fade], else at once.
(int, double) timelapseAt(Duration t, int count, Duration slot, bool fade) {
  final step = t.inMicroseconds ~/ slot.inMicroseconds;
  final into = t.inMicroseconds % slot.inMicroseconds / slot.inMicroseconds;
  return (step % count, step == 0 || !fade ? 1.0 : (into * 2).clamp(0.0, 1.0));
}

/// A saved timelapse: the photos oldest first, the date under each, and
/// how long each holds, and whether each crossfades in.
typedef TimelapseVideo = ({
  List<File> photos,
  List<String> dates,
  Duration slot,
  bool fade,
  List<Similarity?> aligns,
});

/// One category's progress photos as a slideshow, oldest first, each
/// filling a frame 3 wide by 4 high as the camera's guide frames it, each
/// crossfading or cutting into the next with its date under it, round and
/// round at the speed picked under it, from Normal.
/// Save video hands [save] the photos to make into an mp4 in the gallery;
/// null where the phone has no gallery.
class TimelapseView extends StatefulWidget {
  const TimelapseView({
    super.key,
    required this.shots,
    required this.dateOf,
    required this.onBack,
    this.save,
    this.still,
    this.anchors,
    this.reference,
    this.onAlign,
  });

  /// Oldest first.
  final List<Meal> shots;
  final String Function(Meal shot) dateOf;
  final VoidCallback onBack;
  final Future<void> Function(TimelapseVideo video)? save;

  /// Runs a save while no photo of [shots] changes its path.
  final Future<void> Function(Future<void> Function() run)? still;

  /// Each photo's points; a photo with points moves to put them where
  /// [reference]'s show.
  final Anchors? Function(File photo)? anchors;
  final File? reference;

  /// Opens the align editor; null hides Align.
  final VoidCallback? onAlign;

  @override
  State<TimelapseView> createState() => _TimelapseViewState();
}

class _TimelapseViewState extends State<TimelapseView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(
    (t) => setState(() => _t = t - _from),
  );
  var _t = Duration.zero;
  var _from = Duration.zero;
  var _speed = 1;
  var _fade = true;
  var _saving = false;
  String? _note;
  var _noteBad = false;

  Size? _size(File f) {
    if (knownSize(f) case final s?) return s;
    photoSize(f).then((_) {
      if (mounted) setState(() {});
    }, onError: (_) {});
    return null;
  }

  Similarity? _align(Meal shot) {
    final ref = widget.reference;
    final points = widget.anchors?.call(shot.file);
    final refPoints = ref == null ? null : widget.anchors?.call(ref);
    if (ref == null || points == null || refPoints == null) return null;
    final image = _size(shot.file);
    final refImage = _size(ref);
    if (image == null || refImage == null) return null;
    return alignment(image, points, refImage, refPoints);
  }

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Duration get _slot =>
      timelapseSlot(timelapseSpeeds[_speed].$2, widget.shots.length);

  void _pickSpeed(int i) => setState(() {
    final (at, _) = timelapseAt(_t, widget.shots.length, _slot, _fade);
    final elapsed = _t + _from;
    _speed = i;
    _from = elapsed - _slot * at;
    _t = _slot * at;
  });

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _note = null;
    });
    String? bad;
    try {
      Future<void> run() async => widget.save!((
        photos: [for (final s in widget.shots) s.file],
        dates: [for (final s in widget.shots) widget.dateOf(s)],
        slot: _slot,
        fade: _fade,
        aligns: await _aligns(),
      ));
      await (widget.still?.call(run) ?? run());
    } on Object catch (e) {
      bad = e is PlatformException && e.code == 'not_allowed'
          ? "Video not saved. Allow Photos in the phone's settings."
          : 'Video not saved.';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _noteBad = bad != null;
      _note = bad ?? 'Saved to ${Platform.isIOS ? 'Photos' : 'the gallery'}.';
    });
  }

  Future<List<Similarity?>> _aligns() async {
    if (widget.reference == null) return [for (final _ in widget.shots) null];
    for (final f in [?widget.reference, for (final s in widget.shots) s.file]) {
      await photoSize(f);
    }
    return [for (final s in widget.shots) _align(s)];
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final pad = MediaQuery.paddingOf(context);
    final shots = widget.shots;
    final (at, fade) = timelapseAt(_t, shots.length, _slot, _fade);
    final top = shots[at];
    final under = shots[(at - 1) % shots.length];
    final shown = Motion.on(context) ? fade : 1.0;
    final dated = shown < 0.5 ? under : top;
    Widget photo(Meal shot) {
      final image = Image.file(
        shot.file,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      );
      final align = _align(shot);
      if (align == null) return image;
      return LayoutBuilder(
        builder: (context, c) =>
            Transform(transform: alignMatrix(align, c.maxWidth), child: image),
      );
    }

    final save = widget.save;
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
              trailing: switch (widget.onAlign) {
                final align? => Pressable(
                  onTap: align,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                    child: Txt('Align', TextStyles.body, color: p.accent),
                  ),
                ),
                null => null,
              },
            ),
            FitTxt('Timelapse', TextStyles.largeTitle),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: progressAspect,
                  child: Semantics(
                    label: 'Progress photo, ${widget.dateOf(dated)}',
                    image: true,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.lg),
                      child: ColoredBox(
                        color: p.fill,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (shown < 1) photo(under),
                            Opacity(opacity: shown, child: photo(top)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Txt(
              widget.dateOf(dated),
              TextStyles.tabularOf(TextStyles.title2),
              align: TextAlign.center,
            ),
            Column(
              spacing: Space.xs,
              children: [
                Txt(
                  '${slotSeconds(_slot)} each',
                  TextStyles.tabularOf(TextStyles.footnote),
                  color: p.fg2,
                  align: TextAlign.center,
                ),
                Segmented(
                  [for (final (name, _) in timelapseSpeeds) name],
                  _speed,
                  _pickSpeed,
                ),
              ],
            ),
            Segmented(
              const ['Crossfade', 'Hard cut'],
              _fade ? 0 : 1,
              (i) => setState(() => _fade = i == 0),
            ),
            if (_note case final n?)
              Txt(n, TextStyles.footnote, color: _noteBad ? p.red : p.fg2),
            if (save != null)
              PillButton(
                _saving ? 'Saving video' : 'Save video',
                _save,
                enabled: !_saving,
                glyph: Glyph.image,
              ),
          ],
        ),
      ),
    );
  }
}
