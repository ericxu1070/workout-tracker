import 'dart:io';

import 'align.dart';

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
