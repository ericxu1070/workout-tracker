import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../demo/demo_log.dart';
import '../form/figure.dart';
import '../log/app_state.dart';
import '../log/body_weight.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/store.dart';
import '../log/rhythm.dart';
import '../log/time.dart';
import '../platform/alarms.dart';
import '../platform/fake_alarms.dart';
import '../remind/habit.dart';
import '../settings/prefs.dart';
import '../settings/store.dart';
import '../ui/haptics.dart';
import '../workout/flow.dart';
import 'log_file.dart';
import 'mirror.dart';
import 'notice_log.dart';
import 'reminders.dart';

/// A workout whose newest set, or its start before any set, is longer ago
/// than this was left open: the longest rest the app times is
/// minutes, and an evening workout left open is caught before the morning.
const stillLiftingAfterSec = 3 * 3600;

/// The one owner of the log (`AppModel.kt`): reads it, appends what
/// `Commands` returns, folds, and tells the screens. The rest alarm, the
/// notification tapped and the meal photos stay with the screens that use
/// them.
final class AppModel extends ChangeNotifier {
  AppModel(
    this._store, {
    this._log,
    required this.prefs,
    required this.alarms,
    this._folder,
    required this.clock,
    required this.offsetOf,
    this._meals = const [],
  }) : _mirror = _folder == null ? null : Mirror(_folder, prefs, clock),
       _state = _store.state {
    _readPrefs();
  }

  /// Over [lines], or the demo log, held in memory at [now]: for the demo,
  /// goldens and widget tests. Nothing is written to disk.
  factory AppModel.memory(Stamp now, [List<String>? lines]) => AppModel(
    Store(javaUtf8([for (final l in lines ?? demoLog(now)) '$l\n'].join())),
    prefs: Prefs(MemoryStore()),
    alarms: FakeAlarms(),
    clock: () => now,
    offsetOf: (_) => now.offset,
  );

  Store _store;
  final LogFile? _log;
  final SyncFolder? _folder;
  final Mirror? _mirror;
  AppState _state;
  List<Stamp>? _meals;
  final Prefs prefs;
  final Alarms alarms;
  final Stamp Function() clock;
  final OffsetOf offsetOf;

  final _files = _Serial();
  final _syncs = _Serial();
  var _writing = 0;
  Future<void>? _queued;
  String? _keptOpen;

  /// A file named [name] beside the log; none for a log held in memory.
  File? beside(String name) =>
      _log == null ? null : File('${_log.file.parent.path}/$name');

  /// The fold of every line on disk; a line counts once it is synced.
  AppState get state => _state;

  Stamp now() => clock();

  /// The first listing of the photos, while it runs. A page that shows or
  /// changes photos opens after it: from half a list, groups with photos look
  /// empty and are dropped.
  Future<void>? photosRead;

  /// The meal photos' times, which teach the meal reminder; null until the
  /// photos are first read.
  List<Stamp>? get meals => _meals;
  set meals(List<Stamp>? v) {
    _meals = v;
    if (v != null) prefs.lastMeals = v;
    notifyListeners();
    unawaited(_remind());
  }

  /// Appends [events], stamped [at] or now, and returns the lines written.
  /// A call while another write is in flight writes nothing: its
  /// events were built from the state that write is about to replace, so a
  /// second tap that lands before the first one's line is never a line.
  Future<List<Entry>> apply(List<Event> events, {Stamp? at}) async {
    if (_writing > 0) return const [];
    return applyNext((_) => events, at ?? now());
  }

  /// Appends what [build] makes of the log once every earlier write is on
  /// disk, stamped [at]: a tap outside the app is never dropped for a write
  /// it could not see.
  Future<List<Entry>> applyNext(
    List<Event> Function(AppState) build,
    Stamp at,
  ) async {
    final written = await _dispatch(at, build);
    if (written.isNotEmpty) appended?.call();
    return written;
  }

  /// Two taps on the workout notification closer than this are one: the first
  /// changes what its buttons say under the finger.
  static const _oneTapSec = 3;
  var _tappedAt = 0;

