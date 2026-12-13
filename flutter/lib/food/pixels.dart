import 'dart:math' as math;
import 'dart:typed_data';

import '../log/kotlin.dart';

/// RGBA bytes, row by row: a decoded photo as Android's `Bitmap` holds it.
///
/// The resampling here repeats Skia's raster code bit for bit, so the
/// classifier sees the pixels the Kotlin app's `Bitmap.createBitmap` makes.
final class Pixels {
  Pixels(this.width, this.height, this.rgba);

  final int width;
  final int height;
  final Uint8List rgba;

  Pixels crop(int x, int y, int w, int h) {
    final out = Uint8List(w * h * 4);
    for (var row = 0; row < h; row++) {
      out.setRange(
        row * w * 4,
        (row + 1) * w * 4,
        rgba,
        ((y + row) * width + x) * 4,
      );
    }
    return Pixels(w, h, out);
  }

  /// These pixels as EXIF [orientation] stored them, undoing the turn or
  /// flip a decoder that respects the tag applied.
  Pixels unoriented(int orientation) {
    if (orientation < 2 || orientation > 8) return this;
    final swap = orientation >= 5;
    final w = swap ? height : width;
    final h = swap ? width : height;
    final out = Uint8List(w * h * 4);
    for (var ry = 0; ry < h; ry++) {
      for (var rx = 0; rx < w; rx++) {
        final (x, y) = switch (orientation) {
          2 => (w - 1 - rx, ry),
          3 => (w - 1 - rx, h - 1 - ry),
          4 => (rx, h - 1 - ry),
          5 => (ry, rx),
          6 => (h - 1 - ry, rx),
          7 => (h - 1 - ry, w - 1 - rx),
          _ => (ry, w - 1 - rx),
        };
        final o = (ry * w + rx) * 4;
        out.setRange(o, o + 4, rgba, (y * width + x) * 4);
      }
    }
    return Pixels(w, h, out);
  }

  /// `Bitmap.createBitmap(this, 0, 0, width, height, m, true)` where `m` is
  /// `postScale(sx, sy)` then `postRotate(degrees)`, a multiple of 90.
  Pixels transformed(double sx, double sy, int degrees) {
    final (c, s) = switch (degrees % 360) {
      90 => (0.0, 1.0),
      180 => (-1.0, 0.0),
      270 => (0.0, -1.0),
      _ => (1.0, 0.0),
    };
    final m = [
      toFloat(c * sx),
      toFloat(-s * sy),
      toFloat(s * sx),
      toFloat(c * sy),
    ];
    final xs = <double>[];
    final ys = <double>[];
    for (final (px, py) in [(0, 0), (width, 0), (0, height), (width, height)]) {
      xs.add(toFloat(toFloat(m[0] * px) + toFloat(m[1] * py)));
      ys.add(toFloat(toFloat(m[2] * px) + toFloat(m[3] * py)));
    }
    final left = xs.reduce(math.min);
    final top = ys.reduce(math.min);
    final w = _round(toFloat(xs.reduce(math.max) - left));
    final h = _round(toFloat(ys.reduce(math.max) - top));
    final tx = toFloat(-left);
    final ty = toFloat(-top);
    if (m[1] == 0 && m[2] == 0) {
      final ix = toFloat(1 / m[0]);
      final iy = toFloat(1 / m[3]);
      return _bitmapProcScale(
        w,
        h,
        ix,
        toFloat(-tx * ix),
        iy,
        toFloat(-ty * iy),
      );
    }
    final invDet = 1.0 / (m[0] * m[3] - m[1] * m[2]);
    return _pipelineAffine(w, h, [
      toFloat(m[3] * invDet),
      toFloat(-m[1] * invDet),
      toFloat((m[1] * ty - m[3] * tx) * invDet),
      toFloat(-m[2] * invDet),
      toFloat(m[0] * invDet),
      toFloat((m[2] * tx - m[0] * ty) * invDet),
    ]);
  }

