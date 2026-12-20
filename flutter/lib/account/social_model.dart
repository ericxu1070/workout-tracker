import 'dart:async';

import 'package:flutter/foundation.dart';

import '../log/kotlin.dart';
import '../log/time.dart';
import '../remind/habit.dart' show OffsetOf;
import '../settings/store.dart';
import 'account.dart';
import 'account_model.dart';
import 'social.dart';
import 'supabase.dart';

/// What Social is doing right now; the control that started it waits.
enum SocialBusy {
  saving('Saving…'),
  sending('Sending…'),
  accepting('Accepting…'),
  removing('Removing…');

  const SocialBusy(this.label);

  final String label;
}

/// Why Social's last read did not finish.
enum SocialProblem { offline, unavailable, expired }

/// Social as the screens show it, as `SocialUi` in `ui/Social.kt`.
final class SocialUi {
  const SocialUi({
    this.circle,
    this.loading = false,
    this.problem,
    this.busy,
    this.about,
    this.notice,
    this.sentTo = const {},
    this.friendId,
    this.friendLifts,
    this.friendProblem,
    this.compared = const {},
  });

  /// Null until the first read finishes.
  final Circle? circle;
  final bool loading;
  final SocialProblem? problem;
  final SocialBusy? busy;
  final String? about;
  final String? notice;

  /// The code each request from this phone went to, by addressee.
  final Map<String, String> sentTo;
  final String? friendId;
  final List<FriendLift>? friendLifts;
  final SocialProblem? friendProblem;

  /// Each friend's lifts as the Account tab read them, by friend id.
  final Map<String, List<FriendLift>> compared;

  static const _keep = Object();

  SocialUi copyWith({
    Object? circle = _keep,
    bool? loading,
    Object? problem = _keep,
    Object? busy = _keep,
    Object? about = _keep,
    Object? notice = _keep,
    Map<String, String>? sentTo,
    Object? friendId = _keep,
    Object? friendLifts = _keep,
    Object? friendProblem = _keep,
    Map<String, List<FriendLift>>? compared,
  }) => SocialUi(
    circle: identical(circle, _keep) ? this.circle : circle as Circle?,
    loading: loading ?? this.loading,
    problem: identical(problem, _keep)
        ? this.problem
        : problem as SocialProblem?,
    busy: identical(busy, _keep) ? this.busy : busy as SocialBusy?,
    about: identical(about, _keep) ? this.about : about as String?,
    notice: identical(notice, _keep) ? this.notice : notice as String?,
    sentTo: sentTo ?? this.sentTo,
    friendId: identical(friendId, _keep) ? this.friendId : friendId as String?,
    friendLifts: identical(friendLifts, _keep)
        ? this.friendLifts
        : friendLifts as List<FriendLift>?,
    friendProblem: identical(friendProblem, _keep)
        ? this.friendProblem
        : friendProblem as SocialProblem?,
    compared: compared ?? this.compared,
  );
}

typedef _Change = SocialUi Function(SocialUi);

/// Social as the app uses it, as `SocialModel.kt`: nothing is read until a
/// screen asks, every request runs on the account's [Serial], and a result
/// that lands after a sign-out or another sign-in is dropped ([reset]).
final class SocialModel extends ChangeNotifier {
  SocialModel(
    this._social,
    this._account,
    this._prefs,
    this._net,
    this._offsetOf,
  );

  final Social _social;
  final Account _account;
  final PrefStore _prefs;
  final Serial _net;
  final OffsetOf _offsetOf;

  static const sentToKey = 'socialSentTo';

  var _ui = const SocialUi();
  SocialUi get ui => _ui;
  set _set(SocialUi v) {
    _ui = v;
    notifyListeners();
  }

  int _generation = 0;
  var _compareAsked = false;
  final _compared = <String>{};

  /// How many friends the Account tab compares with.
  static const compareCap = 50;

  /// Reads who the user is on Social, their friends and requests.
  Future<void> load() async {
    if (_account.session == null || _ui.loading) return;
    _set = _ui.copyWith(loading: true);
    await _onNet(
      (e) => _ui.copyWith(loading: false, problem: _problem(e)),
      _read,
    );
  }

  /// A friend's page: their rows, and the circle too when the tab never
  /// read it.
  Future<void> openFriend(String id) async {
    if (_account.session == null) return;
    _set = _ui.copyWith(
      friendId: id,
      friendLifts: _ui.friendId == id ? _ui.friendLifts : null,
      friendProblem: null,
    );
    await _onNet(
      (e) {
        final u = _ui.copyWith(friendProblem: _problem(e));
        return u.circle == null ? u.copyWith(problem: _problem(e)) : u;
      },
      () async {
        final read = _ui.circle == null ? await _read() : null;
        final lifts = [for (final l in await _social.history(id)) _local(l)];
        return (SocialUi u) {
          final r = read?.call(u) ?? u;
          return r.friendId == id
              ? r.copyWith(friendLifts: lifts, friendProblem: null)
              : r;
        };
      },
    );
  }

