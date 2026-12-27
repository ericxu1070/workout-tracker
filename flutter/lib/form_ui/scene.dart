import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;

import '../form/body.dart';
import '../form/figure.dart';
import '../form/fit.dart';
import '../form/focus.dart';
import '../form/motion.dart';
import '../form/motions.dart';
import '../form/rig.dart';
import '../form/skin.dart';
import '../ui/theme.dart' show Palette, oklabLerp, withAlpha;

/// How far each silhouette fades out past its edge, in pixels: the figure's
/// anti-aliasing.
const _fringe = 1.2;

/// The longest an outline's corner reaches past its vertex, in line widths.
const _miter = 2.0;

/// How wide the outline is where it runs out, of its full width.
const _tip = 0.25;

/// How much of a smooth surface's normal must lie across the screen for its
/// outline to be full width there.
const _edgeOn = 0.7;

/// How much farther the outline sorts than the edge it runs along, in metres.
const _inkSink = 0.03;

/// How far a wall's faces move when sorted, in metres: past the body, but not
/// past the camera, as depths must stay above 0.
const _clear = 2.0;

/// The shortest run of outline the body gets, in metres.
const _short = 0.2;

/// The opacity, of 255, left to fixed gear that stands between the camera
/// and the body.
const _ghost = 77;

/// Rods under this radius, in metres, are cables and bands, which draw over
/// the skin they press into.
const _cable = 0.01;

/// Rods under this radius hide too little to fade: cables and bands, and the
/// rings, ropes and handles on their ends. Machine levers are thicker.
const _slim = 0.013;

/// How many places along each bone stand for the body, and how many of them
/// a piece of gear must stand in front of before it fades. The head is as
/// wide as it is long, so it has a row on each side too, this many metres out.
const _marks = 24;
const _hidden = 3;
const _row = [0.0];
const _headRows = [-0.063, 0.0, 0.063];

/// Gear that faded stays so until it is clear of the limb: of every place on
/// the bone and of those around it, as far out as this many shadow widths.
const _wide = 1.4;

/// Contact shadows fade out by this height above the floor, in metres.
const _lift = 0.35;

const _maxVerts = 32767;

double clampPitch(double p) => clampD(p, 0.0, maxPitch);

/// A perspective camera on a sphere around a target: [project] gives the
/// screen point and depth, the target landing on the canvas center.
final class Projector {
  double sx = 0;
  double sy = 0;
  double depth = 0;

  final _eye = Float64List(3);
  final _f = Float64List(3);
  final _r = Float64List(3);
  final _u = Float64List(3);
  double _focal = 1;
  double _cx = 0;
  double _cy = 0;

  void set(
    double yawDeg,
    double pitchDeg,
    List<double> target,
    double dist,
    double focal,
    double cx,
    double cy,
  ) {
    final yaw = yawDeg * deg;
    final pitch = clampPitch(pitchDeg) * deg;
    final cp = math.cos(pitch);
    _f[0] = -cp * math.sin(yaw);
    _f[1] = -math.sin(pitch);
    _f[2] = -cp * math.cos(yaw);
    for (var i = 0; i < 3; i++) {
      _eye[i] = target[i] - _f[i] * dist;
    }
    final n = math.sqrt(_f[0] * _f[0] + _f[2] * _f[2]);
    _r[0] = -_f[2] / n;
    _r[1] = 0;
    _r[2] = _f[0] / n;
    _u[0] = _r[1] * _f[2] - _r[2] * _f[1];
    _u[1] = _r[2] * _f[0] - _r[0] * _f[2];
    _u[2] = _r[0] * _f[1] - _r[1] * _f[0];
    _focal = focal;
    _cx = cx;
    _cy = cy;
  }

  /// Sets [sx], [sy] to how far a direction runs right and down the screen.
  void across(double x, double y, double z) {
    sx = x * _r[0] + y * _r[1] + z * _r[2];
    sy = -(x * _u[0] + y * _u[1] + z * _u[2]);
  }

  void project(double x, double y, double z) {
    final dx = x - _eye[0];
    final dy = y - _eye[1];
    final dz = z - _eye[2];
    depth = dx * _f[0] + dy * _f[1] + dz * _f[2];
    final s = _focal / depth;
    sx = _cx + (dx * _r[0] + dy * _r[1] + dz * _r[2]) * s;
    sy = _cy - (dx * _u[0] + dy * _u[1] + dz * _u[2]) * s;
  }
}

/// The side of one light map on the sheet, in pixels.
const _cell = 128.0;

/// How far from a map's middle a normal that lies across the screen looks.
const _spread = 0.47;

/// How many strengths a worked muscle's light is painted at, a tile each, and
/// how many tiles lie side by side.
const _steps = 64;
const _across = 8;

/// A tile is a pixel a unit: right with the depth in what works, down with
/// the depth in what helps, below which come [_hairs] units of hair whose
/// outline is [_hairline] units down, and a pixel to spare all round.
const _hairs = 32.0;
const _hairline = -40.0;
const _tileWide = 2 * Skin.rim + 2;
const _tileTall = _tileWide + _hairs;

/// 0 up to [a], 1 from [b], smooth between them.
double _ease(double a, double b, double x) {
  final t = clampD((x - a) / (b - a), 0, 1);
  return t * t * (3 - 2 * t);
}

/// The figure's colours for one palette: each surface fully lit, the light
/// they are drawn in, the outline, the floor and the shadows. Made once a
/// palette, as the light takes a few milliseconds to paint.
final class Tones {
  factory Tones(Palette p) => _made[p] ??= Tones._(p);

  Tones._(Palette p) {
    final bg = p.bg, fg = p.fg, g = p.fg2, a = p.accent;
    Color mix(Color x, Color y, double t) => oklabLerp(x, y, t);
    int argb(Color x) => x.toARGB32();
    const white = Color(0xFFFFFFFF);
    final well = Color.alphaBlend(p.fill, p.elevated);
    final Color lo;
    final Color hi;
    if (p.dark) {
      lo = mix(fg, bg, 0.8);
      hi = mix(fg, bg, 0.1);
      hot = argb(mix(a, white, 0.04));
      _metal = argb(mix(g, white, 0.35));
      _rubber = argb(mix(g, bg, 0.52));
      _pad = argb(mix(g, bg, 0.45));
      hair = argb(mix(fg, bg, 0.52));
      ink = argb(mix(bg, well, 0.15));
    } else {
      lo = mix(fg, bg, 0.36);
      hi = mix(bg, fg, 0.06);
      hot = argb(mix(a, white, 0.12));
      _metal = argb(mix(g, white, 0.55));
      _rubber = argb(mix(fg, bg, 0.36));
      _pad = argb(mix(fg, bg, 0.42));
      hair = argb(mix(bg, fg, 0.44));
      ink = argb(mix(fg, well, 0.25));
    }
    body = argb(hi);
    _paintLight(lo, hi, p.dark);
    final f = withAlpha(fg, p.dark ? 0.07 : 0.05);
    floor = ui.Paint()
      ..shader = ui.Gradient.radial(
        ui.Offset.zero,
        1,
        [f, f, withAlpha(f, 0)],
        const [0, 0.35, 1],
      );
    final s = p.dark ? 0x90 : 0x40;
    shadow = ui.Paint()
      ..shader = ui.Gradient.radial(
        ui.Offset.zero,
        1,
        [
          for (final k in const [1.0, 0.8, 0.45, 0.16, 0.03, 0.0])
            Color((s * k).round() << 24),
        ],
        const [0, 0.2, 0.45, 0.7, 0.88, 1],
      );
  }

