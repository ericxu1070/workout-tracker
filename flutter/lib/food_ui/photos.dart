import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../food/exif.dart';
import '../food/food_log.dart';
import '../log/time.dart';
import '../ui/format.dart';

/// Where a meal's photos come from: the camera, or the gallery's picker.
abstract interface class PhotoSource {
  /// The shot, or null when the camera was closed without one.
  Future<File?> camera();

  /// The photos picked, none when the picker was closed.
  Future<List<File>> gallery();
}

/// The system camera and photo picker through `image_picker`, which also
/// downscales and recompresses: a meal photo's long side stays at most
/// [_long], close to the Kotlin app's 1,080 px short side for a 4:3 photo,
/// as a JPEG at quality 82.
final class PickerPhotos implements PhotoSource {
  PickerPhotos([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  static const _long = 1440.0;
  static const _quality = 82;

  @override
  Future<File?> camera() async {
    final x = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: _long,
      maxHeight: _long,
      imageQuality: _quality,
    );
    return x == null ? null : File(x.path);
  }

  @override
  Future<List<File>> gallery() async => [
    for (final x in await _picker.pickMultiImage(
      maxWidth: _long,
      maxHeight: _long,
      imageQuality: _quality,
    ))
      File(x.path),
  ];
}

/// Keeps the picker's JPEG as the meal photo. Its EXIF capture time stays
/// the photo's own, not rewritten to the meal's time.
final class CopyPhotoWriter implements MealPhotoWriter {
  const CopyPhotoWriter();

  @override
  Future<void> write(File source, File out, Stamp at) async {
    final bytes = await source.readAsBytes();
    if (bytes.isEmpty) throw const FormatException('Empty photo');
    await out.writeAsBytes(bytes, flush: true);
  }
}

/// Writes each meal photo through the phone's `shrinkPhoto` on [channel]:
/// one longer than 1,440 px is turned upright and saved at 1,440 px on its
/// longest edge as a JPEG at quality 82, as [PickerPhotos] gets them, keeping
/// its capture time; a smaller one is copied as it is. So an in-app camera
/// shot takes no more room than a picked photo.
final class ShrinkPhotoWriter implements MealPhotoWriter {
  const ShrinkPhotoWriter(this.channel);

  final MethodChannel channel;

  @override
  Future<void> write(File source, File out, Stamp at) =>
      channel.invokeMethod<String>('shrinkPhoto', {
        'source': source.path,
        'out': out.path,
      });
}

/// How old a photo's time may be and still be its meal's.
const maxPhotoAgeSec = 7 * 86400;

/// A photo time can be the meal's when it is not in the future and at most
/// a week old.
bool feasible(Stamp at, Stamp now) =>
    !at.isAfter(now) && !at.isBefore(now.plusSeconds(-maxPhotoAgeSec));

/// A photo's meal time: its own [taken] when that can be the meal's, else
/// [now] with the note that says why not.
(Stamp, String?) shotTime(Stamp? taken, Stamp now) =>
    taken != null && feasible(taken, now)
    ? (taken, null)
    : (now, photoTimeNote(taken, now));

/// Why a picked photo's own time cannot be the meal's, or null when it can.
String? photoTimeNote(Stamp? taken, Stamp now) => taken == null
    ? 'This photo does not say when it was taken. Set when you ate it.'
    : taken.isAfter(now)
    ? "This photo's time is in the future. Set when you ate it."
    : !feasible(taken, now)
    ? 'This photo was taken ${Fmt.date(taken.date)}, over a week ago. '
          'Set when you ate it.'
    : null;

/// The local offset in seconds at a wall-clock time.
typedef OffsetAt = int Function(DateTime local);

int phoneOffset(DateTime local) => local.timeZoneOffset.inSeconds;

/// When [file] was taken, from its EXIF; null without a readable time.
Future<Stamp?> takenAt(File file, [OffsetAt offsetAt = phoneOffset]) async {
  try {
    final tags = exifTimes(await file.readAsBytes());
    return takenFrom(tags.original, tags.offset, offsetAt);
  } on Object {
    return null;
  }
}

/// EXIF DateTimeOriginal ("2026:11:10 12:30:05") at its OffsetTimeOriginal
/// ("-08:00"), or at the phone's offset for that time when that is missing.
Stamp? takenFrom(String? dateTime, String? offset, OffsetAt offsetAt) {
  final m = RegExp(r'^(\d{4}):(\d{2}):(\d{2}) (\d{2}):(\d{2}):(\d{2})$')
      .firstMatch(dateTime?.trim() ?? '');
  if (m == null) return null;
  final [y, mo, d, h, mi, s] = [for (var i = 1; i <= 6; i++) int.parse(m[i]!)];
  if (mo < 1 || mo > 12 || d < 1 || d > Day.lengthOfMonth(y, mo)) return null;
  if (h > 23 || mi > 59 || s > 59) return null;
  final o = RegExp(r'^([+-])(\d{2}):(\d{2})$').firstMatch(offset?.trim() ?? '');
  final seconds = o == null
      ? offsetAt(DateTime(y, mo, d, h, mi, s))
      : (o[1] == '-' ? -1 : 1) *
            (int.parse(o[2]!) * 3600 + int.parse(o[3]!) * 60);
  return Stamp(Day(y, mo, d), h * 3600 + mi * 60 + s, seconds);
}
