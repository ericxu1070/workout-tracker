import 'events.dart';

typedef _SetId = (String session, String exercise, String tier, int setIndex);

List<Entry> withoutDeleted(List<Entry> entries) {
  final ended = <String, int>{
    for (final e in entries)
      if (e.event case SessionEnd end) end.sessionId: e.seq,
  };
  final late = <_SetId>{};
  for (final e in entries) {
    if (e.event case SetCleared c) {
      final end = ended[c.sessionId];
      if (end != null && e.seq > end) {
        late.add((c.sessionId, c.exercise, c.tier, c.setIndex));
      }
    }
  }
  if (late.isEmpty) return entries;
  final alive = <_SetId, bool>{};
  for (final e in entries) {
    switch (e.event) {
      case SetLogged s:
        alive[(s.sessionId, s.exercise, s.tier, s.setIndex)] = true;
      case SetCleared c:
        alive[(c.sessionId, c.exercise, c.tier, c.setIndex)] = false;
      default:
    }
  }
  final kept = {
    for (final a in alive.entries)
      if (a.value && !late.contains(a.key)) (a.key.$1, a.key.$2, a.key.$3),
  };
  final gone = {for (final l in late) (l.$1, l.$2, l.$3)}.difference(kept);
  return [
    for (final e in entries)
      if (switch (e.event) {
        SetLogged s => !late.contains((
          s.sessionId,
          s.exercise,
          s.tier,
          s.setIndex,
        )),
        ProgressionEvent p =>
          p.sessionId == null ||
              !gone.contains((p.sessionId!, p.exercise, p.tier)),
        _ => true,
      })
        e,
  ];
}
