import 'dart:io';

import 'package:flutter/services.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/log_file.dart';
import 'package:repsilon/app/mirror.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';

const tree = 'content://test.sync/tree/root';

/// A sync folder held in memory, failing as the Android handler fails.
final class FakeFolder implements SyncFolder {
  FakeFolder([this.log]);

  List<int>? log;
  bool writable = true;
  bool granted = true;
  String? picks;
  var appends = 0;

  @override
  Future<String?> pick() async => picks;

  @override
  Future<String?> name(String folder) async => 'Sync';

  @override
  Future<List<int>?> read(String folder, {required bool create}) async {
    if (!granted) {
      throw PlatformException(
        code: 'SecurityException',
        message: 'Permission Denial: no grant for $folder',
      );
    }
    if (create && !writable) {
      throw PlatformException(
        code: 'IllegalStateException',
        message: 'Folder is not writable',
      );
    }
    if (create) log ??= [];
    return log == null ? null : List.of(log!);
  }

  @override
  Future<int> append(String folder, List<int> bytes, int at) async {
    if (log!.length != at) {
      throw PlatformException(
        code: 'IllegalStateException',
        message: 'Mirror length mismatch',
      );
    }
    appends++;
    log = [...log!, ...bytes];
    return log!.length;
  }
}

/// A clock a test moves by hand.
final class Clock {
  Clock(this.now);

  Stamp now;

  Stamp call() => now;
}

/// A model over the log file `gzclp-log.jsonl` in [dir], as the app opens it.
Future<AppModel> openModel(
  Directory dir,
  Clock clock, {
  Prefs? prefs,
  FakeAlarms? alarms,
  SyncFolder? folder,
}) async {
  final log = LogFile(File('${dir.path}/$logName'));
  return AppModel(
    await log.open(),
    log: log,
    prefs: prefs ?? Prefs(MemoryStore()),
    alarms: alarms ?? FakeAlarms(),
    folder: folder,
    clock: clock.call,
    offsetOf: (_) => clock.now.offset,
  );
}