  static final _made = Expando<Tones>();

  late final int ink;
  late final int body;
  late final int hair;

  /// What a muscle that works, or a stretch that is felt, is lit in.
  late final int hot;
  late final int _metal;
  late final int _rubber;
  late final int _pad;

  /// What a surface's colour is multiplied by, looked up by where its normal
  /// points on screen: a map for matte surfaces, one for metal beside it,
  /// then plain white for the outline.
  late final ui.ImageShader light;
  late final ui.Image _lightImage;
  final _lit = Float32List((_grid + 1) * (_grid + 1));
  final _ramp = Int32List(256);
  static const _grid = 64;

  ui.ImageShader? _muscles;
  bool _painting = false;

  /// Counts the palettes whose [muscles] are painted, for the figures that
  /// wait for theirs.
  static final painted = ValueNotifier(0);
  late final ui.Paint floor;
  late final ui.Paint shadow;

  int of(Tone t) => switch (t) {
    Tone.metal => _metal,
    Tone.rubber => _rubber,
    Tone.pad => _pad,
  };

  /// How much light a surface gets, 0 to 1, whose normal points [x] right,
  /// [y] up and [z] to the eye: a wide key light from above left, the sky,
  /// and an edge light from behind.
  static double _shine(double x, double y, double z, bool dark, bool metal) {
    final key = _ease(-0.35, 1, -0.42 * x + 0.74 * y + 0.52 * z);
    double band(double at, double wide) =>
        math.exp(-math.pow((y - at) / wide, 2));
    if (metal) {
      return 0.25 +
          0.35 * key +
          0.5 * band(0.55, 0.16) +
          0.18 * band(-0.35, 0.12);
    }
    final away = 1 - z;
    final l = 0.11 + 0.74 * key + 0.09 * y;
    return dark
        ? l +
              0.75 *
                  math.pow(away, 2.6) *
                  _ease(-0.5, 0.75, 0.75 * x + 0.65 * y) -
              0.1 * math.pow(away, 2) * (1 - _ease(-0.5, 0.4, y))
        : l +
              0.16 -
              0.34 * math.pow(away, 2.2) +
              0.28 * math.pow(away, 3) * _ease(0.1, 0.9, 0.7 * (x + y));
  }

  void _paintLight(Color lo, Color hi, bool dark) {
    for (var i = 0; i < 256; i++) {
      final c = oklabLerp(lo, hi, i / 255).toARGB32();
      _ramp[i] = _ratio(c, body);
    }
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    final at = [for (var i = 0; i <= _grid; i++) i / _grid * _cell];
    double lean(double at) => (at / _cell - 0.5) / _spread;
    for (final metal in const [false, true]) {
      var k = 0;
      _tile(c, metal ? _cell : 0, 0, at, at, (u, v) {
        final x = lean(u), y = -lean(v);
        final q = math.max(1.0, math.sqrt(x * x + y * y));
        final z = math.sqrt(math.max(0, 1 - (x * x + y * y) / (q * q)));
        final l = clampD(_shine(x / q, y / q, z, dark, metal), 0, 1);
        if (!metal) _lit[k++] = l;
        return _ramp[(l * 255).round()];
      });
    }
    c.drawRect(
      const ui.Rect.fromLTWH(_cell * 2, 0, _cell, _cell),
      ui.Paint()..color = const Color(0xFFFFFFFF),
    );
    final side = _cell.toInt();
    _lightImage = rec.endRecording().toImageSync(side * 3, side);
    light = _shader(_lightImage);
  }

  /// What [light]'s matte map holds at ([u], [v]).
  int lightAt(double u, double v) {
    final x = u / _cell * _grid, y = v / _cell * _grid;
    final i = x.floor(), j = y.floor();
    final fx = x - i, fy = y - j;
    final k = j * (_grid + 1) + i, below = k + _grid + 1;
    final top = _lit[k] + (_lit[k + 1] - _lit[k]) * fx;
    final low = _lit[below] + (_lit[below + 1] - _lit[below]) * fx;
    return _ramp[((top + (low - top) * fy) * 255).round()];
  }

  /// [light] and, below it, the skin's colour by how deep in the worked
  /// muscles it is, at each of [_steps] strengths, so that a muscle ends on a
  /// clean line inside a triangle. It is painted in the background, once a
  /// palette, from when it is first asked for, and is null until then.
  ui.ImageShader? get muscles {
    if (_muscles == null && !_painting) {
      final rec = ui.PictureRecorder();
      _paintMuscles(ui.Canvas(rec));
      final picture = rec.endRecording();
      final w = (_tileWide * _across).toInt();
      final h = (_cell + _tileTall * _steps / _across).toInt();
      if (!Motions.apart) {
        return _muscles = _shader(picture.toImageSync(w, h));
      }
      _painting = true;
      picture
          .toImage(w, h)
          .then<void>(
            (image) {
              _muscles = _shader(image);
              painted.value++;
            },
            // Painting fails while the app is out of sight: ask again later.
            onError: (Object _) {
              _painting = false;
            },
          )
          .whenComplete(picture.dispose);
    }
    return _muscles;
  }

  void _paintMuscles(ui.Canvas c) {
    c.drawImage(_lightImage, ui.Offset.zero, ui.Paint());
    const rim = Skin.rim, soft = Focus.soft;
    final edge = [for (var i = -4; i <= 4; i++) i / 4 * soft];
    final works = [-rim - 1, ...edge, rim + 1];
    final helps = [
      -rim - _hairs - 1,
      for (var i = -4; i <= 4; i++) _hairline + i / 4,
      -rim - 2,
      -rim - 1,
      ...edge,
      rim + 1,
    ];
    for (var k = 0; k < _steps; k++) {
      final (x, y) = _tileAt(k);
      _tile(
        c,
        x,
        y,
        [for (final a in works) a + rim + 1],
        [for (final b in helps) b + rim + _hairs + 1],
        (u, v) {
          final a = u - rim - 1, b = v - rim - _hairs - 1;
          return b < -rim - 1
              ? _mix(body, hair, _ease(-1, 1, _hairline - b))
              : _mix(body, hot, Focus.share(a, b) * k / (_steps - 1));
        },
      );
    }
  }

