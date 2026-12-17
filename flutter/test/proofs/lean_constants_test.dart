import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/norms.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/engine/strength.dart';
import 'package:repsilon/engine/warmup.dart';
import 'package:repsilon/food/nutrition.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/home/muscles_card.dart';
import 'package:repsilon/home/train_at_home.dart';
import 'package:repsilon/home/year_activity.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/day_mix.dart';
import 'package:repsilon/log/load.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/log/recovery.dart' as recovery;
import 'package:repsilon/log/standing.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/stretch/stretch_moves.dart';

final _def = RegExp(r'^def (\w+) : [^=]+ := (.+)$', multiLine: true);
final _number = RegExp(r'\d+(\.\d+)?');

Map<String, List<double>> leanConstants(String source) => {
  for (final m in _def.allMatches(source))
    m[1]!: [for (final n in _number.allMatches(m[2]!)) double.parse(n[0]!)],
};

List<double> _pairs(List<Scheme> schemes) => [
  for (final s in schemes) ...[s.sets.toDouble(), s.reps.toDouble()],
];

int _lastAt(int rest) =>
    [for (var r = 1; r <= Wave.repsMax; r++) r]
        .lastWhere((r) => Wave.restSec(r) == rest);

int _days(String program) =>
    Programs.all.firstWhere((p) => p.id == program).days.length;

int _averageWindow() {
  const start = Day(2026, 1, 1);
  bool counts(Day d) =>
      sevenDayAverage(DayValues({start: 1.0, d: 0.0}))[d]! > 0;
  return 1 +
      [for (var i = 1; i < 30; i++) start.plusDays(i)].where(counts).length;
}

