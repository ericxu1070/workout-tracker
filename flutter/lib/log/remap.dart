import 'app_state.dart';
import 'builtins.dart';
import 'events.dart';

List<Entry> remapped(List<Entry> entries, Builtins builtins) {
  final remaps = [
    for (final e in entries)
      if (e.event case ExerciseRemap r) (e.seq, r),
  ];
  if (remaps.isEmpty) return entries;
  final out = <Entry>[];
  for (final e in entries) {
    Entry? acc = e;
    for (final (seq, r) in remaps) {
      if (acc == null || acc.seq >= seq) continue;
      acc = _remap(acc, r, builtins);
    }
    if (acc != null) out.add(acc);
  }
  return out;
}

Entry? _remap(Entry entry, ExerciseRemap r, Builtins builtins) {
  String id(String x) => x == r.from ? r.to : x;
  final Event ev;
  switch (entry.event) {
    case ExerciseDefine e:
      if (e.exercise == r.from) return null;
      ev = e;
    case ExerciseMeta e:
      if (e.exercise == r.from) return null;
      ev = ExerciseMeta(
        exercise: e.exercise,
        bodyweightFactor: e.bodyweightFactor,
        parent: e.parent == null ? null : id(e.parent!),
        parentRatio: e.parentRatio,
      );
    case DayExercises e:
      ev = DayExercises(
        program: e.program,
        day: e.day,
        exercises: {for (final x in e.exercises) id(x)}.toList(),
      );
    case ProgramDefine e:
      ev = ProgramDefine(
        program: e.program,
        name: e.name,
        from: e.from,
        days: [
          for (final d in e.days)
            SplitDay(day: d.day, title: d.title, exercises: _distinct(d, id)),
        ],
      );
    case ProgressionEvent e:
      ev = e.withExercise(id(e.exercise));
    case ExerciseSwap e:
      final sub = e.substitute == null ? null : id(e.substitute!);
      ev = ExerciseSwap(
        sessionId: e.sessionId,
        exercise: id(e.exercise),
        tier: e.tier,
        substitute: sub != id(e.exercise) ? sub : null,
      );
    case SetCleared e:
      ev = SetCleared(
        sessionId: e.sessionId,
        exercise: id(e.exercise),
        tier: e.tier,
        setIndex: e.setIndex,
      );
    case SetLogged e:
      ev = _remapSet(e, r);
    case OneOff e:
      ev = e.exercise == r.from
          ? _remapSet(e.asSet(builtins), r).asOneOff()
          : e;
    case final e:
      ev = e;
  }
  return entry.withEvent(ev);
}

List<SplitSlot> _distinct(SplitDay d, String Function(String) id) {
  final seen = <String>{};
  return [
    for (final s in d.exercises)
      if (seen.add(id(s.exercise)))
        SplitSlot(exercise: id(s.exercise), sets: s.sets, reps: s.reps),
  ];
}

SetLogged _remapSet(SetLogged s, ExerciseRemap r) {
  if (s.exercise != r.from) return s;
  if (r.bodyweight && s.addedLb == null && s.bodyweightLb == null) {
    return s.copyWith(
      exercise: r.to,
      weight: 0,
      addedLb: 0.0,
      bodyweightLb: s.weight > 0 ? s.weight.toDouble() : null,
    );
  }
  return s.copyWith(exercise: r.to);
}