  /// Log or Undo on the workout notification. [tap] is held against the log
  /// inside the write queue, once every earlier write is on disk, and writes
  /// only what the button would still say there: an old notification, a
  /// second tap, or a tap after the set was logged here or its workout ended
  /// writes nothing. Either way the notification is set anew.
  Future<void> noticeTap(String tap) async {
    final at = now();
    final undo = tap.startsWith('undo|');
    late AppState before;
    NoticeSet? step;
    try {
      final written = await _dispatch(at, (s) {
        if ((at.epochSecond - _tappedAt).abs() < _oneTapSec) return const [];
        if (stillLifting != null) return const [];
        step = undo ? noticeUndo(s, prefs) : noticeLog(s, prefs);
        if (step?.button.tap != tap) return const [];
        before = s;
        _tappedAt = at.epochSecond;
        return noticeEvents(s, prefs, step!, at, undo: undo);
      });
      if (written.isEmpty) return;
      final (:ex, :i, :w, :r, button: _) = step!;
      if (undo) {
        forgetEffort(prefs, before, ex, i, w, ex.scheme.reps);
        cancelRestFor(prefs, alarms, ex, i);
      } else {
        forgetEffort(prefs, before, ex, i, w, r);
        if (_state.active case final a?) {
          prefs.noticeSets = [
            for (final m in prefs.noticeSets)
              if (m.startsWith('${a.id}|')) m,
            if (a.at(ex, i) case final set?) noticeMark(a, set),
          ];
        }
        restAfterSet(prefs, alarms, before, _state, ex, i, at);
      }
      notifyListeners();
      appended?.call();
    } finally {
      await _syncWorkout();
    }
  }

  /// Runs after [apply] writes a line: the account backs up once logging
  /// pauses, as `AppModel.dispatchAt` calls `backupLater`.
  VoidCallback? appended;

  /// The log as it stands once every write queued so far is on disk.
  Future<List<int>> bytes() =>
      _files.run(() async => await _log?.bytes() ?? _store.bytes);

  /// Replaces the log with a backup's [text] as a folder restore does,
  /// then merges and syncs, and returns the entries read. A log
  /// with no program is refused with [Refused] and changes nothing.
  Future<int> restoreText(String text) => _syncs.run(() async {
    final n = await _replace(javaUtf8(text));
    await _dispatch(now(), Commands.merge, sync: false);
    if (_mirror != null) await _syncNow();
    return n;
  });

  /// Changes settings, then sets the reminders and a running notice's colors
  /// from them.
  void changeSettings(void Function(Prefs) change) {
    final tint = prefs.theme.tint;
    change(prefs);
    _readPrefs();
    notifyListeners();
    if (prefs.theme.tint != tint) {
      if (_state.active?.clock ?? false) unawaited(_syncWorkout());
      if (_state.cardioActive != null) unawaited(_syncCardio());
    }
    unawaited(_remind());
  }

  void _readPrefs() {
    Figure.shape = Figure.body(prefs.bodyFemale, prefs.bodyBuild);
    Haptics.on = prefs.haptics;
  }

  /// When the open workout was left open, its newest set's time or its start
  /// while it has none, unless [keepGoing] answered for it: Still lifting?
  /// asks, and Finish workout ends it at this time.
  Stamp? get stillLifting {
    final a = _state.active;
    if (a == null || a.id == _keptOpen) return null;
    var last = a.startedAt;
    if (a.sets.isNotEmpty) {
      last = a.sets.values
          .map((s) => s.ts)
          .reduce((x, y) => y.compareTo(x) > 0 ? y : x);
    }
    return Stamp.secondsBetween(last, now()) > stillLiftingAfterSec
        ? last
        : null;
  }

  /// Keep going: the open workout stays open, and Still lifting? does not ask
  /// about it again until the app opens anew.
  void keepGoing() {
    _keptOpen = _state.active?.id;
    notifyListeners();
    unawaited(_syncWorkout());
  }

  /// The sync folder's name, once looked up.
  String? folderName;

  /// Whether syncing stopped because the folder holds lines this phone does
  /// not; Settings then offers a restore from it, or another folder.
  bool get syncRefused => prefs.lastSyncError == notHere;

  /// What the last restore said: how much it read, or why it failed.
  String? notice;
  bool restoreFailed = false;

  /// True while a restore reads the folder; nothing is saved, so a process
  /// killed mid-read comes back with every button free.
  bool restoring = false;

  Future<void> chooseFolder() async {
    final uri = await _folder?.pick();
    if (uri == null) return;
    prefs.folderUri = uri;
    folderName = await _folder!.name(uri);
    notifyListeners();
    unawaited(syncLater());
  }

  /// Replaces the log with the sync folder's, asking for a folder when none
  /// is chosen. A folder picked here becomes the sync folder only once its
  /// log has loaded, so Restore can be tried again with another folder.
  Future<void> restore() async {
    final folder = _folder, log = _log;
    if (folder == null || log == null) return;
    final picked = prefs.folderUri == null ? await folder.pick() : null;
    final uri = picked ?? prefs.folderUri;
    if (uri == null) return;
    restoring = true;
    notifyListeners();
    await _syncs.run(() async {
      try {
        final text =
            await folder.read(uri, create: false) ??
            (throw const Refused('No $logName in that folder'));
        final n = await _replace(text);
        if (picked != null) {
          prefs.folderUri = picked;
          folderName = await folder.name(picked);
        }
        await _dispatch(now(), Commands.merge, sync: false);
        await _syncNow();
        notice = 'Restored $n log entries';
        restoreFailed = false;
      } on Exception catch (e) {
        notice = messageOf(e);
        restoreFailed = true;
      }
    });
    restoring = false;
    notifyListeners();
  }

