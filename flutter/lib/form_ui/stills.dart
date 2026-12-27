import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../form/motions.dart';
import 'scene.dart';

/// Still figures drawn once and kept as images, under whatever key their
/// view gives (move, body, size, palette, pose, angle, focus and zoom), so a
/// list of them costs nothing a frame. A still not kept yet is not drawn in
/// the frame that asks for it: once that frame is on its way to the screen,
/// the first still it asked for is drawn, and [turn] has the views paint
/// again, so a list that fills draws one still a frame, top first, and only
/// those still on screen. Meanwhile a view shows the still it showed last
/// ([Shown]), or nothing. All of them draw on the one [scene]. Where
/// figures are solved in their first frame ([Motions.apart] false) a still
/// draws in the frame that asks for it.
abstract final class Stills {
  static final scene = Scene(still: true);
  static final turn = ValueNotifier(0);
  static final _kept = <Object, ui.Image>{};
  static const _most = 256;
  static final _asked = <Object, (int, int, void Function(ui.Canvas))>{};

  /// How many stills have been drawn since the app started.
  static var drawn = 0;

  /// The still under [key], [width] by [height] pixels; [draw] draws it on
  /// a canvas once it is its turn. Null until it is drawn.
  static ui.Image? of(
    Object key,
    int width,
    int height,
    void Function(ui.Canvas) draw,
  ) {
    if (_kept.remove(key) case final image?) return _kept[key] = image;
    if (!Motions.apart) return _keep(key, width, height, draw);
    if (_asked.isEmpty) SchedulerBinding.instance.addPostFrameCallback(_next);
    _asked.putIfAbsent(key, () => (width, height, draw));
    return null;
  }

  /// The still under [key] if it is kept, leaving the order they go in.
  static ui.Image? kept(Object key) => _kept[key];

  /// Keeps [image] under [key], in place of any kept there, and has the
  /// views paint again.
  static void put(Object key, ui.Image image) {
    _kept.remove(key)?.dispose();
    _kept[key] = image;
    _trim();
    turn.value++;
  }

  /// A still [width] by [height] pixels that [draw] draws, not kept.
  static ui.Image draw(int width, int height, void Function(ui.Canvas) draw) {
    final rec = ui.PictureRecorder();
    draw(ui.Canvas(rec));
    final picture = rec.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    drawn++;
    return image;
  }

  /// The bytes the kept stills hold, four a pixel.
  static int get bytes =>
      _kept.values.fold(0, (n, i) => n + i.width * i.height * 4);

  static ui.Image _keep(
    Object key,
    int width,
    int height,
    void Function(ui.Canvas) draw,
  ) {
    final image = _kept[key] = Stills.draw(width, height, draw);
    _trim();
    return image;
  }

  static void _trim() {
    if (_kept.length > _most) _kept.remove(_kept.keys.first)?.dispose();
  }

  static void _next(Duration _) {
    final MapEntry(:key, value: (w, h, draw)) = _asked.entries.first;
    _asked.clear();
    if (!_kept.containsKey(key)) _keep(key, w, h, draw);
    turn.value++;
  }
}

/// The still a view showed last, which it keeps showing while the still
/// under its new key (a new palette, body or focus) waits its turn.
final class Shown {
  ui.Image? _image;

  /// [image] if there is one, else the still shown last.
  ui.Image? show(ui.Image? image) {
    if (image != null && !(_image?.isCloneOf(image) ?? false)) {
      _image?.dispose();
      _image = image.clone();
    }
    return _image;
  }

  void dispose() {
    _image?.dispose();
    _image = null;
  }
}