  static (double, double) _tileAt(int k) =>
      (k % _across * _tileWide, _cell + k ~/ _across * _tileTall);

  /// Paints a tile at ([x], [y]) on [c] that is [color] at each of [xs]
  /// across and [ys] down, and even between them.
  static void _tile(
    ui.Canvas c,
    double x,
    double y,
    List<double> xs,
    List<double> ys,
    int Function(double, double) color,
  ) {
    final n = xs.length;
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.fromList([
        for (final v in ys)
          for (final u in xs) ...[x + u, y + v],
      ]),
      colors: Int32List.fromList([
        for (final v in ys)
          for (final u in xs) color(u, v),
      ]),
      indices: Uint16List.fromList([
        for (var j = 0; j < ys.length - 1; j++)
          for (var i = j * n; i < j * n + n - 1; i++) ...[
            i,
            i + 1,
            i + n,
            i + 1,
            i + n + 1,
            i + n,
          ],
      ]),
    );
    c.drawVertices(vertices, ui.BlendMode.dst, ui.Paint());
    vertices.dispose();
  }

  static ui.ImageShader _shader(ui.Image image) => ui.ImageShader(
    image,
    ui.TileMode.clamp,
    ui.TileMode.clamp,
    Float64List.fromList([for (var i = 0; i < 16; i++) i % 5 == 0 ? 1 : 0]),
    filterQuality: ui.FilterQuality.low,
  );
}

/// Each bone's print on the floor for its contact shadow: from [0] to [1]
/// along it, [2] toward its front, [3] wide.
const _print = <Bone, List<double>>{
  Bone.pelvis: [-0.04, 0.08, -0.02, 0.15],
  Bone.waist: [0.0, 0.18, 0.0, 0.14],
  Bone.chest: [0.0, 0.26, 0.01, 0.16],
  Bone.neck: [0.0, 0.1, 0.0, 0.05],
  Bone.head: [0.0, 0.17, 0.02, 0.09],
  Bone.armL: [0.0, 0.3, 0.0, 0.05],
  Bone.armR: [0.0, 0.3, 0.0, 0.05],
  Bone.forearmL: [0.0, 0.25, 0.0, 0.04],
  Bone.forearmR: [0.0, 0.25, 0.0, 0.04],
  Bone.handL: [0.0, 0.1, 0.0, 0.04],
  Bone.handR: [0.0, 0.1, 0.0, 0.04],
  Bone.thighL: [0.0, 0.43, 0.0, 0.07],
  Bone.thighR: [0.0, 0.43, 0.0, 0.07],
  Bone.shinL: [0.0, 0.43, 0.0, 0.05],
  Bone.shinR: [0.0, 0.43, 0.0, 0.05],
  Bone.footL: [-0.05, 0.14, -0.06, 0.045],
  Bone.footR: [-0.05, 0.14, -0.06, 0.045],
  Bone.toesL: [0.0, 0.05, 0.0, 0.04],
  Bone.toesR: [0.0, 0.05, 0.0, 0.04],
};

/// Everything one figure needs per frame, allocated once and grown only when
/// a heavier scene needs it. Each frame the posed meshes are lit per vertex,
/// back faces dropped, each silhouette edge given an ink line and a fringe
/// that fades to clear, and every triangle sorted far to near into one
/// drawVertices call.
final class Scene {
  Scene({this.still = false});

  /// Whether each frame stands alone. Otherwise gear that faded in the last
  /// frame is slower to turn solid, so it does not blink in motion.
  final bool still;
  final pose = Poser();
  final pr = Projector();
  final _paint = ui.Paint();
  final _over = ui.Paint()..blendMode = ui.BlendMode.src;
  final _ghostLayer = ui.Paint()..color = const Color.fromARGB(_ghost, 0, 0, 0);
  var _xy = Float32List(4096);
  var _uv = Float32List(4096);
  var _dep = Float32List(2048);
  var _col = Int32List(2048);
  var _shade = Int32List(2048);
  var _wp = Float32List(2048 * 3);
  var _tri = Uint16List(4096 * 3);
  var _keys = Uint32List(4096);
  var _keyTri = Int32List(4096);
  var _keys2 = Uint32List(4096);
  var _keyTri2 = Int32List(4096);
  final _counts = Int32List(256);
  var _span = Uint8List(4096);
  var _root = Int32List(2048);
  var _run = Float32List(2048);
  int _nk = 0;
  int _head = 0;
  var _out = Uint16List(4096 * 3);
  var _front = <bool>[];
  var _rim = Int32List(512);
  var _ends = Int32List(1024);
  var _lean = Float32List(4096);
  var _turn = Float32List(4096);
  var _met = Int32List(2048);
  var _ring = Int32List(2048);
  var _seam = Int32List(2048);
  int _ea = 0;
  int _eb = 0;
  double _line = 0;
  double _least = 0;
  int _inked = 0;
  int _nv = 0;
  int _nt = 0;
  int _hot = 0;

  /// How many of the first vertices are skin that looks its colour up in
  /// [Tones.muscles], and where on it their tile is.
  int _skin = 0;
  (double, double) _skinAt = (0, 0);

  /// What the ink is of the bare skin that their outline looks up.
  int _skinInk = 0;
  double _map = 0;
  double _strength = 1;
  final _placed = <Mesh>[];
  var _starts = Int32List(32);
  var _gearAt = Int32List(64);
  final _bones = Float64List((Bone.values.length * 5 + 2) * _marks * 3);
  Motion? _last;
  final _faded = <int>{};
  final _bits = Float32List(1);
  late final _bitsInt = Int32List.view(_bits.buffer);
  Float32List? _fig;
  Float32List? _figNormal;

