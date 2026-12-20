import 'dart:convert';
import 'dart:io';

import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/lifts.dart';
import 'package:repsilon/account/social.dart';
import 'package:repsilon/account/social_model.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/time.dart';

import '../account/account_cases_test.dart' show fold;

/// The synthetic log lines the account oracle cases are built from.
final List<String> liftingLines = [
  for (final c in (jsonDecode(
    File('test/fixtures/cases/account_text.json').readAsStringSync(),
  ) as List).cast<Map<String, Object?>>())
    if ((c['in']! as Map)['kind'] == 'rows')
      ...((c['in']! as Map)['log']! as List).cast<String>(),
];

final AppState lifting = fold(liftingLines);

final liftsNow = Stamp.parse('2026-11-30T12:00:00-08:00');

final List<LiftRow> mine = Lifts.rows(lifting, liftsNow);

const signedIn = AccountUi(
  signedIn: true,
  name: 'Sam Lifter',
  email: 'sam@example.com',
  lastBackup: 'Mon, Nov 30, 6:42 PM',
  seq: 1234,
);

const Person alex = (id: 'f1', name: 'Alex');
const Person jo = (id: 'f2', name: 'Jo Smith-Delacroix-Hernandez');
const Person riley = (id: 'r1', name: 'Riley');

const circle = Circle(
  name: 'Sam',
  code: '7K3M9QAZ',
  friends: [alex, jo],
  incoming: [riley],
  outgoing: ['o1', 'o2'],
);

const social = SocialUi(circle: circle, sentTo: {'o1': 'Q4RT8WXY'});

FriendLift _lift(String session, String ex, String name, String at, int e1rm) =>
    FriendLift(alex.id, session, ex, name, Stamp.parse(at), e1rm);

/// Alex's lifts: squat ahead, bench behind, deadlift even, and an assisted
/// pull-up, over a few weeks.
final List<FriendLift> alexLifts = [
  _lift('a1', 'squat', 'Squat', '2026-10-05T18:00:00-07:00', 250),
  _lift('a2', 'squat', 'Squat', '2026-10-19T18:00:00-07:00', 262),
  _lift('a3', 'squat', 'Squat', '2026-11-03T18:00:00-08:00', 275),
  _lift('a1', 'bench', 'Bench press', '2026-10-05T18:00:00-07:00', 170),
  _lift('a3', 'bench', 'Bench press', '2026-11-03T18:00:00-08:00', 195),
  _lift('a3', 'deadlift', 'Deadlift', '2026-11-03T18:00:00-08:00', 315),
  _lift(
    'a3',
    'assisted_pull_up',
    'Assisted pull-up',
    '2026-11-03T18:00:00-08:00',
    -50,
  ),
];

/// [social] with Alex's lifts read.
final SocialUi withAlex = SocialUi(
  circle: circle,
  sentTo: social.sentTo,
  friendId: alex.id,
  friendLifts: alexLifts,
);
