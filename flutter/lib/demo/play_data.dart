import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../account/gym_pass.dart';
import '../account/progress_photos.dart';
import '../app/app_model.dart';
import '../food/food_log.dart';
import '../log/time.dart';
import '../settings_ui/body_goal.dart';
import 'play_log.dart';

/// The builds that offer the play history: the debug and playtest
/// builds, never `dev.gzclp.tracker`, `dev.gzclp.tracker.flutter` or
/// `dev.gzclp.repsilon`.
const playDataPackages = {
  'dev.gzclp.tracker.debug',
  'dev.gzclp.tracker.playtest',
  'dev.gzclp.repsilon.debug',
};

bool playDataAllowed(String? package) => playDataPackages.contains(package);

/// The made-up gym passes the play history adds.
const playPasses = <GymPass>[
  (
    id: newPass,
    gym: 'Harbor Barbell Club',
    number: 'HBC-0042-7781',
    format: PassFormat.code128,
  ),
  (
    id: newPass,
    gym: 'Granite Climbing',
    number: 'PLAY-CLIMB-2026-118',
    format: PassFormat.qr,
  ),
];

/// How many days back the play meals get a painted photo.
const playPhotoDays = 14;

final _loading = <AppModel>{};

/// Loads the play history into [model] when its log has never started: a
/// year of [playLog] up to now, goals and reminders, [pass]'s gym passes,
/// and painted photos for the last [playPhotoDays] days of meals in
/// [meals] and every other week's progress photos in [album]'s Front and
/// Side groups. A log that has started, or is loading, is left alone;
/// returns whether it loaded.
Future<bool> loadPlayData(
  AppModel model, {
  FoodLog? meals,
  PhotoAlbum? album,
  PassStore? pass,
  Directory? scratch,
}) async {
  if (model.state.started || !_loading.add(model)) return false;
  try {
    if ((await model.bytes()).isNotEmpty) return false;
    await _load(model, meals, album, pass, scratch);
    return true;
  } finally {
    _loading.remove(model);
  }
}

Future<void> _load(
  AppModel model,
  FoodLog? meals,
  PhotoAlbum? album,
  PassStore? pass,
  Directory? scratch,
) async {
  final now = model.now();
  final lines = playLog(
    now,
    offsetOf: (d) => model.offsetOf(Stamp(d, 12 * 3600, 0).epochSecond),
  );
  await model.restoreText('${lines.join('\n')}\n');
  model.changeSettings(
    (p) => p
      ..bodyGoal = BodyGoal.stronger.name
      ..cardioGoalMin = 120
      ..waterGoalOverrideMl = 3000
      ..waterReminder = true
      ..stretchReminder = true
      ..stretchReminderMinutes = 17 * 60
      ..birthYear = 1994,
  );
  for (final p in pass == null ? const <GymPass>[] : playPasses) {
    await pass!.save(p);
  }
  final dir = scratch ?? Directory.systemTemp.createTempSync('play');
  var n = 0;
  Future<File> painted(bool body) async =>
      File('${dir.path}/play${n++}.png')
        ..writeAsBytesSync(await paintPlayPhoto(n, body: body));
  if (meals != null) {
    final since = now.plusSeconds(-playPhotoDays * 86400);
    for (final name in model.state.foodEstimates.keys) {
      final at = FoodLog.parse(name);
      if (at != null && at.isAfter(since)) {
        await meals.add([await painted(false)], at);
      }
    }
  }
  if (album != null) {
    album.sync();
    final front = album.create('Front');
    final side = album.create('Side');
    for (var week = 10; week >= 0; week -= 2) {
      final at = Stamp(
        now.date.minusDays(7 * week),
        7 * 3600 + 30 * 60,
        now.offset,
      );
      await album.add(front.id, await painted(true), at);
      await album.add(side.id, await painted(true), at.plusSeconds(60));
    }
  }
}

/// A made-up photo, [seed] choosing its colors: a plate of food on a table,
/// or with [body] a figure standing against a wall, as a PNG. No camera and
/// no stock photo.
Future<List<int>> paintPlayPhoto(int seed, {required bool body}) async {
  const size = Size(540, 720);
  final r = math.Random(seed);
  Color hue(double s, double l) =>
      HSLColor.fromAHSL(1, r.nextDouble() * 360, s, l).toColor();
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Offset.zero & size);
  final paint = Paint();
  final mid = size.center(Offset.zero);
  if (body) {
    c.drawRect(Offset.zero & size, paint..color = hue(0.15, 0.85));
    paint.color = hue(0.3, 0.35);
    final w = 120 + r.nextDouble() * 30;
    c
      ..drawCircle(mid.translate(0, -230), 48, paint)
      ..drawOval(
        Rect.fromCenter(center: mid.translate(0, -40), width: w, height: 290),
        paint,
      )
      ..drawRect(
        Rect.fromCenter(
          center: mid.translate(0, 230),
          width: w * 0.8,
          height: 220,
        ),
        paint,
      );
  } else {
    c
      ..drawRect(Offset.zero & size, paint..color = hue(0.35, 0.3))
      ..drawCircle(mid, 230, paint..color = const Color(0xFFF4F1EA));
    for (var i = 0; i < 3; i++) {
      final a = i * 2 * math.pi / 3 + r.nextDouble();
      c.drawOval(
        Rect.fromCenter(
          center: mid.translate(90 * math.cos(a), 90 * math.sin(a)),
          width: 150,
          height: 110,
        ),
        paint..color = hue(0.6, 0.5),
      );
    }
  }
  final image = await rec.endRecording().toImage(
    size.width.toInt(),
    size.height.toInt(),
  );
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return png!.buffer.asUint8List();
}