  /// Draws [motion] at [d] on a [w] by [h] canvas in pixels: [ink] is the
  /// outline's width in pixels, [glow] scales [focus]'s light, and [frame] is
  /// a [Framed.fill] of that canvas, by default the move's [Motion.turning].
  void draw(
    ui.Canvas c,
    double w,
    double h,
    Motion motion,
    double d,
    double breath,
    double yaw,
    double pitch,
    Tones tones,
    Focus? focus,
    double ink, {
    (double, double, double)? frame,
    double glow = 1,
  }) {
    final r = motion.radius;
    final center = motion.center;
    final dist = r * eyeAt;
    final (focal, cx, cy) = frame ?? motion.turning.fill(w, h);
    pr.set(yaw, pitch, center, dist, focal, cx, cy);
    _least = _short * focal / dist;
    motion.pose(pose, d, breath);

    final ring = math.max(r, 1.0);
    _ellipse(c, center[0], center[2], ring, 0, 0, ring, tones.floor);
    for (final b in Bone.values) {
      if (!pose.has(b)) continue;
      final p = _print[b]!;
      final f = pose[b];
      _shadow(c, f.at(0.0, p[0], p[2]), f.at(0.0, p[1], p[2]), p[3], tones);
    }
    for (final g in pose.gear) {
      if (identical(g.mesh, Body.rod)) {
        _shadow(c, g.frame.o, g.frame.at(0.0, g.sy, 0.0), g.sx, tones);
      } else {
        _boxShadow(c, g, tones);
      }
    }

    _nv = 0;
    _nt = 0;
    _nk = 0;
    _skin = 0;
    _placed.clear();
    _hot = tones.hot;
    _map = 0;
    _strength = glow;
    _line = ink;
    _inked = tones.ink;
    _skinInk = _ratio(_inked, tones.body) & 0xFFFFFF;
    final sheet = focus != null && focus.worked ? tones.muscles : null;
    _figure(tones, focus, sheet != null);
    final gear = pose.gear;
    if (_gearAt.length <= gear.length) _gearAt = Int32List(gear.length * 2 + 1);
    for (var k = 0; k < gear.length; k++) {
      final g = gear[k];
      _gearAt[k] = _nv;
      _map = g.tone == Tone.metal ? _cell : 0;
      _part(_look(g), g.frame, g.sx, g.sy, g.sz, tones.of(g.tone));
    }
    _gearAt[gear.length] = _nv;
    _seams();
    if (still || !identical(motion, _last)) _faded.clear();
    _last = motion;
    final ghosts = _ghosts();
    for (var k = 0; k < _placed.length; k++) {
      final g = k > 0 ? gear[k - 1] : null;
      final over = g != null && (_collar(g) || _rod(g, _cable) && !g.held);
      _faces(_placed[k], _starts[k], over ? 0.04 : (g == null ? 0 : _wall(g)));
    }
    _sort();
    var o = 0;
    for (var j = 0; j < _nk; j++) {
      var i = _keyTri[j];
      final end = (i + _span[i]) * 3;
      i *= 3;
      while (i < end) {
        _out[o] = _tri[i];
        _out[o + 1] = _tri[i + 1];
        _out[o + 2] = _tri[i + 2];
        i += 3;
        o += 3;
      }
    }
    _paint.shader = sheet ?? tones.light;
    _over.shader = _paint.shader;
    final solid = _vertices(_col);
    c.drawVertices(solid, ui.BlendMode.modulate, _paint);
    solid.dispose();
    if (!ghosts) return;
    c.saveLayer(null, _ghostLayer);
    final seen = _vertices(_shade);
    c.drawVertices(seen, ui.BlendMode.modulate, _over);
    seen.dispose();
    c.restore();
  }

  ui.Vertices _vertices(Int32List colors) => ui.Vertices.raw(
    ui.VertexMode.triangles,
    Float32List.sublistView(_xy, 0, _nv * 2),
    textureCoordinates: Float32List.sublistView(_uv, 0, _nv * 2),
    colors: Int32List.sublistView(colors, 0, _nv),
    indices: Uint16List.sublistView(_out, 0, _nt * 3),
  );

  /// Fills [paint]'s unit circle over the ellipse on the floor centred at
  /// ([x], [z]) with half-axes ([ux], [uz]) and ([vx], [vz]).
  void _ellipse(
    ui.Canvas c,
    double x,
    double z,
    double ux,
    double uz,
    double vx,
    double vz,
    ui.Paint paint,
  ) {
    pr.project(x, 0, z);
    final cx = pr.sx, cy = pr.sy;
    pr.project(x + ux, 0, z + uz);
    final ax = pr.sx - cx, ay = pr.sy - cy;
    pr.project(x + vx, 0, z + vz);
    final bx = pr.sx - cx, by = pr.sy - cy;
    c
      ..save()
      ..transform(
        Float64List.fromList([
          ax,
          ay,
          0,
          0,
          bx,
          by,
          0,
          0,
          0,
          0,
          1,
          0,
          cx,
          cy,
          0,
          1,
        ]),
      )
      ..drawCircle(ui.Offset.zero, 1, paint)
      ..restore();
  }

  /// A soft shadow under a capsule from [a] to [b] [w] thick, darker the
  /// nearer it is to the floor.
  void _shadow(ui.Canvas c, V a, V b, double w, Tones tones) {
    final h = math.min(a.y, b.y) - w;
    if (h >= _lift) return;
    final k = 1 - math.max(h, 0.0) / _lift;
    final paint = tones.shadow
      ..color = Color.fromARGB((255 * k * k).toInt(), 0, 0, 0);
    final dx = b.x - a.x, dz = b.z - a.z;
    final len = math.sqrt(dx * dx + dz * dz);
    final ux = len > 1e-4 ? dx / len : 1.0;
    final uz = len > 1e-4 ? dz / len : 0.0;
    final half = len / 2 + w;
    final wide = w * 1.25;
    _ellipse(
      c,
      (a.x + b.x) / 2,
      (a.z + b.z) / 2,
      ux * half,
      uz * half,
      -uz * wide,
      ux * wide,
      paint,
    );
  }

  /// The shadow of a box or a ball, as long and as wide as it lies on the
  /// floor; none for a wall, on which it would show as a stain.
  void _boxShadow(ui.Canvas c, Placed g, Tones tones) {
    final o = g.frame.o;
    final (half, tall, wall) = _lies(g);
    if (wall) return;
    final w = math.max(_flat(half[1]), 1e-3);
    final along = half[0] * math.max(0, 1 - w / _flat(half[0]));
    final at = V(o.x, o.y - tall + w, o.z), to = V(along.x, 0, along.z);
    _shadow(c, at - to, at + to, w, tones);
  }

  double _flat(V v) => V(v.x, 0, v.z).len;

  /// How box [g] lies: half of each side, the longest over the floor first,
  /// half its height, and whether it is a wall.
  (List<V>, double, bool) _lies(Placed g) {
    final f = g.frame;
    final half = [f.x * (g.sx / 2), f.y * (g.sy / 2), f.z * (g.sz / 2)]
      ..sort((a, b) => _flat(b).compareTo(_flat(a)));
    final tall = half.fold(0.0, (y, v) => y + v.y.abs());
    return (half, tall, tall > _flat(half[1]) && _flat(half[0]) > 0.25);
  }

