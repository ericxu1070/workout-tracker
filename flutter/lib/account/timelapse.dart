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

/// A saved timelapse: the photos oldest first, the date under each, and
/// how long each holds, and whether each crossfades in.
typedef TimelapseVideo = ({
  List<File> photos,
  List<String> dates,
  Duration slot,
  bool fade,
  List<Similarity?> aligns,
});
