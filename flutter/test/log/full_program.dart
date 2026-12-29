import 'package:repsilon/account/backup.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/store.dart' show javaUtf8;
import 'package:repsilon/log/time.dart';

/// The bytes of the longest log line that can save [p].
int lineSize(Program p) => javaUtf8(
  LogCodec.encode(
    Entry(999999999, Stamp(Day(2000, 1, 1), 0, 3600), p.toDefine()),
  ),
).length;

/// Seven days without calves whose log line is [over] bytes longer than the
/// backup takes; at 0 it just fits. Only [moves], when given, are in it.
Program fullProgram({
  int over = 0,
  String? from,
  bool Function(String id)? moves,
}) {
  final ids = [
    for (final m in Catalog.all)
      if (!m.id.contains('calf') && (moves?.call(m.id) ?? true)) m.id,
  ];
  final days = List.generate(7, (_) => <Slot>[]);
  Program made(List<int> titles) => Program('full', 'Full', [
    for (var d = 0; d < 7; d++)
      ProgramDay('d$d', 'x' * titles[d], [...days[d]]),
  ], from ?? 'ppl');
  final titles = List.filled(7, 1);
  int room() => Backup.maxLine + over - lineSize(made(titles));
  for (var i = 0; room() > 120; i++) {
    days[i % 7].add(Slot(ids[i ~/ 7], Tier.custom, const Wave(3, [8, 8, 8])));
  }
  for (var d = 0; d < 7; d++) {
    titles[d] = (titles[d] + room()).clamp(1, 30);
  }
  assert(room() == 0);
  return made(titles);
}