  /// How much nearer than it is [g] sorts if it is a wall or a low plate, 0 if
  /// not: the body is all on one side of a wall, so it is behind all of the body
  /// or in front of it, and everything stands on the plate.
  double _wall(Placed g) {
    if (!identical(g.mesh, Body.box)) return 0;
    final (half, tall, wall) = _lies(g);
    if (g.frame.o.y + tall < 0.08) return -_clear;
    if (!wall) return 0;
    final e = pr._eye, o = g.frame.o, n = half[1];
    final eye = (V(e[0], e[1], e[2]) - o).dot(n);
    return eye * (pose[Bone.pelvis].o - o).dot(n) > 0 ? -_clear : _clear;
  }

  void _grow(int verts, int tris) {
    if (_nv + verts > _col.length) {
      final n = math.max(_col.length * 2, _nv + verts);
      Float32List f(Float32List a, int size) =>
          Float32List(size)..setRange(0, a.length, a);
      Int32List i(Int32List a, int size) =>
          Int32List(size)..setRange(0, a.length, a);
      _xy = f(_xy, n * 2);
      _uv = f(_uv, n * 2);
      _dep = f(_dep, n);
      _col = i(_col, n);
      _shade = i(_shade, n);
      _wp = f(_wp, n * 3);
      _lean = f(_lean, n * 2);
      _turn = f(_turn, n * 2);
      _met = i(_met, n);
      _ring = i(_ring, n);
      _seam = i(_seam, n);
      _root = i(_root, n);
      _run = f(_run, n);
    }
    if (_nt + tris > _keys.length) {
      final n = math.max(_keys.length * 2, _nt + tris);
      _tri = Uint16List(n * 3)..setRange(0, _tri.length, _tri);
      _keys = Uint32List(n)..setRange(0, _keys.length, _keys);
      _keyTri = Int32List(n)..setRange(0, _keyTri.length, _keyTri);
      _keys2 = Uint32List(n);
      _keyTri2 = Int32List(n);
      _span = Uint8List(n)..setRange(0, _span.length, _span);
      _out = Uint16List(n * 3);
    }
  }

  bool _place(Mesh mesh) {
    if (_nv + mesh.verts > _maxVerts) return false;
    _grow(mesh.verts, 0);
    if (_placed.length == _starts.length) {
      _starts = Int32List(_starts.length * 2)
        ..setRange(0, _starts.length, _starts);
    }
    _starts[_placed.length] = _nv;
    _placed.add(mesh);
    return true;
  }

  /// Queues a triangle; the key sorts far ones first and keeps the order of
  /// equal depths.
  void _add(int a, int b, int c, double depth) {
    _bits[0] = depth;
    _keys[_nk] = ~_bitsInt[0] & 0xFFFFFFFF;
    _keyTri[_nk++] = _nt;
    _head = _nt;
    _span[_nt] = 0;
    _also(a, b, c);
  }

  /// Sorts the keys far to near, keeping the order of equal depths: a stable
  /// radix sort, byte by byte.
  void _sort() {
    var keys = _keys, tris = _keyTri, to = _keys2, toTri = _keyTri2;
    for (var shift = 0; shift < 32; shift += 8) {
      _counts.fillRange(0, 256, 0);
      for (var j = 0; j < _nk; j++) {
        _counts[(keys[j] >> shift) & 0xFF]++;
      }
      var sum = 0;
      for (var b = 0; b < 256; b++) {
        final c = _counts[b];
        _counts[b] = sum;
        sum += c;
      }
      for (var j = 0; j < _nk; j++) {
        final b = (keys[j] >> shift) & 0xFF;
        final at = _counts[b]++;
        to[at] = keys[j];
        toTri[at] = tris[j];
      }
      (keys, to) = (to, keys);
      (tris, toTri) = (toTri, tris);
    }
  }

  /// Queues a triangle to sort and draw with the last one [_add]ed.
  void _also(int a, int b, int c) {
    _tri[_nt * 3] = a;
    _tri[_nt * 3 + 1] = b;
    _tri[_nt * 3 + 2] = c;
    _span[_head]++;
    _nt++;
  }

  void _part(Mesh mesh, Frame f, double sx, double sy, double sz, int color) {
    if (!_place(mesh)) return;
    final p = mesh.pos;
    final n = mesh.norm;
    final o = f.o, fx = f.x, fy = f.y, fz = f.z;
    for (var i = 0; i < mesh.verts; i++) {
      final lx = p[i * 3] * sx, ly = p[i * 3 + 1] * sy, lz = p[i * 3 + 2] * sz;
      final ax = n[i * 3] / sx, ay = n[i * 3 + 1] / sy, az = n[i * 3 + 2] / sz;
      _vertex(
        _nv + i,
        o.x + fx.x * lx + fy.x * ly + fz.x * lz,
        o.y + fx.y * lx + fy.y * ly + fz.y * lz,
        o.z + fx.z * lx + fy.z * ly + fz.z * lz,
        fx.x * ax + fy.x * ay + fz.x * az,
        fx.y * ax + fy.y * ay + fz.y * az,
        fx.z * ax + fy.z * ay + fz.z * az,
        color,
        0,
      );
    }
    _nv += mesh.verts;
  }

  /// The [Figure] mesh bent to the pose, darker in its [Skin]'s hollows; each
  /// vertex takes its share of [focus]'s light, but for the hair. With
  /// [sheet] it is lit here and looks its colour up in [Tones.muscles].
  void _figure(Tones tones, Focus? focus, bool sheet) {
    final mesh = Figure.mesh;
    if (!_place(mesh)) return;
    final n = mesh.verts * 3;
    final fig = _fig?.length == n ? _fig! : (_fig = Float32List(n));
    final norm = _figNormal?.length == n
        ? _figNormal!
        : (_figNormal = Float32List(n));
    Figure.pose(pose, fig, norm: norm);
    final skin = Skin.current;
    final glow = _strength > 0 ? focus?.figure : null;
    final depths = sheet ? focus!.depths : null;
    final (left, top) = _skinAt = Tones._tileAt(
      (_strength * (_steps - 1)).round(),
    );
    for (var i = 0; i < mesh.verts; i++) {
      final hair = skin.hair[i] > Skin.edge;
      _vertex(
        _nv + i,
        fig[i * 3],
        fig[i * 3 + 1],
        fig[i * 3 + 2],
        norm[i * 3],
        norm[i * 3 + 1],
        norm[i * 3 + 2],
        hair ? tones.hair : tones.body,
        hair ? 0 : glow?[i] ?? 0,
      );
      final v = _nv + i;
      if (depths != null) {
        _col[v] = tones.lightAt(_uv[v * 2], _uv[v * 2 + 1]);
        final b = skin.hairy(i)
            ? clampD(
                _hairline - (skin.hair[i] - Skin.edge) / 6,
                -Skin.rim - _hairs,
                -Skin.rim,
              )
            : depths.$2[i];
        _uv[v * 2] = left + depths.$1[i] + Skin.rim + 1;
        _uv[v * 2 + 1] = top + b + Skin.rim + _hairs + 1;
      }
      _col[v] = _dim(_col[v], skin.shade[i]);
    }
    _nv += mesh.verts;
    _skin = sheet ? _nv : 0;
  }

