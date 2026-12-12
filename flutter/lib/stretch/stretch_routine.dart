import 'stretch_move.dart';

final class StretchRoutine {
  const StretchRoutine(
    this.id,
    this.name,
    this.description,
    this.frequency,
    this.moves, {
    this.note,
    this.custom = false,
    this.goal = '',
    this.pick = '',
  });

  final String id;
  final String name;
  final String description;
  final String frequency;
  final List<StretchMove> moves;
  final String? note;
  final bool custom;
  final String goal;
  final String pick;

  int get totalDurationSec => moves.fold(0, (sum, m) => sum + m.holdSec);
  int get estimatedMinutes => (totalDurationSec + 59) ~/ 60;
  String get key => custom ? id : name;
}

abstract final class StretchRoutines {
  static const idAfterWorkout = 'after_workout';
  static const idFlexibility = 'flexibility';
  static const idDance = 'dance';
  static const idAthletics = 'athletics';
  static const idAthleticsDynamic = 'athletics_dynamic';

  static const ids = {
    idAfterWorkout,
    idFlexibility,
    idDance,
    idAthletics,
    idAthleticsDynamic,
    'desk-reset',
    'runners-cooldown',
    'morning-flow',
    'bedtime-wind-down',
    'limber-11',
    'starting-to-stretch',
    'sun-salutation-a',
    'simple-6',
    'low-back-relief',
    'hip-flexor-reset',
    'front-splits',
    'overhead-mobility',
    'deep-squat-prep',
    'calves-and-ankles',
    'cyclists-cooldown',
    'throwers-shoulder',
    'golf-warm-up',
  };

  static const holdSecMin = 5;
  static const holdSecMax = 300;
  static const holdStep = 5;

  static bool holdInRange(int sec) => sec >= holdSecMin && sec <= holdSecMax;
}
