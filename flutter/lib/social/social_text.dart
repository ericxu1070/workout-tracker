import '../account/lifts.dart';
import '../account/social.dart';
import '../account/social_model.dart';
import '../engine/programs.dart';
import '../home/format.dart';
import '../log/kotlin.dart';
import '../log/time.dart';
import '../remind/habit.dart' show OffsetOf;

const _sees =
    'will see when you train and for how long, and for each exercise your best set, how many sets you did and your estimated 1RM, but never your food, water or body weight.';

/// [s], someone else's text, kept from changing the direction of the
/// sentence around it.
String iso(String s) => '\u2068$s\u2069';

String acceptConsent(String name) => '${iso(name)} $_sees';

const sendConsent = 'The person with this code $_sees';

final _code = RegExp(r'^[0-9A-HJKMNP-TV-Z]{8}$');

/// [typed] as the server reads a friend code, or null until it is one.
String? friendCode(String typed) {
  final out = StringBuffer();
  for (final c in typed.codeUnits) {
    final upper = switch (c) {
      >= 0x30 && <= 0x39 || >= 0x41 && <= 0x5a => c,
      >= 0x61 && <= 0x7a => c - 0x20,
      _ => null,
    };
    if (upper == null) continue;
    out.writeCharCode(switch (upper) {
      0x4f => 0x30,
      0x49 || 0x4c => 0x31,
      _ => upper,
    });
  }
  final code = out.toString();
  return _code.hasMatch(code) ? code : null;
}

String showCode(String code) => [
  for (var i = 0; i < code.length; i += 4)
    code.substring(i, i + 4 > code.length ? code.length : i + 4),
].join('-');

/// [typed] as a display name the server takes, or null.
String? displayName(String typed) {
  final c = Lifts.clean(typed);
  return c.isNotEmpty && c.runes.length <= 40 ? c : null;
}

/// One exercise both people logged: each one's best estimated 1RM, in lb.
final class Matchup {
  const Matchup(this.exercise, this.name, this.mine, this.theirs);

  final String exercise;
  final String name;
  final int mine;
  final int theirs;

  int get margin => mine - theirs;

  /// The user's part of the split bar, each side keeping a short mark.
  double get share {
    final double s;
    if (mine == theirs) {
      s = 0.5;
    } else if (mine > 0 && theirs > 0) {
      s = toFloat(mine / (mine + theirs));
    } else if (mine < 0 && theirs < 0) {
      s = toFloat(theirs.abs() / (mine.abs() + theirs.abs()));
    } else {
      s = mine > theirs ? 1.0 : 0.0;
    }
    return s.clamp(toFloat(0.04), toFloat(0.96));
  }
}

const _big = ['squat', 'bench', 'deadlift'];

int _order(String id) => switch (_big.indexOf(id)) {
  < 0 => _big.length,
  final i => i,
};

/// Every exercise both logged, paired by id; a hold is no matchup.
List<Matchup> matchups(List<LiftRow> mine, List<FriendLift> theirs) {
  final their = <String, List<FriendLift>>{};
  for (final t in theirs) {
    (their[t.exercise] ??= []).add(t);
  }
  final ours = <String, List<LiftRow>>{};
  for (final r in mine) {
    (ours[r.exercise] ??= []).add(r);
  }
  return sortedWith([
    for (final MapEntry(key: id, value: rows) in ours.entries)
      if (their[id] case final t? when !Catalog.hold.contains(id))
        Matchup(
          id,
          rows.first.name,
          rows.map((r) => r.e1rm).reduce((a, b) => a > b ? a : b),
          t.map((r) => r.e1rm).reduce((a, b) => a > b ? a : b),
        ),
  ], compareBy<Matchup>([(m) => _order(m.exercise), (m) => lowercase(m.name)]));
}

String score(List<Matchup> list) =>
    '${list.where((m) => m.margin > 0).length}–'
    '${list.where((m) => m.margin < 0).length}';

String leadSentence(List<Matchup> list, String them) {
  final ahead = list.where((m) => m.margin > 0).length;
  final behind = list.where((m) => m.margin < 0).length;
  return ahead > behind
      ? 'You lead ${iso(them)}.'
      : behind > ahead
      ? '${iso(them)} leads you.'
      : 'You and ${iso(them)} are even.';
}

/// The lift nearest to changing hands; null when every lift is level.
String? closest(List<Matchup> list) {
  if (!list.any((m) => m.margin != 0)) return null;
  final m = minWithOrNull(
    list,
    (a, b) => a.margin.abs().compareTo(b.margin.abs()),
  )!;
  return 'Closest: ${m.name}, ${m.margin > 0
      ? 'you lead by ${lbs(m.margin)}'
      : m.margin < 0
      ? 'you trail by ${lbs(-m.margin)}'
      : 'you are even'}';
}

const trendWeeks = 52;

/// A point of a chart line.
typedef Pt = ({Stamp t, double v});

/// Each side's best e1RM a week for [exercise], on the latest [trendWeeks]
/// weeks either logged it, each point at its week's Monday.
(List<Pt>, List<Pt>) trend(
  String exercise,
  List<LiftRow> mine,
  List<FriendLift> theirs,
  OffsetOf offsetOf,
) {
  Day week(Stamp t) =>
      Stamp.ofEpochSecond(t.epochSecond, offsetOf(t.epochSecond)).date.monday;
  Map<Day, int> best(Iterable<(Stamp, int)> xs) {
    final out = <Day, int>{};
    for (final (t, v) in xs) {
      final w = week(t);
      if (out[w] == null || v > out[w]!) out[w] = v;
    }
    return out;
  }

  final a = best([
    for (final r in mine)
      if (r.exercise == exercise) (r.startedAt, r.e1rm),
  ]);
  final b = best([
    for (final r in theirs)
      if (r.exercise == exercise) (r.startedAt, r.e1rm),
  ]);
  final all = {...a.keys, ...b.keys}.toList()..sort();
  final weeks = all
      .skip(all.length > trendWeeks ? all.length - trendWeeks : 0)
      .toSet();
  List<Pt> pts(Map<Day, int> m) => [
    for (final d in m.keys.where(weeks.contains).toList()..sort())
      (t: _startOfDay(d, offsetOf), v: m[d]!.toDouble()),
  ];
  return (pts(a), pts(b));
}

Stamp _startOfDay(Day d, OffsetOf offsetOf) {
  final guess = d.epochDay * 86400;
  return Stamp(d, 0, offsetOf(guess - offsetOf(guess)));
}

/// A number as people write it, with the minus sign for a negative one.
String num(int v) => '${v < 0 ? '\u2212' : ''}${thousands(v.abs())}';

String lbs(int v) => '${num(v)} lb';

String signed(int v) => v > 0 ? '+${num(v)}' : num(v);

/// [name] cut to fit beside a chart's last point.
String short(String name) {
  final cps = name.runes.toList();
  return cps.length <= 12
      ? name
      : '${String.fromCharCodes(cps.take(11))}\u2026';
}

String problemLine(
  SocialProblem? problem, {
  required bool expired,
  required bool stale,
}) => expired
    ? 'Signed out on the server. Sign in again to see friends.'
    : problem == SocialProblem.offline
    ? stale
          ? 'No connection, so this may be out of date.'
          : 'No connection, so friends could not load.'
    : stale
    ? 'The server did not answer, so this may be out of date.'
    : 'The server did not answer, so friends could not load.';