  /// Marks where two lengths of one long item of gear meet end to end: it is
  /// drawn as one thing, with no line across it there.
  void _seams() {
    final gear = pose.gear;
    _seam.fillRange(0, _nv, 0);
    for (var k = 1; k < gear.length; k++) {
      if (gear[k].piece <= 0) continue;
      final a = gear[k - 1].frame.o, b = gear[k].frame.o;
      final ux = b.x - a.x, uy = b.y - a.y, uz = b.z - a.z;
      var far = -double.maxFinite;
      for (var v = _gearAt[k - 1]; v < _gearAt[k]; v++) {
        far = math.max(
          far,
          _wp[v * 3] * ux + _wp[v * 3 + 1] * uy + _wp[v * 3 + 2] * uz,
        );
      }
      final near = 1e-3 * (ux * ux + uy * uy + uz * uz);
      for (var v = _gearAt[k - 1]; v < _gearAt[k + 1]; v++) {
        if ((_wp[v * 3] * ux + _wp[v * 3 + 1] * uy + _wp[v * 3 + 2] * uz - far)
                .abs() <
            near) {
          _seam[v] = k;
        }
      }
    }
  }

  /// Moves each item of fixed gear that hides some of the body out of the
  /// solid pass into the see-through one; false if none does.
  bool _ghosts() {
    final gear = pose.gear;
    var n = 0;
    for (final b in Bone.values) {
      if (!pose.has(b)) continue;
      for (var i = 0; i < _marks; i++) {
        for (final x in b == Bone.head ? _headRows : _row) {
          n = _mark(n, b, i, x, 0);
        }
      }
    }
    var wide = n;
    for (final b in _faded.isEmpty ? const <Bone>[] : Bone.values) {
      if (!pose.has(b) || b == Bone.handL || b == Bone.handR) continue;
      for (var i = 0; i < _marks; i++) {
        final r = _print[b]![3] * _wide * (i % 3 + 1) / 3;
        _mark(wide, b, i, 0, 0);
        final far = _bones[wide + 2];
        wide = _mark(wide, b, i, -r, 0, far);
        wide = _mark(wide, b, i, r, 0, far);
        wide = _mark(wide, b, i, 0, -r, far);
        wide = _mark(wide, b, i, 0, r, far);
      }
    }
    _shade.fillRange(0, _nv, 0);
    var any = false;
    var i = 0;
    while (i < gear.length) {
      var j = i + 1;
      while (j < gear.length && gear[j].piece > 0) {
        j++;
      }
      var front = false;
      if (!gear[i].held && !_rod(gear[i], _slim) && _wall(gear[i]) >= 0) {
        final was = _faded.contains(i);
        for (var k = i; k < j; k++) {
          front = front || _hides(k, was ? wide : n, was ? 1 : _hidden);
        }
      }
      front ? _faded.add(i) : _faded.remove(i);
      if (front) {
        for (var v = _gearAt[i]; v < _gearAt[j]; v++) {
          _shade[v] = _col[v];
          _col[v] = _col[v] & 0xFFFFFF;
        }
      }
      any = any || front;
      i = j;
    }
    return any;
  }

  /// Puts place [i] along bone [b], [x] and [z] metres off its axis, at [n] in
  /// [_bones], and returns where the next one goes. It counts as no deeper than
  /// [far], so the wall a limb leans on is not in front of the limb.
  int _mark(int n, Bone b, int i, double x, double z, [double far = 1e9]) {
    final p = _print[b]!;
    final y = p[0] + (p[1] - p[0]) * i / (_marks - 1);
    final at = pose[b].at(x, y, p[2] + z);
    pr.project(at.x, at.y, at.z);
    _bones[n] = pr.sx;
    _bones[n + 1] = pr.sy;
    _bones[n + 2] = math.min(pr.depth, far);
    return n + 3;
  }

  /// Whether [g] is a rod with a radius under [r] metres.
  bool _rod(Placed g, double r) => identical(g.mesh, Body.rod) && g.sx < r;

  /// Whether item [k] of the gear in the last frame drawn was see-through.
  @visibleForTesting
  bool seeThrough(int k) => _shade[_gearAt[k]] != 0;

  /// Whether item [k] of the gear hides [least] of the [bones] numbers in
  /// [_bones]. The skeleton answers for every body alike, where skin would not.
  bool _hides(int k, int bones, int least) {
    final from = _gearAt[k], to = _gearAt[k + 1];
    var x0 = double.maxFinite, x1 = -double.maxFinite;
    var y0 = double.maxFinite, y1 = -double.maxFinite;
    var near = double.maxFinite;
    for (var v = from; v < to; v++) {
      x0 = math.min(x0, _xy[v * 2]);
      x1 = math.max(x1, _xy[v * 2]);
      y0 = math.min(y0, _xy[v * 2 + 1]);
      y1 = math.max(y1, _xy[v * 2 + 1]);
      near = math.min(near, _dep[v]);
    }
    final mesh = _look(pose.gear[k]);
    var n = 0;
    for (var v = 0; v < bones; v += 3) {
      final x = _bones[v], y = _bones[v + 1], depth = _bones[v + 2];
      if (depth > near &&
          x >= x0 &&
          x <= x1 &&
          y >= y0 &&
          y <= y1 &&
          _covers(mesh, from, x, y, depth) &&
          ++n == least) {
        return true;
      }
    }
    return false;
  }

