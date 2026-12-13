import 'package:flutter/services.dart';

import '../log/time.dart';
import '../settings/prefs.dart';
import 'log_file.dart';

const filesChannel = MethodChannel('dev.gzclp.tracker/files');

/// Why syncing stopped when the folder's log has lines this phone's does
/// not; Settings then offers to restore from the folder or choose another.
const notHere =
    'This folder holds a log that is not on this phone, so nothing was '
    'written to it. Restore from it, or choose another folder.';

/// Where a sync starts appending [local] to the folder's log [there]: only
/// a log that is a prefix of this phone's is ever written to, so the folder
/// never loses a line it holds. Null when it is not a prefix: another
/// device appended to it, or this phone's log is shorter (a failed restore,
/// or a log set aside as unreadable), which must never empty the folder.
int? appendFrom(List<int> there, List<int> local) {
  if (there.length > local.length) return null;
  for (var i = 0; i < there.length; i++) {
    if (there[i] != local[i]) return null;
  }
  return there.length;
}

/// The folder the log is mirrored into, which Syncthing shares with a
/// computer: on Android a document tree the user picked, kept through a
/// persisted grant. A folder is named by its tree URI.
abstract interface class SyncFolder {
  /// Asks the user for a folder and keeps the grant to it.
  Future<String?> pick();

  Future<String?> name(String folder);

  /// The folder's log, or null when it has none. With [create], a missing
  /// log is created empty, and a folder that cannot be written is an error.
  Future<List<int>?> read(String folder, {required bool create});

  /// Appends [bytes] to the folder's log, refusing if it no longer holds
  /// [at] bytes; returns its length after.
  Future<int> append(String folder, List<int> bytes, int at);
}

final class ChannelSyncFolder implements SyncFolder {
  const ChannelSyncFolder([this.channel = filesChannel]);

  final MethodChannel channel;

  @override
  Future<String?> pick() => channel.invokeMethod<String>('pickFolder');

  @override
  Future<String?> name(String folder) =>
      channel.invokeMethod<String>('folderName', folder);

  @override
  Future<List<int>?> read(String folder, {required bool create}) => channel
      .invokeMethod<Uint8List>('readLog', {'uri': folder, 'create': create});

  @override
  Future<int> append(String folder, List<int> bytes, int at) async =>
      (await channel.invokeMethod<int>('appendLog', {
        'uri': folder,
        'bytes': Uint8List.fromList(bytes),
        'at': at,
      }))!;
}

/// `sync/Mirror.kt`: copies the log into [Prefs.folderUri] and records how
/// the last sync went. Safe to call any number of times.
final class Mirror {
  Mirror(this.folder, this.prefs, this.clock);

  final SyncFolder folder;
  final Prefs prefs;
  final Stamp Function() clock;

  /// Whether the folder now holds [local]; false with no folder chosen.
  Future<bool> sync(List<int> local) async {
    final uri = prefs.folderUri;
    if (uri == null) return false;
    try {
      final there = await folder.read(uri, create: true) ?? const <int>[];
      final from = appendFrom(there, local) ?? (throw const Refused(notHere));
      final length = from < local.length
          ? await folder.append(uri, local.sublist(from), from)
          : there.length;
      if (length != local.length) {
        throw const Refused('Mirror length mismatch');
      }
      prefs
        ..lastSyncMillis = clock().epochSecond * 1000
        ..lastSyncError = null;
      return true;
    } on Exception catch (e) {
      prefs.lastSyncError = messageOf(e);
      return false;
    }
  }
}
