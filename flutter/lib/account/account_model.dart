import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app/log_file.dart' show Refused;
import '../ui/format.dart';
import '../log/app_state.dart';
import '../log/time.dart';
import '../remind/habit.dart' show OffsetOf;
import '../settings/store.dart';
import 'account.dart';
import 'account_ui.dart';
import 'backup.dart';
import 'google_sign_in.dart';
import 'lifts.dart';
import 'social.dart';
import 'social_model.dart';
import 'supabase.dart';

/// Mon, Nov 30, 6:42 PM.
String _dateTime(Stamp t) => '${Fmt.date(t.date, t.date)}, ${Fmt.time(t)}';

/// Runs jobs one after another, as the Kotlin model's one `net` thread does.
final class Serial {
  Future<void> _tail = Future.value();

  Future<T> run<T>(Future<T> Function() job) {
    final result = _tail.then((_) => job());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Done once every job queued so far is.
  Future<void> get idle => _tail;
}

/// The account and its backup as the app uses them, as `AccountModel.kt`
/// does: every request runs on [net], one at a time, and nothing is sent
/// while signed out. [restoreLog] replaces the phone's log with a backup's
/// text and returns the entries read, throwing [Refused] for a log with no
/// program.
final class AccountModel extends ChangeNotifier {
  AccountModel({
    required PrefStore prefs,
    required Supabase api,
    required this.bytes,
    required this.state,
    required this.restoreLog,
    required this.now,
    required this.offsetOf,
    this.google = GoogleSignIn.request,
    this.forget = GoogleSignIn.forget,
  }) : _prefs = prefs,
       account = Account(api, prefs, now: () => now().epochSecond) {
    _backup = Backup(api, account);
    _lifts = Lifts(api, account, prefs);
    social = SocialModel(Social(api, account), account, prefs, net, offsetOf);
    _ui = _show(null, null);
  }

  final PrefStore _prefs;
  final Account account;
  late final Backup _backup;
  late final Lifts _lifts;
  late final SocialModel social;
  final Future<List<int>> Function() bytes;
  final AppState Function() state;
  final Future<int> Function(String text) restoreLog;
  final Stamp Function() now;
  final OffsetOf offsetOf;
  final Future<GoogleId> Function() google;
  final Future<void> Function() forget;
  final net = Serial();
  Timer? _later;
  Timer? _retry;

  static const quiet = Duration(seconds: 20);
  static const serverFullWaitMs = 3 * 60 * 60 * 1000;
  static const retryAfter = Duration(seconds: 2);
  static const _state = 'backup';
  static const _seq = 'backupSeq';
  static const _last = 'lastBackup';
  static const _auto = 'autoBackup';
  static const _waitUntil = 'backupWaitUntil';
  static const _liftsFull = 'liftsFull';
  static const _hold = {
    BackupState.full,
    BackupState.diverged,
    BackupState.stuck,
  };
  static const _waits = {BackupState.offline, BackupState.unavailable};

  late AccountUi _ui;
  AccountUi get ui => _ui;
  set _set(AccountUi v) {
    _ui = v;
    notifyListeners();
  }

  int get _millis => now().epochSecond * 1000;

  @override
  void dispose() {
    _later?.cancel();
    _retry?.cancel();
    social.dispose();
    super.dispose();
  }

  /// A new log line: backs up once logging pauses for [quiet].
  void backupLater() {
    if (account.session == null) return;
    _later?.cancel();
    _later = Timer(quiet, () => backUp(byUser: false));
  }

  /// A network came back: a backup that waits on it tries again.
  void networkReturned() {
    _retry?.cancel();
    _retry = Timer(retryAfter, () {
      if (_waits.contains(_saved)) backUp(byUser: false);
    });
  }

  /// The app came to the front: catch up on anything logged meanwhile, and
  /// on friends' lifts if the Account tab compared them.
  void refresh() {
    _set = _show(_ui.busy, _ui.notice, _ui.noticeFrom);
    backUp(byUser: false);
    social.compare(again: true);
  }

  /// Sends what the backup lacks; on its own ([byUser] false) it holds off
  /// after Delete backup, after `server_full`, and while the user must
  /// choose.
  Future<void> backUp({bool byUser = true}) async {
    if (account.session == null) return;
    if (byUser) {
      if (_ui.busy != null) return;
      await _prefs.put(_auto, true);
      _set = _show(AccountBusy.backingUp, null);
    } else if (_prefs[_auto] == false ||
        ((_prefs[_waitUntil] as int?) ?? 0) > _millis ||
        _hold.contains(_saved)) {
      return;
    }
    await net.run(_attempt);
    _set = _show(byUser ? null : _ui.busy, _ui.notice, _ui.noticeFrom);
  }

  /// Google's sheet, then Supabase; a backup run follows.
  Future<void> signIn() async {
    if (_ui.busy != null) return;
    _set = _show(AccountBusy.signingIn, null);
    String? notice;
    try {
      final id = await google();
      await net.run(() async {
        await account.signIn(id.idToken, id.nonce);
        for (final k in [
          _state,
          _seq,
          _last,
          _waitUntil,
          Lifts.sentKey,
          _liftsFull,
          SocialModel.sentToKey,
        ]) {
          await _prefs.put(k, null);
        }
        await _prefs.put(_auto, true);
      });
      social.reset();
      _set = _show(AccountBusy.backingUp, null);
      await net.run(_attempt);
    } on SignInCancelled {
      notice = null;
    } on Waits catch (e) {
      notice = e.offline
          ? 'No connection, so you are not signed in.'
          : 'The server did not answer, so you are not signed in.';
    } on Object {
      notice = 'Could not sign in. Try again in a minute.';
    }
    _set = _show(null, notice);
  }