  /// Whether a front face of [mesh], whose vertices start at [base], covers
  /// the screen point [x], [y] nearer the camera there than [depth].
  bool _covers(Mesh mesh, int base, double x, double y, double depth) {
    final t = mesh.tri;
    for (var k = 0; k < mesh.tris; k++) {
      final a = base + t[k * 3],
          b = base + t[k * 3 + 1],
          c = base + t[k * 3 + 2];
      final ax = _xy[a * 2], ay = _xy[a * 2 + 1];
      final bx = _xy[b * 2], by = _xy[b * 2 + 1];
      final cx = _xy[c * 2], cy = _xy[c * 2 + 1];
      final area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay);
      if (area >= 0) continue;
      final wa = ((bx - x) * (cy - y) - (cx - x) * (by - y)) / area;
      final wb = ((cx - x) * (ay - y) - (ax - x) * (cy - y)) / area;
      final wc = 1 - wa - wb;
      if (wa < 0 || wb < 0 || wc < 0) continue;
      if (wa * _dep[a] + wb * _dep[b] + wc * _dep[c] < depth) return true;
    }
    return false;
  }

  void _vertex(
    int v,
    double x,
    double y,
    double z,
    double nx,
    double ny,
    double nz,
    int color,
    double glow,
  ) {
    pr.project(x, y, z);
    _xy[v * 2] = pr.sx;
    _xy[v * 2 + 1] = pr.sy;
    _dep[v] = pr.depth;
    _wp[v * 3] = x;
    _wp[v * 3 + 1] = y;
    _wp[v * 3 + 2] = z;
    final nl = math.sqrt(nx * nx + ny * ny + nz * nz);
    final ux = nx / nl, uy = ny / nl, uz = nz / nl;
    pr.across(ux, uy, uz);
    _lean[v * 2] = pr.sx;
    _lean[v * 2 + 1] = pr.sy;
    _uv[v * 2] = _map + _cell * (0.5 + _spread * pr.sx);
    _uv[v * 2 + 1] = _cell * (0.5 + _spread * pr.sy);
    var c = color;
    if (glow > 0 && _strength > 0) c = _mix(c, _hot, glow * _strength);
    _col[v] = c;
  }

  /// Queues the front faces of [mesh], whose vertices start at [base], and
  /// the outline along its silhouette, sorted as if [near] metres nearer.
  void _faces(Mesh mesh, int base, double near) {
    _grow(0, 3 * mesh.tris);
    if (_front.length < mesh.tris) _front = List.filled(mesh.tris, false);
    final edges = mesh.edges;
    final t = mesh.tri;
    for (var k = 0; k < mesh.tris; k++) {
      final a = base + t[k * 3],
          b = base + t[k * 3 + 1],
          c = base + t[k * 3 + 2];
      final area =
          (_xy[b * 2] - _xy[a * 2]) * (_xy[c * 2 + 1] - _xy[a * 2 + 1]) -
          (_xy[c * 2] - _xy[a * 2]) * (_xy[b * 2 + 1] - _xy[a * 2 + 1]);
      _front[k] = area < 0;
      if (area >= 0) continue;
      // The end of a length, inside the gear where it meets the next.
      final s = _seam[a];
      if (s != 0 && s == _seam[b] && s == _seam[c]) continue;
      _add(a, b, c, (_dep[a] + _dep[b] + _dep[c]) / 3 - near);
    }
    var rims = 0;
    for (var k = 0; k < edges.length; k += 6) {
      if (_front[edges[k + 2]] != (edges[k + 5] >= 0 && _front[edges[k + 5]])) {
        if (rims == _rim.length) {
          _rim = Int32List(rims * 2)..setRange(0, rims, _rim);
        }
        _rim[rims++] = k;
      }
    }
    final weld = _weld(mesh);
    _turn.fillRange(base * 2, (base + mesh.verts) * 2, 0);
    _met.fillRange(base, base + mesh.verts, 0);
    _ring.fillRange(base, base + mesh.verts, -1);
    if (_ends.length < rims * 2) _ends = Int32List(rims * 2);
    var n = 0;
    var corners = 0;
    for (var i = 0; i < rims; i++) {
      if (!_edge(mesh, base, _rim[i])) continue;
      _ends[n * 2] = _ea;
      _ends[n * 2 + 1] = _eb;
      n++;
    }
    if (identical(mesh, Figure.mesh)) n = _long(n, base, mesh.verts);
    for (var i = 0; i < n; i++) {
      final a = _ends[i * 2], b = _ends[i * 2 + 1];
      final dx = _xy[b * 2] - _xy[a * 2], dy = _xy[b * 2 + 1] - _xy[a * 2 + 1];
      final len = math.sqrt(dx * dx + dy * dy);
      corners +=
          _meet(a, -dy / len, dx / len, base, weld) +
          _meet(b, -dy / len, dx / len, base, weld);
    }
    final rings = _line > 0 ? 3 : 1;
    final sink = _inkSink - near;
    if (_nv + rings * corners > _maxVerts) return;
    _grow(rings * corners, 2 * rings * n);
    for (var i = 0; i < n; i++) {
      final a = _ends[i * 2], b = _ends[i * 2 + 1];
      final a2 = _ringOf(a, base, weld), b2 = _ringOf(b, base, weld);
      _add(a, b, b2, (_dep[a] + _dep[b]) / 2 + sink);
      _also(a, b2, a2);
      for (var r = 1; r < rings; r++) {
        _also(a2 + r - 1, b2 + r - 1, b2 + r);
        _also(a2 + r - 1, b2 + r, a2 + r);
      }
    }
  }

  /// Drops the runs of outline too short to be a limb's edge, such as those
  /// in a fold of skin, and returns how many ends stay.
  int _long(int n, int base, int verts) {
    for (var v = base; v < base + verts; v++) {
      _root[v] = v;
      _run[v] = 0;
    }
    int root(int v) {
      while (_root[v] != v) {
        v = _root[v] = _root[_root[v]];
      }
      return v;
    }

    for (var i = 0; i < n; i++) {
      _root[root(_ends[i * 2])] = root(_ends[i * 2 + 1]);
    }
    for (var i = 0; i < n; i++) {
      final a = _ends[i * 2], b = _ends[i * 2 + 1];
      final x = _xy[b * 2] - _xy[a * 2], y = _xy[b * 2 + 1] - _xy[a * 2 + 1];
      _run[root(a)] += math.sqrt(x * x + y * y);
    }
    var m = 0;
    for (var i = 0; i < n; i++) {
      if (_run[root(_ends[i * 2])] < _least) continue;
      _ends[m * 2] = _ends[i * 2];
      _ends[m * 2 + 1] = _ends[i * 2 + 1];
      m++;
    }
    return m;
  }

  int _meet(int v, double x, double y, int base, Int32List weld) {
    final w = weld[v - base];
    final at = base + (w < 0 ? v - base : w);
    _turn[at * 2] += x;
    _turn[at * 2 + 1] += y;
    return _met[at]++ == 0 ? 1 : 0;
  }

  /// Reads the silhouette edge at [k] of [mesh]'s edges; false for one that
  /// lies along a seam or has no length on screen.
  bool _edge(Mesh mesh, int base, int k) {
    final edges = mesh.edges;
    final one = _front[edges[k + 2]];
    _ea = base + (one ? edges[k] : edges[k + 4]);
    _eb = base + (one ? edges[k + 1] : edges[k + 3]);
    if (_seam[_ea] != 0 && _seam[_ea] == _seam[_eb]) return false;
    final dx = _xy[_eb * 2] - _xy[_ea * 2],
        dy = _xy[_eb * 2 + 1] - _xy[_ea * 2 + 1];
    return dx * dx + dy * dy >= 1e-6;
  }

  /// The outline's ring of vertices out from [v], the first of them: along
  /// the surface's normal on a smooth surface, along the mean of the meeting
  /// edges' normals at a crisp corner, mitred up to [_miter].
  int _ringOf(int v, int base, Int32List weld) {
    final w = weld[v - base];
    final at = w < 0 ? v : base + w;
    if (_ring[at] >= 0) return _ring[at];
    _ring[at] = _nv;
    var x = _lean[v * 2];
    var y = _lean[v * 2 + 1];
    var s = math.min(1 / math.sqrt(x * x + y * y), 1 / _edgeOn);
    if (w >= 0) {
      x = _turn[at * 2] / _met[at];
      y = _turn[at * 2 + 1] / _met[at];
      s = math.min(1 / (x * x + y * y), _miter * _miter);
    }
    if (x.isNaN || y.isNaN) {
      s = 0;
      x = 0;
      y = 0;
    }
    if (_met[at] == 1 && _seam[v] == 0) s *= _tip;
    x *= s;
    y *= s;
    final c = (_col[v] >>> 24) != 0 ? _inked : 0;
    final g = (_shade[v] >>> 24) != 0 ? _inked : 0;
    final out = math.max(_line, _fringe);
    _put(v, x * _fringe, y * _fringe, c, g);
    _put(v, x * out, y * out, c, g);
    _put(
      v,
      x * (out + _fringe),
      y * (out + _fringe),
      c & 0xFFFFFF,
      g & 0xFFFFFF,
    );
    return _ring[at];
  }

  void _put(int v, double dx, double dy, int c, int s) {
    _xy[_nv * 2] = _xy[v * 2] + dx;
    _xy[_nv * 2 + 1] = _xy[v * 2 + 1] + dy;
    _col[_nv] = v < _skin ? _skinInk | c & 0xFF000000 : c;
    _shade[_nv] = s;
    _uv[_nv * 2] = v < _skin ? _skinAt.$1 + 1 : _cell * 2.5;
    _uv[_nv * 2 + 1] = v < _skin ? _skinAt.$2 + _hairs + 1 : _cell / 2;
    _nv++;
  }
}