  /// Copies new lines to the sync folder, one sync at a time; done once the
  /// sync it queued, or the one already waiting, is.
  Future<void> syncLater() {
    if (_mirror == null) return Future.value();
    return _queued ??= _syncs.run(() async {
      _queued = null;
      await _syncNow();
    });
  }

  /// What `AppModel.kt` does as the app opens: the log brought up to date
  /// with the catalog, the cardio notification and reminders set from it,
  /// and the sync folder synced.
  Future<void> open() async {
    if (_store.isEmpty) prefs.startRemindersOff();
    await _dispatch(now(), Commands.merge);
    if (prefs.folderUri case final uri? when _folder != null) {
      folderName = await _folder.name(uri);
    }
    unawaited(resumed());
  }

  /// The app came to the front: time has passed since the reminders were set.
  Future<void> resumed() async {
    for (final sync in [_syncCardio, _syncWorkout, syncQuickLog, _remind]) {
      try {
        await sync();
      } on Exception catch (e) {
        debugPrint('A notice was not set: $e');
      }
    }
    unawaited(syncLater());
  }

  Future<List<Entry>> _dispatch(
    Stamp at,
    List<Event> Function(AppState) build, {
    bool sync = true,
  }) async {
    _writing++;
    try {
      return await _files.run(() async {
        final before = _state;
        final entries = _store.dispatch(at, build);
        if (entries.isEmpty) return entries;
        try {
          await _log?.append(
            javaUtf8(
              [for (final e in entries) '${LogCodec.encode(e)}\n'].join(),
            ),
          );
        } catch (_) {
          if (_log case final log?) _store = await log.open();
          _published(before, const []);
          rethrow;
        }
        _published(before, entries);
        if (sync) unawaited(syncLater());
        return entries;
      });
    } finally {
      _writing--;
    }
  }

  Future<int> _replace(List<int> text) async {
    _writing++;
    try {
      return await _files.run(() async {
        final before = _state;
        final int n;
        if (_log case final log?) {
          n = await log.restore(text, now());
          _store = await log.open();
        } else {
          final r = restored(text);
          n = r.entries;
          _store = Store(r.bytes);
        }
        _published(before, const []);
        return n;
      });
    } finally {
      _writing--;
    }
  }

  void _published(AppState before, List<Entry> entries) {
    _state = _store.state;
    notifyListeners();
    if (_run(_state.cardioActive) != _run(before.cardioActive)) {
      unawaited(_syncCardio());
    }
    if (_workout(_state) != _workout(before)) unawaited(_syncWorkout());
    if (entries.any((e) => e.event is BodyWeightLogged) &&
        _state.hasWeighIn(now().date)) {
      unawaited(alarms.dismissReminder(HabitKind.weighIn));
    }
    if (trainedOn(_state, now().date) && !trainedOn(before, now().date)) {
      unawaited(alarms.dismissReminder(HabitKind.workout));
    }
    unawaited(_remind());
  }

  /// Puts the Quick log notification back if it is on, or clears it.
  Future<void> syncQuickLog() => alarms.syncQuickLog(prefs.quickLog);

  Future<void> _syncNow() async {
    final local = await _files.run(_log!.bytes);
    await _mirror!.sync(local);
    notifyListeners();
  }

  Future<void> _remind() async {
    final times = reminderTimes(
      _state,
      _meals ?? const [],
      prefs,
      now(),
      offsetOf,
    );
    if (_meals == null && prefs.mealReminder) times.remove(HabitKind.meal);
    for (final MapEntry(:key, :value) in times.entries) {
      await alarms.scheduleReminder(key, value);
    }
  }

  static (String, String, Stamp)? _run(CardioRun? r) =>
      r == null ? null : (r.id, r.name, r.startedAt);

  Future<void> _syncCardio() =>
      alarms.syncCardio(_state.cardioActive, noticeColors(prefs));

  Future<void> _syncWorkout() =>
      syncNotice(alarms, _state, prefs, idle: stillLifting != null);

  (String, String, Stamp, bool, String?, Object?, Object?)? _workout(
    AppState s,
  ) => switch (s.active) {
    null => null,
    final a => (
      a.id,
      a.day.title,
      a.startedAt,
      a.clock,
      noticeNext(s, prefs),
      noticeLog(s, prefs)?.button,
      noticeUndo(s, prefs)?.button,
    ),
  };
}

/// Runs jobs one after another, in the order they were queued.
final class _Serial {
  Future<void> _tail = Future.value();

  Future<T> run<T>(Future<T> Function() job) {
    final result = _tail.then((_) => job());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }
}