  /// Reads the circle, then each friend's lifts (the first [compareCap]),
  /// once a session for each friend, so a friend added since is read too;
  /// [again] reads them all anew if they were read before.
  Future<void> compare({bool again = false}) async {
    if (_account.session == null || (again && !_compareAsked)) return;
    final first = !_compareAsked;
    _compareAsked = true;
    if (again) _compared.clear();
    if (again || (first && _ui.circle == null)) {
      await _onNet((e) => _ui.copyWith(problem: _problem(e)), _read);
    }
    for (final f in [...?_ui.circle?.friends.take(compareCap)]) {
      if (!_compared.add(f.id)) continue;
      await _onNet((_) => _ui, () async {
        final lifts = [for (final l in await _social.history(f.id)) _local(l)];
        return (SocialUi u) =>
            u.copyWith(compared: {...u.compared, f.id: lifts});
      });
    }
  }

  /// Makes the profile (and with it the friend code) or renames it.
  Future<bool> setName(String name) =>
      _act(SocialBusy.saving, null, 'your name was not saved', () async {
        if (_ui.circle?.name == null) {
          await _social.createProfile(name);
        } else {
          await _social.rename(name);
        }
        return null;
      });

  /// Sends a request to [code]'s owner; true once one is pending or they
  /// are friends.
  Future<bool> request(String code) {
    final before = {...?_ui.circle?.outgoing};
    return _act(SocialBusy.sending, null, 'the request was not sent', () async {
      switch (await _social.request(code)) {
        case RequestAnswer.requested || RequestAnswer.friends:
          final added = (await _social.circle()).outgoing
              .where((o) => !before.contains(o))
              .toSet();
          if (added.length == 1) {
            await _prefs.put(
              sentToKey,
              _text({..._sentTo(), added.single: code}),
            );
          }
          return null;
        case RequestAnswer.notFound:
          return 'No one has that code. Check it with your friend.';
        case RequestAnswer.ownCode:
          return 'That is your own code.';
        case RequestAnswer.tooManyPending:
          return 'You have 20 requests no one has answered. Cancel one to send another.';
        case RequestAnswer.rateLimited:
          return 'Too many codes were not found in the last hour. Try again later.';
      }
    });
  }

  Future<bool> accept(Person person) =>
      _act(SocialBusy.accepting, person.id, 'nothing changed', () async {
        await _social.accept(person.id);
        return null;
      });

  /// Declines, cancels or removes, whichever [id]'s row is.
  Future<bool> remove(String id) =>
      _act(SocialBusy.removing, id, 'nothing changed', () async {
        await _social.remove(id);
        return null;
      });

  void clearNotice() {
    if (_ui.notice != null) _set = _ui.copyWith(notice: null);
  }

  /// Someone else, or no one, is signed in now.
  void reset() {
    _generation++;
    _compareAsked = false;
    _compared.clear();
    _set = const SocialUi();
  }

  Future<bool> _act(
    SocialBusy busy,
    String? about,
    String unchanged,
    Future<String?> Function() work,
  ) async {
    if (_account.session == null || _ui.busy != null) return false;
    _set = _ui.copyWith(busy: busy, about: about, notice: null);
    var done = false;
    await _onNet(
      (e) =>
          _ui.copyWith(busy: null, about: null, notice: _failed(e, unchanged)),
      () async {
        final answer = await work();
        _Change? read;
        try {
          read = await _read();
        } on Object {
          read = null;
        }
        done = answer == null;
        return (SocialUi u) => (read?.call(u) ?? u).copyWith(
          busy: null,
          about: null,
          notice: answer,
        );
      },
    );
    return done;
  }

  Future<void> _onNet(
    SocialUi Function(Object) fail,
    Future<_Change> Function() work,
  ) async {
    final g = _generation;
    final _Change next = await _net.run(() async {
      try {
        return await work();
      } on Object catch (e) {
        return (_) => fail(e);
      }
    });
    if (g == _generation) _set = next(_ui);
  }

  Future<_Change> _read() async {
    final c = await _social.circle();
    final sent = {
      for (final e in _sentTo().entries)
        if (c.outgoing.contains(e.key)) e.key: e.value,
    };
    await _prefs.put(sentToKey, _text(sent));
    return (SocialUi u) =>
        u.copyWith(circle: c, sentTo: sent, loading: false, problem: null);
  }

  FriendLift _local(FriendLift l) {
    final at = l.startedAt.epochSecond;
    return FriendLift(
      l.user,
      l.session,
      l.exercise,
      l.name,
      Stamp.ofEpochSecond(at, _offsetOf(at)),
      l.e1rm,
    );
  }

  Map<String, String> _sentTo() => {
    for (final l in kotlinLines((_prefs[sentToKey] as String?) ?? ''))
      if (l.contains('\t')) substringBefore(l, '\t'): substringAfter(l, '\t'),
  };

  static String _text(Map<String, String> m) =>
      [for (final e in m.entries) '${e.key}\t${e.value}'].join('\n');

  static SocialProblem _problem(Object e) => switch (e) {
    Expired() => SocialProblem.expired,
    Waits(offline: true) => SocialProblem.offline,
    _ => SocialProblem.unavailable,
  };

  static String? _failed(Object e, String unchanged) => switch (e) {
    Expired() => 'Sign in again first, so $unchanged.',
    Waits(offline: true) => 'No connection, so $unchanged.',
    Waits() => 'The server did not answer, so $unchanged.',
    SignedOut() => null,
    _ => 'Could not finish, so $unchanged. Try again in a minute.',
  };
}
