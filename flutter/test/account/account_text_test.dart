import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/lifts.dart';
import 'package:repsilon/account/social.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/social/social_text.dart';

import 'account_cases_test.dart' show fold;

FriendLift _lift(List<Object?> l) => FriendLift(
  l[0]! as String,
  l[1]! as String,
  l[2]! as String,
  l[3]! as String,
  Stamp.ofEpochSecond(l[4]! as int, l[5]! as int),
  l[6]! as int,
);

List<Object?> _pt(Pt p) => [p.t.format(), p.v];

void main() {
  final cases = {
    for (final c in (jsonDecode(
      File('test/fixtures/cases/account_text.json').readAsStringSync(),
    ) as List).cast<Map<String, Object?>>())
      (c['in']! as Map)['kind']: c,
  };
  Object? out(String kind) => cases[kind]!['out'];
  Map<String, Object?> input(String kind) =>
      cases[kind]!['in']! as Map<String, Object?>;

  final rowsIn = input('rows');
  final mine = Lifts.rows(
    fold((rowsIn['log']! as List).cast<String>()),
    parseOffsetDateTime(rowsIn['now']! as String)!,
  );

  test('friend codes read as Kotlin reads them', () {
    for (final c in (out('friendCode')! as List).cast<List<Object?>>()) {
      final code = friendCode(c[0]! as String);
      expect([c[0], code, code == null ? null : showCode(code)], c);
    }
  });

  test('display names are cleaned as Kotlin cleans them', () {
    for (final c in (out('displayName')! as List).cast<List<Object?>>()) {
      final typed = c[0]! as String;
      expect([typed, displayName(typed), Lifts.clean(typed)], c);
    }
  });

  test('lift rows and their keys are the Kotlin ones', () {
    expect([
      for (final r in mine) {'json': r.json(), 'key': r.key},
    ], out('rows'));
  });

  test('matchups, the score and the sentences', () {
    final theirs = [
      for (final l in (input('matchups')['theirs']! as List)) _lift(l as List),
    ];
    final ms = matchups(mine, theirs);
    final ties = matchups(mine, [
      for (final r in mine)
        FriendLift('f', r.session, r.exercise, r.name, r.startedAt, r.e1rm),
    ]);
    expect({
      'matchups': [
        for (final m in ms)
          [m.exercise, m.name, m.mine, m.theirs, m.margin, m.share],
      ],
      'score': score(ms),
      'lead': leadSentence(ms, 'Zed'),
      'closest': closest(ms),
      'ties': {
        'score': score(ties),
        'lead': leadSentence(ties, 'שלום'),
        'closest': closest(ties),
      },
      'behind': leadSentence([
        for (final m in ms) Matchup(m.exercise, m.name, m.theirs - 1, m.theirs),
      ], 'Zed'),
    }, out('matchups'));
  });

  test('the weekly trend in each zone', () {
    final theirs = [
      for (final l in (input('trend')['theirs']! as List)) _lift(l as List),
    ];
    final got = [
      for (final m in matchups(mine, theirs))
        for (final z in [0, -8 * 3600, 5 * 3600 + 1800])
          if (trend(m.exercise, mine, theirs, (_) => z) case (final a, final b))
            {
              'exercise': m.exercise,
              'zone': z,
              'mine': a.map(_pt).toList(),
              'theirs': b.map(_pt).toList(),
            },
    ];
    expect(got, out('trend'));
  });

  test('the trend keeps the last 52 weeks', () {
    final theirs = [
      for (final l in (input('trendWeeks')['theirs']! as List))
        _lift(l as List),
    ];
    final (a, b) = trend('squat', const [], theirs, (_) => 0);
    expect({
      'mine': a.length,
      'theirs': b.map(_pt).toList(),
    }, out('trendWeeks'));
  });

  test('the backup and sharing lines', () {
    final got = [
      for (final c in (out('lines')! as List).cast<Map<String, Object?>>())
        if (AccountUi(
              signedIn: true,
              backup: BackupState.of(c['backup'])!,
              seq: c['seq'] as int?,
              lastBackup: c['last'] as String?,
              liftsFull: c['liftsFull']! as bool,
            )
            case final ui)
          {
            'backup': c['backup'],
            'seq': c['seq'],
            'last': c['last'],
            'liftsFull': c['liftsFull'],
            'started': backupLine(ui),
            'fresh': backupLine(ui, started: false),
            'sharing': sharingLine(ui),
          },
    ];
    expect(got, out('lines'));
  });
}