final Map<String, List<num>> dartConstants = {
  'e1rmMaxReps': [e1rmMaxReps],
  'epleyDivisor': [2 / (e1rm(1.0, 2) - 1)],
  'rpeMax': [rirForSet(0.0, false)],
  'defaultRir': [rirForSet(null, false)],
  'targetRirMain': [targetRir(Tier.t1)],
  'targetRirAccessory': [targetRir(Tier.t3)],
  'emaUp': [updateEma(1.0, 2.0) - 1],
  'emaDown': [2 - updateEma(2.0, 1.0)],
  'emaManual': [manualAlpha],
  'standingDays': [standingDays],
  'rankMin': [
    Standing(NormLift.squat, 0, 0.0, (
      female: false,
      bodyKg: 80,
      bodyLb: 80 / Norms.kgPerLb,
      age: null,
    )).rank,
  ],
  'rankMax': [
    Standing(NormLift.squat, 0, 1.0, (
      female: false,
      bodyKg: 80,
      bodyLb: 80 / Norms.kgPerLb,
      age: null,
    )).rank,
  ],
  'fullSetsPerWeek': [Muscles.fullSetsPerWeek],
  'primaryCredit': [
    Muscles.credit(
      const Targets([Muscle.chest], [Muscle.triceps]),
    )[Muscle.chest]!,
  ],
  'secondaryCredit': [
    Muscles.credit(
      const Targets([Muscle.chest], [Muscle.triceps]),
    )[Muscle.triceps]!,
  ],
  'groupTargetSets': {for (final g in MuscleGroup.values) g.targetSets}
      .toList(),
  'failureFactor': [recovery.failureFactor],
  'fullFatigue': [recovery.fullFatigue],
  'recoveredAt': [recovery.recoveredAt],
  'bigHours': [recovery.bigHours],
  'smallHours': [recovery.smallHours],
  'untrainedFull': [untrainedFull],
  'untrainedAfter': [untrainedAfter],
  'homeSets': {
    for (final moves in homeMoves.values)
      for (final (id, sets, _) in moves)
        if (id != 'nordic_curl') sets,
  }.toList(),
  'homeHoldSec': [
    for (final (id, _, reps) in homeMoves[Muscle.abs]!)
      if (id == 'plank') reps,
  ],
  'kgPerLb': [Norms.kgPerLb],
  'mlPerKg': [WaterLog.mlPerKg],
  'defaultGoalMl': [WaterLog.defaultGoalMl],
  'liftMlPerHour': [WaterLog.liftMlPerHour],
  'cardioMlPerHour': [WaterLog.cardioMlPerHour],
  'maxActivityMl': [WaterLog.maxActivityMl],
  'goalMinMl': [WaterLog.goalMinMl],
  'goalMaxMl': [WaterLog.goalMaxMl],
  'activeHours': [WaterLog.activeHours],
  'deficitThresholdMl': [WaterLog.deficitThresholdMl],
  'minReminderIntervalMinutes': [WaterLog.minReminderIntervalMinutes],
  'restT1': [Tier.t1.defaultRestSec],
  'restT2': [Tier.t2.defaultRestSec],
  'restT3': [Tier.t3.defaultRestSec],
  'restCycle': [Tier.cycle.defaultRestSec],
  'restCustom': [Tier.custom.defaultRestSec],
  'waveRestHeavy': [Wave.restSec(1)],
  'waveRestMid': [Wave.restSec(_lastAt(Wave.restSec(1)) + 1)],
  'waveRestLight': [Wave.restSec(Wave.repsMax)],
  'waveHeavyUpTo': [_lastAt(Wave.restSec(1))],
  'waveMidUpTo': [_lastAt(Wave.restSec(_lastAt(Wave.restSec(1)) + 1))],
  't1Stages': _pairs(Schemes.t1),
  't2Stages': _pairs(Schemes.t2),
  't3Stages': _pairs(Schemes.t3),
  't3BumpReps': [Schemes.t3BumpReps],
  't3Increment': [Schemes.t3Increment],
  'upperIncrement': [Lift.bench.increment],
  'lowerIncrement': [Lift.squat.increment],
  'upperT2ResetBump': [Lift.bench.t2ResetBump],
  'lowerT2ResetBump': [Lift.squat.t2ResetBump],
  't1FromFiveRm': [Progression.t1FromFiveRm(1000) / 1000],
  't2FromFiveRm': [Progression.t2FromFiveRm(1000) / 1000],
  'cycleWave': _pairs(Cycle.weeks),
  'cycleFromFiveRm': [Cycle.baseFromFiveRm(1000) / 1000],
  'cycleBump': [const Increments().cycleBump],
  'holdWave': Wave.hold.reps,
  'warmupScheme': [
    for (final (w, reps) in warmupSets(1000, bar: 0)) ...[w / 1000, reps],
  ],
  'pistolFactor': [defaultBodyweightFactors['pistol_squat']!],
  'squatFactor': [defaultBodyweightFactors['bodyweight_squat']!],
  'dipFactor': [defaultBodyweightFactors['dip']!],
  'ringDipFactor': [defaultBodyweightFactors['ring_dip']!],
  'benchDipFactor': [defaultBodyweightFactors['bench_dip']!],
  'pushUpFactor': [defaultBodyweightFactors['push_up']!],
  'kneePushUpFactor': [defaultBodyweightFactors['knee_push_up']!],
  'inclinePushUpFactor': [defaultBodyweightFactors['incline_push_up']!],
  'declinePushUpFactor': [defaultBodyweightFactors['decline_push_up']!],
  'diamondPushUpFactor': [defaultBodyweightFactors['diamond_push_up']!],
  'archerPushUpFactor': [defaultBodyweightFactors['archer_push_up']!],
  'oneArmPushUpFactor': [defaultBodyweightFactors['one_arm_push_up']!],
  'pullUpFactor': [defaultBodyweightFactors['pull_up']!],
  'invertedRowFactor': [defaultBodyweightFactors['inverted_row']!],
  'bulgarianSplitSquatFactor': [
    defaultBodyweightFactors['bulgarian_split_squat']!,
  ],
  'oneSidedHoldSec': [
    StretchMoves.all
        .where((m) => m.isUnilateral && !m.isDynamic)
        .map((m) => m.holdSec)
        .reduce((a, b) => a > b ? a : b),
  ],
  'kcalDefault': [kcalDefault.low, kcalDefault.high],
  'kjPerKcal': [OpenFoodFacts.kjPerKcal],
  'averageDays': [_averageWindow()],
  'liftFullMin': [fullLoad[Kind.lift]! / 60],
  'cardioFullMin': [fullLoad[Kind.cardio]! / 60 / 7],
  'cardioFullRpe': [fullLoad[Kind.cardio]! / 60 / 60],
  'stretchFullMin': [fullLoad[Kind.stretch]! / 60],
  'defaultCardioRpe': [defaultRpe],
  'cardioGoalMin': [Prefs(MemoryStore()).cardioGoalMin],
  'minutesPerSet': [minutesPerSet],
  'gzclpDays': [_days(Programs.gzclp)],
  'broDays': [_days('bro')],
  'pplDays': [_days('ppl')],
  'upperLowerDays': [_days('upper_lower')],
  'fullBodyDays': [_days('full_body')],
  'planWeeksMax': [Plans.weeksMax],
  'planHoldStep': [Plans.holdStep],
};

void main() {
  final lean = leanConstants(
    File('../proofs/RepsilonProofs/Constants.lean').readAsStringSync(),
  );

  test('the Lean proofs and the Dart code state the same constants', () {
    expect(lean.keys.toSet(), dartConstants.keys.toSet());
  });

  for (final MapEntry(key: name, value: dart) in dartConstants.entries) {
    test('$name in Lean equals the Dart code', () {
      final proved = lean[name];
      expect(proved, isNotNull, reason: '$name is not in Constants.lean');
      expect(proved!.length, dart.length, reason: name);
      for (final (i, v) in dart.indexed) {
        expect(v, closeTo(proved[i], 1e-9), reason: '$name[$i]');
      }
    });
  }

  test('the reader takes each definition and every number in it', () {
    expect(
      leanConstants(
        'def a : ℚ := 0.94\n'
        'def b : List (ℕ × ℕ) := [(5, 3), (6, 2)]\n'
        'theorem c : 1 = 1 := rfl\n',
      ),
      {
        'a': [0.94],
        'b': [5.0, 3.0, 6.0, 2.0],
      },
    );
  });
}