  void clearNotice() {
    if (_ui.notice != null) _set = _ui.withoutNotice();
  }

  /// Forgets the session here at once; the server and Google are told after.
  void signOut() {
    _later?.cancel();
    final s = account.signOut();
    unawaited(_prefs.clear());
    social.reset();
    _set = _show(null, null);
    unawaited(
      net.run(() async {
        if (s != null) await account.logout(s);
        await forget();
      }),
    );
  }

  /// Replaces this phone's log with the backup; an empty or unreadable one
  /// changes nothing.
  Future<void>
  restore() => _act(AccountBusy.restoring, 'nothing changed', () async {
    final text = await _backup.download();
    if (text.isEmpty) return 'Your backup is empty, so nothing changed.';
    final int n;
    try {
      n = await restoreLog(text);
    } on Refused {
      return 'Your backup holds no program, so nothing changed.';
    }
    await _attempt();
    return 'Restored ${thousands(n)} log ${n == 1 ? 'entry' : 'entries'} from your backup.';
  });

  /// "Keep this phone's log": the backup and lifts go, this phone's go up.
  Future<void> keepPhone() =>
      _act(AccountBusy.backingUp, 'your backup was not changed', () async {
        await _backup.delete();
        await _lifts.cleared();
        await _prefs.put(_auto, true);
        await _attempt();
        return null;
      });

  /// Deletes the backup and the lifts friends see, and stops sending either
  /// until Back up now.
  Future<void> deleteBackup() =>
      _act(AccountBusy.deleting, 'nothing was deleted', () async {
        await _backup.delete();
        await _lifts.cleared();
        await _prefs.put(_auto, false);
        await _prefs.put(_last, null);
        await _prefs.put(_seq, null);
        await _prefs.put(_state, BackupState.off.saved);
        return null;
      });

  /// Deletes the account and all it holds on the server, then signs out.
  Future<void> deleteAccount() =>
      _act(AccountBusy.deleting, 'nothing was deleted', () async {
        await _backup.deleteAccount();
        await _prefs.clear();
        social.reset();
        await forget();
        return 'Your account was deleted. Your log stays on this phone.';
      });

  Future<void> _act(
    AccountBusy busy,
    String unchanged,
    Future<String?> Function() work,
  ) async {
    if (account.session == null || _ui.busy != null) return;
    _later?.cancel();
    _set = _show(busy, null);
    final notice = await net.run(() async {
      try {
        return await work();
      } on Waits catch (e) {
        return e.offline
            ? 'No connection, so $unchanged.'
            : 'The server did not answer, so $unchanged.';
      } on Expired {
        return 'Sign in again first, so $unchanged.';
      } on SignedOut {
        return null;
      } on Object {
        return 'Could not finish, so $unchanged. Try again in a minute.';
      }
    });
    _set = _show(null, notice, notice == null ? null : busy);
  }

  /// One backup run, saving how it ended, then the lifts friends see; never
  /// throws.
  Future<void> _attempt() async {
    BackupState st;
    int? seq;
    try {
      switch (await _backup.run(await bytes())) {
        case BackupDone():
          await _prefs.put(_last, _millis);
          switch (await _lifts.sync(state(), now())) {
            case LiftsResult.done:
              await _prefs.put(_liftsFull, null);
              st = BackupState.idle;
            case LiftsResult.full:
              await _prefs.put(_liftsFull, true);
              st = BackupState.idle;
            case LiftsResult.serverFull:
              await _prefs.put(_waitUntil, _millis + serverFullWaitMs);
              st = BackupState.serverBusy;
          }
        case BackupDiverged(:final lines):
          st = BackupState.diverged;
          seq = lines;
        case BackupFull():
          st = BackupState.full;
        case BackupServerFull():
          await _prefs.put(_waitUntil, _millis + serverFullWaitMs);
          st = BackupState.serverBusy;
        case BackupStuck(seq: final s):
          st = BackupState.stuck;
          seq = s;
      }
    } on SignedOut {
      return;
    } on Expired {
      return;
    } on Waits catch (e) {
      st = e.offline ? BackupState.offline : BackupState.unavailable;
    } on Object {
      st = BackupState.unavailable;
    }
    if (account.session == null) return;
    await _prefs.put(_state, st.saved);
    await _prefs.put(_seq, seq);
  }

  BackupState get _saved => BackupState.of(_prefs[_state]) ?? BackupState.idle;

  AccountUi _show(
    AccountBusy? busy,
    String? notice, [
    AccountBusy? noticeFrom,
  ]) {
    final s = account.session;
    final last = (_prefs[_last] as int?) ?? 0;
    final seq = (_prefs[_seq] as int?) ?? 0;
    return AccountUi(
      signedIn: s != null,
      email: s?.email,
      name: s?.name,
      busy: busy,
      backup: account.expired ? BackupState.expired : _saved,
      lastBackup: last > 0
          ? _dateTime(Stamp.ofEpochSecond(last ~/ 1000, offsetOf(last ~/ 1000)))
          : null,
      seq: seq > 0 ? seq : null,
      notice: notice,
      noticeFrom: noticeFrom,
      liftsFull: _prefs[_liftsFull] == true,
    );
  }
}
