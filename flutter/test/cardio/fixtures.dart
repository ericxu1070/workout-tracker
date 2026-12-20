import 'package:flutter/widgets.dart';
import 'package:repsilon/ui/pick_time.dart';
import 'package:repsilon/cardio/cardio_screen.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/remind/habit.dart';

import '../water/fixtures.dart';
import '../water/recorder.dart';

export '../water/fixtures.dart';
export '../water/recorder.dart';

CardioLogged session(
  String id,
  String activity,
  String name,
  Stamp start,
  int minutes, {
  int? distanceM,
  double? rpe,
  String? notes,
}) => CardioLogged(
  entryId: id,
  activity: activity,
  name: name,
  startedAt: start.format(),
  durationSec: minutes * 60,
  distanceM: distanceM,
  rpe: rpe,
  notes: notes,
);

/// Four weeks of synthetic cardio, a custom activity and a weigh-in.
final cardioSeed = <Event>[
  BodyWeightLogged(
    entryId: 'bw1',
    at: at(today.minusDays(20), 7, 0).format(),
    weight: 172.4,
  ),
  session(
    'c1',
    'running',
    'Running',
    at(today.minusDays(22), 7, 5),
    34,
    distanceM: 6437,
  ),
  session(
    'c2',
    'cycling',
    'Cycling',
    at(today.minusDays(15), 17, 40),
    62,
    distanceM: 24140,
  ),
  session(
    'c3',
    'swimming',
    'Swimming',
    at(today.minusDays(8), 6, 30),
    41,
    distanceM: 1509,
  ),
  session(
    'c4',
    'running',
    'Running',
    at(today.minusDays(2), 7, 10),
    28,
    distanceM: 5000,
    rpe: 7.5,
    notes: 'Easy loop',
  ),
  session('c5', 'trail_ride', 'Trail ride', at(today, 6, 45), 45),
];

/// Picks [answer] for every time asked.
PickTime picks(LocalTime? answer, [List<LocalTime>? asked]) => (initial) async {
  asked?.add(initial);
  return answer;
};

Widget cardio(
  Recorder log, {
  FakeAlarms? alarms,
  PickTime? pickTime,
  bool lifting = false,
  VoidCallback? onLifting,
  VoidCallback? onStarted,
}) => Live(
  log,
  (state) => CardioScreen(
    state: state,
    now: log.now,
    apply: log.apply,
    alarms: alarms ?? FakeAlarms(),
    pickTime: pickTime ?? picks(null),
    goalMin: 150,
    lifting: lifting,
    onLifting: onLifting,
    onStarted: onStarted,
  ),
);
