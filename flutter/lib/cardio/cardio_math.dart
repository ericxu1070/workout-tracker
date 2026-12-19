import 'dart:math' as math;

import '../engine/activities.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/exact.dart';
import '../log/kotlin.dart';
import '../log/time.dart';

/// Finished sessions whose own start date falls in the week from [monday],
/// newest first.
List<Cardio> cardioWeek(AppState state, Day monday) => sortedWith(
  state.cardio.values.where(
    (c) =>
        !c.startedAt.date.isBefore(monday) &&
        c.startedAt.date.isBefore(monday.plusDays(7)),
  ),
  (a, b) => b.startedAt.compareTo(a.startedAt),
);

/// Where the distance slider snaps in [unit].
double distanceStep(DistanceUnit unit) => switch (unit) {
  DistanceUnit.mi => 0.1,
  DistanceUnit.yd => 25,
  DistanceUnit.m => 100,
};

/// The distance slider's right end: its default reach, a bit past
/// [longestM] for this activity, or [typed], whichever is biggest.
double distanceMax(DistanceUnit unit, int? longestM, double typed) {
  final reach = switch (unit) {
    DistanceUnit.mi => 10.0,
    DistanceUnit.yd => 2000.0,
    DistanceUnit.m => 10000.0,
  };
  final step = distanceStep(unit);
  final longest =
      ((longestM ?? 0) / unit.meters * 1.2 / step).ceilToDouble() * step;
  return [reach, longest, typed].reduce(math.max);
}

/// 5.0 or 3.12 miles (a second decimal only when typed); 1,500 yards.
String distanceValue(double v, DistanceUnit unit) => unit != DistanceUnit.mi
    ? thousands(mathRound(v))
    : (v * 10 - mathRound(v * 10)).abs() < 1e-4
    ? v.toStringAsFixed(1)
    : v.toStringAsFixed(2);

/// 3.10 mi, 1,650 yd from [meters], in the activity's unit.
String distanceText(int meters, DistanceUnit unit) => unit == DistanceUnit.mi
    ? '${(meters / unit.meters).toStringAsFixed(2)} mi'
    : '${thousands(mathRound(meters / unit.meters))} ${unit.label}';

const _paced = {'running', 'treadmill', 'walking', 'hiking', 'snowshoeing'};

/// 8:18 /mi on foot, 2:05 /100 yd swimming, 2:01 /500 m rowing, else
/// 14.2 mph.
String cardioPace(
  String activity,
  DistanceUnit unit,
  int meters,
  int durationSec,
) {
  final (per, label) = switch (unit) {
    DistanceUnit.yd => (100, '/100 yd'),
    DistanceUnit.m => (500, '/500 m'),
    DistanceUnit.mi => (1, '/mi'),
  };
  if (unit == DistanceUnit.mi && !_paced.contains(activity)) {
    if (durationSec == 0) {
      return '${(meters / unit.meters / (durationSec / 3600.0)).toStringAsFixed(1)} mph';
    }
    final mph =
        Exact.int(meters) *
        Exact.int(3600) /
        (Exact.of(unit.meters) * Exact.int(durationSec));
    return '${mph.fixed(1)} mph';
  }
  final sec = mathRound(durationSec * per * unit.meters / meters);
  String two(int n) => n.toString().padLeft(2, '0');
  final clock = sec >= 3600
      ? '${sec ~/ 3600}:${two(sec % 3600 ~/ 60)}:${two(sec % 60)}'
      : '${sec ~/ 60}:${two(sec % 60)}';
  return '$clock $label';
}

/// The stop, log-past or edit sheet's draft. [maxSec] caps the duration;
/// [reach] is the longest distance typed, which keeps the slider stretched
/// to it. [now] is set when the sheet logs a past session (a blank run id)
/// or edits a finished one, and then the activity and start change too.
final class CardioDraft {
  const CardioDraft(
    this.run,
    this.maxSec, {
    int? durationSec,
    this.distance = 0,
    this.distanceText,
    this.rpe = 0,
    this.notes = '',
    this.reach = 0,
    this.now,
  }) : durationSec = durationSec ?? maxSec;

  final CardioRun run;
  final int maxSec;
  final int durationSec;
  final double distance;
  final String? distanceText;
  final int rpe;
  final String notes;
  final double reach;
  final Stamp? now;

  DistanceUnit? get unit => Activities.of(run.activity)?.unit;

  int? get distanceM => switch (unit) {
    final u? when mathRound(distance * u.meters) > 0 => mathRound(
      distance * u.meters,
    ),
    _ => null,
  };

  double? get rpeValue => rpe == 0 ? null : 0.5 + rpe * 0.5;

  bool get canSave =>
      durationSec >= Commands.cardioDurationSec.first &&
      durationSec <= Commands.cardioDurationSec.last &&
      !(now != null && run.startedAt.isAfter(now!));

