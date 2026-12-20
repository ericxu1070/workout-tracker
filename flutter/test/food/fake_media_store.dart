import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/mirror.dart' show filesChannel;
import 'package:repsilon/food/gallery.dart';

/// One image in the [FakeMediaStore].
final class FakeImage {
  FakeImage(this.id, this.name, this.folder, this.file, {required this.owned});

  final int id;
  final String name;
  String folder;
  File file;

  /// Whether this install wrote it; one from an earlier install is not.
  final bool owned;

  String get uri => 'content://media/external/images/media/$id';
}

/// MediaStore as `Gallery.kt` answers on the files channel, over real files
/// under [root], so a listed photo's path opens: this install sees its own
/// images, and others only with [access] (all, or [picked] ones). Changing
/// another install's image needs the user's [consent].
final class FakeMediaStore {
  FakeMediaStore() : root = Directory.systemTemp.createTempSync('media') {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(filesChannel, _handle);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(filesChannel, null);
      root.deleteSync(recursive: true);
    });
  }

  final Directory root;
  final images = <FakeImage>[];
  final calls = <String>[];
  final picked = <int>{};
  final asked = <List<String>>[];
  var access = GalleryAccess.none;

  /// What Android answers when the app asks for the photos.
  var grant = GalleryAccess.none;
  var consent = true;

  /// Whether every list fails, as a busy media provider can.
  var failList = false;

  /// Photos the Photo Picker can return, by content URI, and their bytes;
  /// one removed is gone from the phone.
  final phone = <String, List<int>>{};

  /// What the picker returns next.
  var pickable = <String>[];

  /// URIs the app holds read access to, and those Android refuses to keep.
  final held = <String>{};
  final refuse = <String>{};
  final released = <String>[];

  /// URIs whose open fails on the channel, as a revoked grant can.
  final broken = <String>{};

  /// URIs whose copy fails though they open, as a full disk would.
  final failCopy = <String>{};

  /// What every copy waits for before it writes.
  Completer<void>? stall;

  /// Done once a copy has begun.
  final copying = Completer<void>();

  /// Names an insert fails on, as a full disk would.
  final failInsert = <String>{};

  /// Names an insert keeps short, as a cut-off copy would.
  final shortInsert = <String>{};
  var _id = 0;

  /// The byte `timedCopy` adds for an EXIF time; a photo ending in it has
  /// one already and is copied as it is.
  static const timeMark = 0xE1;

  Gallery get gallery => const Gallery(filesChannel);

  /// An image already in the gallery, by this install unless [owned] is
  /// false.
  FakeImage add(
    String folder,
    String name,
    List<int> bytes, {
    bool owned = true,
  }) {
    final f = File('${root.path}/$folder/$name')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    final i = FakeImage(++_id, name, folder, f, owned: owned);
    images.add(i);
    return i;
  }

  bool _visible(FakeImage i) =>
      i.owned ||
      access == GalleryAccess.full ||
      access == GalleryAccess.partial && picked.contains(i.id);

  /// The names in [folder], sorted.
  List<String> namesIn(String folder) => [
    for (final i in images)
      if (i.folder == folder) i.name,
  ]..sort();

  Map<String, Object?> _row(FakeImage i) => {
    'uri': i.uri,
    'name': i.name,
    'folder': i.folder,
    'size': i.file.lengthSync(),
    'path': i.file.path,
    'owned': i.owned,
  };

  FakeImage? _at(String uri) => images.where((i) => i.uri == uri).firstOrNull;

  Future<Object?> _handle(MethodCall call) async {
    final args = call.arguments is Map
        ? (call.arguments as Map<Object?, Object?>).cast<String, Object?>()
        : const <String, Object?>{};
    calls.add(call.method);
    switch (call.method) {
      case 'galleryList':
        if (failList) throw PlatformException(code: 'IllegalStateException');
        final folder = args['folder']! as String;
        final deep = args['deep']! as bool;
        return [
          for (final i in images)
            if (_visible(i) &&
                (i.folder == folder || deep && i.folder.startsWith('$folder/')))
              _row(i),
        ];
      case 'galleryInsert':
        final name = args['name']! as String;
        final folder = args['folder']! as String;
        if (failInsert.contains(name)) {
          throw PlatformException(code: 'IOException', message: 'No space');
        }
        if (images.any((i) => i.folder == folder && i.name == name)) {
          throw PlatformException(
            code: 'IllegalStateException',
            message: 'The gallery changed $name',
          );
        }
        final bytes = File(args['source']! as String).readAsBytesSync();
        final i = add(
          folder,
          name,
          shortInsert.contains(name) ? bytes.sublist(1) : bytes,
        );
        return _row(i);
      case 'galleryDelete' || 'galleryMove':
        final targets = [
          for (final u in args['uris']! as List<Object?>) ?_at(u! as String),
        ];
        final others = [
          for (final i in targets)
            if (!i.owned) i,
        ];
        if (others.isNotEmpty) asked.add([for (final i in others) i.uri]);
        for (final i in targets) {
          if (!i.owned && !consent) continue;
          if (args['folder'] case final String folder) {
            final to = File('${root.path}/$folder/${i.name}')
              ..parent.createSync(recursive: true);
            i
              ..file = i.file.renameSync(to.path)
              ..folder = folder;
          } else {
            images.remove(i);
            i.file.deleteSync();
          }
        }
        return others.isEmpty || consent;
      case 'timedCopy':
        final bytes = File(args['source']! as String).readAsBytesSync();
        File(args['out']! as String).writeAsBytesSync(
          bytes.isNotEmpty && bytes.last == timeMark
              ? bytes
              : [...bytes, timeMark],
        );
        return args['out'];
      case 'pickPhotos':
        return pickable;
      case 'linkOpen':
        final uri = args['uri']! as String;
        if (broken.contains(uri)) {
          throw PlatformException(code: 'SecurityException');
        }
        return phone.containsKey(uri);
      case 'linkCopy':
        if (!copying.isCompleted) copying.complete();
        await stall?.future;
        final uri = args['uri']! as String;
        final bytes = phone[uri];
        if (bytes == null || failCopy.contains(uri)) {
          throw PlatformException(code: 'IllegalStateException');
        }
        File(args['out']! as String).writeAsBytesSync(bytes);
        return args['out'];
      case 'linkHold':
        final uri = args['uri']! as String;
        if (refuse.contains(uri)) return false;
        return held.add(uri) || true;
      case 'linkRelease':
        final uri = args['uri']! as String;
        held.remove(uri);
        released.add(uri);
        return null;
      case 'galleryAccess':
        return access.name;
      case 'askGalleryAccess':
        access = grant;
        return access.name;
    }
    return null;
  }
}
