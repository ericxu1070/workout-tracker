import 'dart:math' as math;
import 'dart:typed_data';

import '../log/time.dart';

/// The EXIF orientation of a JPEG (1 to 8), or 1 when it has none.
int exifOrientation(Uint8List jpeg) {
  try {
    final t = _tiff(jpeg);
    if (t == null) return 1;
    final e = _entry(t.$1, t.$1.getUint32(4, t.$2), 0x0112, t.$2);
    return e == null ? 1 : t.$1.getUint16(e + 8, t.$2);
  } on RangeError {
    return 1;
  }
}

/// A JPEG's EXIF DateTimeOriginal ("2026:11:10 12:30:05") and
/// OffsetTimeOriginal ("-08:00"), each null when missing.
({String? original, String? offset}) exifTimes(Uint8List jpeg) {
  const none = (original: null, offset: null);
  try {
    final t = _tiff(jpeg);
    if (t == null) return none;
    final (tiff, endian) = t;
    final exif = _entry(tiff, tiff.getUint32(4, endian), 0x8769, endian);
    if (exif == null) return none;
    final ifd = tiff.getUint32(exif + 8, endian);
    String? ascii(int tag) {
      final e = _entry(tiff, ifd, tag, endian);
      if (e == null) return null;
      final count = tiff.getUint32(e + 4, endian);
      final from = count <= 4 ? e + 8 : tiff.getUint32(e + 8, endian);
      return String.fromCharCodes(
        [for (var i = 0; i < count; i++) tiff.getUint8(from + i)]
            .takeWhile((c) => c != 0),
      );
    }

    return (original: ascii(0x9003), offset: ascii(0x9011));
  } on RangeError {
    return none;
  }
}

(ByteData, Endian)? _tiff(Uint8List jpeg) {
  final b = ByteData.sublistView(jpeg);
  if (jpeg.length < 4 || b.getUint16(0) != 0xffd8) return null;
  var at = 2;
  while (at + 4 <= jpeg.length && jpeg[at] == 0xff) {
    final marker = jpeg[at + 1];
    final length = b.getUint16(at + 2);
    if (marker == 0xda || marker == 0xd9) break;
    final body = at + 4;
    if (marker == 0xe1 &&
        body + 14 <= jpeg.length &&
        String.fromCharCodes(jpeg, body, body + 6) == 'Exif\x00\x00') {
      final tiff = ByteData.sublistView(
        jpeg,
        body + 6,
        math.min(at + 2 + length, jpeg.length),
      );
      return switch (tiff.getUint16(0)) {
        0x4949 => (tiff, Endian.little),
        0x4d4d => (tiff, Endian.big),
        _ => null,
      };
    }
    at += 2 + length;
  }
  return null;
}

int? _entry(ByteData tiff, int ifd, int tag, Endian endian) {
  final count = tiff.getUint16(ifd, endian);
  for (var i = 0; i < count; i++) {
    final e = ifd + 2 + i * 12;
    if (tiff.getUint16(e, endian) == tag) return e;
  }
  return null;
}

/// [at] as EXIF writes a capture time: `taken` as "2026:11:10 12:30:05"
/// and `offset` as "-08:00".
Map<String, String> exifTime(Stamp at) {
  String two(int n) => n.toString().padLeft(2, '0');
  final o = at.offset.abs();
  return {
    'taken':
        '${at.date.year.toString().padLeft(4, '0')}:${two(at.date.month)}:'
        '${two(at.date.day)} ${two(at.hour)}:${two(at.minute)}:'
        '${two(at.second)}',
    'offset':
        '${at.offset < 0 ? '-' : '+'}${two(o ~/ 3600)}:${two(o ~/ 60 % 60)}',
  };
}
