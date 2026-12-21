import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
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
  });

  /// Oldest first.
  final List<Meal> shots;
  final String Function(Meal shot) dateOf;
  final VoidCallback onBack;
  final Future<void> Function(TimelapseVideo video)? save;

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
    var bad = false;
    try {
      await widget.save!((
        photos: [for (final s in widget.shots) s.file],
        dates: [for (final s in widget.shots) widget.dateOf(s)],
        slot: _slot,
        fade: _fade,
      ));
    } on Object {
      bad = true;
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _noteBad = bad;
      _note = bad ? 'Video not saved.' : 'Saved to the gallery.';
    });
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
    Widget photo(Meal shot) => Image.file(
      shot.file,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );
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
            NavRow(onBack: widget.onBack),
            FitTxt('Timelapse', TextStyles.largeTitle),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: progressAspect,
                  child: Semantics(
                    label: 'Progress photo, ${widget.dateOf(top)}',
                    image: true,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.lg),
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
            Txt(
              widget.dateOf(top),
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
