import 'app_state.dart';
import 'day_mix.dart';
import 'events.dart';
import 'kotlin.dart';
import 'muscles.dart';
import 'streak.dart';
import 'time.dart';
import 'week.dart';

String digest(List<String> lines, Day today) {
  final entries = [for (final l in lines) ?LogCodec.decode(l)];
  final head =
      'lines=${lines.length} decoded=${entries.length} '
      'undecodable=${lines.length - entries.length}\n';
  try {
    return head + _body(entries, today);
  } on Object {
    return '${head}threw\n';
  }
}

String _body(List<Entry> entries, Day today) {
  final s = AppState.fold(entries);
  final b = StringBuffer();
  void p(Object? x) => b.write('$x\n');
  final counts = <String, int>{};
  for (final e in entries) {
    counts[e.event.kind] = (counts[e.event.kind] ?? 0) + 1;
  }
  p('events=${_sortedMap(counts)}');
  p(
    'started=${s.started} program=${s.programId} '
    'nextDay=${s.nextDay.id}:${s.nextDay.title}',
  );
  p('fiveRm=${_sortedMap(s.fiveRm)}');
  p(
    'gz=${_sorted([for (final MapEntry(:key, :value) in s.gz.entries) '${key.$1}/${key.$2.constant}=$value'])}',
  );
  p('cycle=${_sortedMap(s.cycle)}');
  p(
    'custom=${_sorted([for (final MapEntry(:key, :value) in s.custom.entries) '(${key.$1}, ${key.$2})=$value'])}',
  );
  p('customPrograms=${_sorted(s.customPrograms.keys)}');
  p(
    'dayLists=${_sorted([for (final MapEntry(:key, :value) in s.dayLists.entries) '(${key.$1}, ${key.$2})=${_list(value)}'])}',
  );
  p('next=${_sortedMap(s.next)}');
  p('active=${s.active?.id} cardioActive=${s.cardioActive != null}');
  p(
    'sessions=${s.sessions.length} '
    'empty=${s.sessions.where((r) => r.sets.isEmpty).length} '
    'top=${s.sessions.where((r) => r.top).length} '
    'quick=${s.sessions.where((r) => r.quick).length}',
  );
  for (final r in s.sessions) {
    p(_record(r));
    for (final x in r.sets) {
      p(
        '    ${x.exercise}/${x.tier}#${x.setIndex} ${x.actualReps}x${x.weight}',
      );
    }
  }
  p(
    'bodyWeights=${_sorted([for (final w in s.bodyWeights.values) '${w.id}=${doubleToString(w.lb)}'])}',
  );
  p(
    'cardio=${_sorted([for (final c in s.cardio.values) '${c.id}:${c.activity}:${c.durationSec}'])}',
  );
  p(
    'stretches=${_sorted(s.stretches.keys)} '
    'customStretches=${_sorted(s.customStretches.keys)}',
  );
  p('water=${_sorted(s.water.keys)}');
  p('foodEstimates=${_sorted(s.foodEstimates.keys)}');
  p(
    'exerciseMeta=${_sorted(s.exerciseMeta.keys)} '
    'remappedFrom=${_sorted(s.remappedFrom)}',
  );
  final st = streak(s, const [], today);
  p('streak=${st.days} ended=${st.ended}');
  var m = mondayOf(s.firstDay() ?? today);
  while (!m.isAfter(today)) {
    final w = s.week(m);
    final days = w.days.keys.toList()..sort();
    p(
      'week $m workouts=${w.workouts} gym=${w.gymSec} '
      'cardio=${w.cardioSessions}/${w.cardioSec} '
      'stretches=${w.stretches}/${w.stretchSec} '
      'days=${_list(days)} lifts=${w.lifts.length}',
    );
    m = m.plusDays(7);
  }
  p('oneOffs=${s.oneOffs.length}');
  for (final r in sortedWith(
    s.oneOffs.values,
    (a, b) => a.id.compareTo(b.id),
  )) {
    p(_record(r));
    for (final x in r.sets) {
      p(
        '    ${x.exercise}/${x.tier}#${x.setIndex} ${x.stage} '
        '${x.actualReps}x${x.weight} added=${_double(x.addedLb)} '
        'bw=${_double(x.bodyweightLb)} sec=${x.seconds} '
        'left=${x.left} right=${x.right}',
      );
    }
  }
  p('records=${_list([for (final r in s.records) r.id])}');
  p(
    'muscles $today=${_sorted([for (final MapEntry(:key, :value) in s.muscleWork(today, today).entries) '${key.constant}=${value.sets}'])}',
  );
  p('days=${_list(dayMix(s.bouts()).keys.toList()..sort())}');
  return b.toString();
}

String _record(SessionRecord r) =>
    '  ${r.id} ${r.startedAt} ${r.program.id}/${r.day.id} ${r.title} '
    'dur=${r.durationSec} top=${r.top} quick=${r.quick}';

String _double(double? x) => x == null ? 'null' : doubleToString(x);

String _list(Iterable<Object?> xs) => '[${xs.join(', ')}]';

String _sorted(Iterable<String> xs) => _list(xs.toList()..sort());

String _sortedMap(Map<String, Object?> m) {
  final keys = m.keys.toList()..sort();
  return '{${[for (final k in keys) '$k=${m[k]}'].join(', ')}}';
}