  CardioDraft copyWith({
    CardioRun? run,
    int? durationSec,
    double? distance,
    String? Function()? distanceText,
    int? rpe,
    String? notes,
    double? reach,
  }) => CardioDraft(
    run ?? this.run,
    maxSec,
    durationSec: durationSec ?? this.durationSec,
    distance: distance ?? this.distance,
    distanceText: distanceText == null ? this.distanceText : distanceText(),
    rpe: rpe ?? this.rpe,
    notes: notes ?? this.notes,
    reach: reach ?? this.reach,
    now: now,
  );

  /// Switched to activity [a]; a distance in another unit no longer means
  /// anything, so it is dropped.
  CardioDraft withActivity(Activity a) {
    final moved = CardioRun(run.id, a.id, a.name, run.startedAt);
    return Activities.of(a.id)?.unit == unit
        ? copyWith(run: moved)
        : copyWith(run: moved, distance: 0, distanceText: () => null, reach: 0);
  }
}

extension on CardioRun {
  CardioRun startingAt(Stamp at) => CardioRun(id, activity, name, at);
}

/// Moves the draft's start by [days].
CardioDraft shiftDay(CardioDraft d, int days) => d.copyWith(
  run: d.run.startingAt(
    Stamp(
      d.run.startedAt.date.plusDays(days),
      d.run.startedAt.secondOfDay,
      d.run.startedAt.offset,
    ),
  ),
);

/// The draft started at [hour]:[minute] on the same day, on the minute.
CardioDraft startingAt(CardioDraft d, int hour, int minute) => d.copyWith(
  run: d.run.startingAt(
    Stamp(
      d.run.startedAt.date,
      hour * 3600 + minute * 60,
      d.run.startedAt.offset,
    ),
  ),
);

/// The sheet for logging a past [a] session that ended [now]: [sec] long,
/// the user's usual for it (`usualSec`, ADR 100), else 30 minutes.
CardioDraft cardioPast(Activity a, Stamp now, [int? sec]) {
  final durationSec = sec ?? 30 * 60;
  final start = now.plusSeconds(-durationSec);
  return CardioDraft(
    CardioRun(
      '',
      a.id,
      a.name,
      Stamp(start.date, start.secondOfDay - start.second, start.offset),
    ),
    Commands.cardioDurationSec.last,
    durationSec: durationSec,
    now: now,
  );
}

/// The sheet for editing the finished session [c], prefilled.
CardioDraft cardioEdit(Cardio c, Stamp now) {
  final unit = Activities.of(c.activity)?.unit;
  final d = unit != null && c.distanceM != null
      ? c.distanceM! / unit.meters
      : 0.0;
  return CardioDraft(
    CardioRun(c.id, c.activity, c.name, c.startedAt),
    Commands.cardioDurationSec.last,
    durationSec: c.durationSec,
    distance: d,
    rpe: c.rpe == null ? 0 : mathRound(c.rpe! * 2 - 1),
    notes: c.notes ?? '',
    reach: d,
    now: now,
  );
}

/// The stop sheet for the session under way, its time frozen at [now].
CardioDraft cardioStop(CardioRun run, Stamp now) {
  final r = Commands.cardioDurationSec;
  return CardioDraft(
    run,
    Stamp.secondsBetween(run.startedAt, now).clamp(r.first, r.last),
  );
}

/// The time [run]'s clock shows: [now], or the moment Stop was tapped while
/// its stop [draft] is open.
Stamp cardioClock(CardioRun run, CardioDraft? draft, Stamp now) =>
    draft != null && draft.now == null && draft.run.id == run.id
    ? run.startedAt.plusSeconds(draft.maxSec)
    : now;

/// The duration that ends at the first [hour]:[minute] after [start], kept
/// within a minute and [maxSec]. The end keeps the start's seconds, so the
/// length is whole minutes.
int durationEndingAt(Stamp start, int hour, int minute, int maxSec) {
  var end = Stamp(
    start.date,
    hour * 3600 + minute * 60 + start.second,
    start.offset,
  );
  if (!end.isAfter(start)) {
    end = Stamp(end.date.plusDays(1), end.secondOfDay, end.offset);
  }
  return Stamp.secondsBetween(start, end).clamp(math.min(60, maxSec), maxSec);
}

/// The sheet's title: "Save running session", "Log past session" or "Edit
/// session".
String cardioSheetTitle(CardioDraft d) {
  final n = d.run.name;
  if (d.now == null) {
    final keep =
        n.length > 1 &&
        RegExp(r'\p{Lu}', unicode: true).hasMatch(n.substring(1));
    return 'Save ${keep ? n : n.toLowerCase()} session';
  }
  return d.run.id.isEmpty ? 'Log past session' : 'Edit session';
}
