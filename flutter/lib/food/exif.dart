import 'dart:math' as math;
import 'dart:typed_data';

/// The EXIF orientation of a JPEG (1 to 8), or 1 when it has none.
int exifOrientation(Uint8List jpeg) {
  final b = ByteData.sublistView(jpeg);
  if (jpeg.length < 4 || b.getUint16(0) != 0xffd8) return 1;
  var at = 2;
  while (at + 4 <= jpeg.length && jpeg[at] == 0xff) {
    final marker = jpeg[at + 1];
    final length = b.getUint16(at + 2);
    if (marker == 0xda || marker == 0xd9) break;
    final body = at + 4;
    if (marker == 0xe1 &&
        body + 14 <= jpeg.length &&
        String.fromCharCodes(jpeg, body, body + 6) == 'Exif\x00\x00') {
      return _orientation(
        ByteData.sublistView(
          jpeg,
          body + 6,
          math.min(at + 2 + length, jpeg.length),
        ),
      );
    }
    at += 2 + length;
  }
  return 1;
}

int _orientation(ByteData tiff) {
  try {
    final endian = switch (tiff.getUint16(0)) {
      0x4949 => Endian.little,
      0x4d4d => Endian.big,
      _ => null,
    };
    if (endian == null) return 1;
    final ifd = tiff.getUint32(4, endian);
    final count = tiff.getUint16(ifd, endian);
    for (var i = 0; i < count; i++) {
      final e = ifd + 2 + i * 12;
      if (tiff.getUint16(e, endian) == 0x0112) {
        return tiff.getUint16(e + 8, endian);
      }
    }
  } on RangeError {
    return 1;
  }
  return 1;
}
