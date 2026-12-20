import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'progress_camera.dart' show progressAspect;

/// The timelapse speed slider's last stop; it starts in the middle.
const timelapseStops = 8;

/// How long each photo holds at [stop] of the speed slider: 0.4 s in the
/// middle, halving every two stops toward fast and doubling toward slow,
/// from 1.6 s to 0.1 s.
Duration timelapseSlot(int stop) => Duration(
  milliseconds: (400 * math.pow(2, (timelapseStops / 2 - stop) / 2)).round(),
);

/// [slot] in seconds, to two places and no trailing zero: 0.4 s, 1.13 s.
String slotSeconds(Duration slot) =>
    '${(slot.inMilliseconds / 1000).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')} s';

/// Where a timelapse of [count] photos, [slot] each and looping, is at
/// [t]: the photo showing, and how far it has faded in over the one before
/// it, from 0 to 1 over the first half of its slot.
(int, double) timelapseAt(Duration t, int count, Duration slot) {
  final step = t.inMicroseconds ~/ slot.inMicroseconds;
  final into = t.inMicroseconds % slot.inMicroseconds / slot.inMicroseconds;
  return (step % count, step == 0 ? 1.0 : (into * 2).clamp(0.0, 1.0));
}

/// A saved timelapse: the photos oldest first, the date under each, and
/// how long each holds.
typedef TimelapseVideo = ({
  List<File> photos,
  List<String> dates,
  Duration slot,
});

/// One category's progress photos as a slideshow, oldest first, each
/// filling a frame 3 wide by 4 high as the camera's guide frames it, each
/// crossfading into the next with its date under it, round and round at the
/// speed the slider under it sets, from the middle.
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
  var _speed = timelapseStops ~/ 2;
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

  Duration get _slot => timelapseSlot(_speed);

  void _pickSpeed(int i) => setState(() {
    final (at, _) = timelapseAt(_t, widget.shots.length, _slot);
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
    final (at, fade) = timelapseAt(_t, shots.length, _slot);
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
                StepSlider(
                  _speed,
                  timelapseStops,
                  _pickSpeed,
                  from: timelapseStops ~/ 2,
                  description: 'Timelapse speed',
                  say: (stop) => '${slotSeconds(timelapseSlot(stop))} each',
                ),
                Row(
                  children: [
                    Txt('Slower', TextStyles.footnote, color: p.fg2),
                    const Spacer(),
                    Txt('Faster', TextStyles.footnote, color: p.fg2),
                  ],
                ),
              ],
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