final _welds = Expando<Int32List>();

/// Per mesh, each vertex's first twin at the same point, or -1 when it has
/// none: a crisp crease gives a corner a vertex per face.
Int32List _weld(Mesh mesh) => _welds[mesh] ??= () {
  final w = Int32List.fromList([for (var i = 0; i < mesh.verts; i++) i]);
  int root(int v) {
    var r = v;
    while (w[r] != r) {
      r = w[r];
    }
    return r;
  }

  void join(int a, int b) {
    final x = root(a), y = root(b);
    w[math.max(x, y)] = math.min(x, y);
  }

  final e = mesh.edges;
  for (var k = 0; k < e.length; k += 6) {
    if (e[k + 5] >= 0) {
      join(e[k], e[k + 3]);
      join(e[k + 1], e[k + 4]);
    }
  }
  final twins = Int32List(mesh.verts);
  for (var v = 0; v < w.length; v++) {
    twins[root(v)]++;
  }
  return Int32List.fromList([
    for (var v = 0; v < mesh.verts; v++) twins[root(v)] == 1 ? -1 : root(v),
  ]);
}();

/// [a] moved [t] of the way to [b], channel by channel.
int _mix(int a, int b, double t) {
  int ch(int s) {
    final x = (a >> s) & 0xFF;
    return (x + (((b >> s) & 0xFF) - x) * t).toInt() << s;
  }

  return (a & 0xFF000000) | ch(16) | ch(8) | ch(0);
}

/// What [c] is of [by], channel by channel, with [c]'s opacity.
int _ratio(int c, int by) {
  int ch(int s) =>
      math.min(((c >> s) & 0xFF) * 255 ~/ math.max((by >> s) & 0xFF, 1), 255) <<
      s;
  return (c & 0xFF000000) | ch(16) | ch(8) | ch(0);
}

/// [c] at [k] of 255 of its brightness.
int _dim(int c, int k) {
  int ch(int s) => ((c >> s) & 0xFF) * k ~/ 255 << s;
  return (c & 0xFF000000) | ch(16) | ch(8) | ch(0);
}

/// Whether [g] is a short sleeve round a longer bar, which draws over the
/// bar it wraps.
bool _collar(Placed g) =>
    identical(g.mesh, Body.rod) && g.sx > 0.018 && g.sx <= 0.06 && g.sy < 0.08;

/// The mesh [g] is drawn with: a rod wider than it is long is a weight plate.
Mesh _look(Placed g) =>
    identical(g.mesh, Body.rod) && g.sx > 0.06 && g.sy < g.sx ? _plate : g.mesh;

/// A weight plate of radius 1 from y = 0 to y = 1: its rim bevelled, its
/// faces dished round a hub.
final Mesh _plate = () {
  const n = 40;
  const face = [
    (0.0, 0.0),
    (0.2, 0.0),
    (0.24, 0.1),
    (0.72, 0.1),
    (0.78, 0.0),
    (0.96, 0.0),
    (1.0, 0.16),
  ];
  final line = [...face, for (final (r, y) in face.reversed) (r, 1 - y)];
  final pos = <double>[], norm = <double>[], tri = <int>[];
  for (var k = 1; k < line.length; k++) {
    final (r0, y0) = line[k - 1];
    final (r1, y1) = line[k];
    final dr = r1 - r0, dy = y1 - y0;
    final l = math.sqrt(dr * dr + dy * dy);
    final base = pos.length ~/ 3;
    for (var i = 0; i <= n; i++) {
      final a = 2 * math.pi * i / n, c = math.cos(a), s = math.sin(a);
      for (final (r, y) in [(r0, y0), (r1, y1)]) {
        pos.addAll([r * c, y, r * s]);
        norm.addAll([dy / l * c, -dr / l, dy / l * s]);
      }
      if (i == n) continue;
      final v = base + i * 2;
      if (r0 > 0) tri.addAll([v, v + 1, v + 2]);
      if (r1 > 0) tri.addAll([v + 1, v + 3, v + 2]);
    }
  }
  return Mesh(
    Float32List.fromList(pos),
    Float32List.fromList(norm),
    Int32List.fromList(tri),
  );
}();