  /// `Bitmap.createScaledBitmap(this, w, h, true)`.
  Pixels scaledTo(int w, int h) => w == width && h == height
      ? this
      : transformed(toFloat(w / width), toFloat(h / height), 0);

  int _at(int x, int y, int c) => rgba[(y * width + x) * 4 + c];

  Pixels _bitmapProcScale(
    int w,
    int h,
    double invSx,
    double invTx,
    double invSy,
    double invTy,
  ) {
    const two32 = 4294967296.0;
    const chunk = 127;
    final out = Uint8List(w * h * 4);
    final dx = (invSx * two32).truncate();
    for (var y = 0; y < h; y++) {
      final py = toFloat(toFloat((y + 0.5) * invSy) + invTy);
      final fy = ((py * two32).truncate() - 0x80000000) >> 16;
      final y0 = (fy >> 16).clamp(0, height - 1);
      final y1 = ((fy + 0x10000) >> 16).clamp(0, height - 1);
      final wy = (fy >> 12) & 0xf;
      for (var start = 0; start < w; start += chunk) {
        final px = toFloat(toFloat((start + 0.5) * invSx) + invTx);
        var fx = (px * two32).truncate() - 0x80000000;
        for (var x = start; x < math.min(w, start + chunk); x++) {
          final fixed = fx >> 16;
          final x0 = (fixed >> 16).clamp(0, width - 1);
          final x1 = ((fixed + 0x10000) >> 16).clamp(0, width - 1);
          final wx = (fixed >> 12) & 0xf;
          final xy = wx * wy;
          for (var c = 0; c < 4; c++) {
            out[(y * w + x) * 4 + c] =
                (_at(x0, y0, c) * (256 - 16 * wy - 16 * wx + xy) +
                    _at(x1, y0, c) * (16 * wx - xy) +
                    _at(x0, y1, c) * (16 * wy - xy) +
                    _at(x1, y1, c) * xy) >>
                8;
          }
          fx += dx;
        }
      }
    }
    return Pixels(w, h, out);
  }

  Pixels _pipelineAffine(int w, int h, List<double> m) {
    final out = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final dx = x + 0.5;
        final dy = y + 0.5;
        final cx = toFloat(
          toFloat(m[2] + toFloat(dy * m[1])) + toFloat(dx * m[0]),
        );
        final cy = toFloat(
          toFloat(m[5] + toFloat(dy * m[4])) + toFloat(dx * m[3]),
        );
        final qx = toFloat(toFloat(65536 * cx) + 0.5).floor() - 32768;
        final qy = toFloat(toFloat(65536 * cy) + 0.5).floor() - 32768;
        final tx = (qx ^ 0x8000).toSigned(16);
        final ty = (qy ^ 0x8000).toSigned(16);
        final x0 = (qx >> 16).clamp(0, width - 1);
        final x1 = ((qx >> 16) + 1).clamp(0, width - 1);
        final y0 = (qy >> 16).clamp(0, height - 1);
        final y1 = ((qy >> 16) + 1).clamp(0, height - 1);
        for (var c = 0; c < 4; c++) {
          final top = _lerpX(tx, _at(x0, y0, c), _at(x1, y0, c));
          final bottom = _lerpX(tx, _at(x0, y1, c), _at(x1, y1, c));
          out[(y * w + x) * 4 + c] = _lerpY(ty, top, bottom);
        }
      }
    }
    return Pixels(w, h, out);
  }
}

int _round(double x) => (x + 0.5).floor();

int _q15(int a, int b) => (a * b + 0x4000) >> 15;

int _lerpX(int t, int left, int right) {
  final width = ((right - left).toSigned(16) << 7).toSigned(16);
  final middle = ((right + left) << 7) & 0xffff;
  return ((middle + (_q15(t, width) & 0xffff) + 1) & 0xffff) >> 1;
}

int _lerpY(int t, int top, int bottom) {
  final width = (bottom - top).toSigned(16);
  final middle = (bottom + top) & 0xffff;
  return ((middle + (_q15(t, width) & 0xffff) + 0x80) & 0xffff) >> 8;
}
