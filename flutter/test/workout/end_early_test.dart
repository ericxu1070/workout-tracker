import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/demo/play_log.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart' show Exercise;
import 'package:repsilon/log/commands.dart';

import '../demo/play_data_test.dart' show playNow;
import 'harness.dart';

/// The play data's next workout started, its T1 bench at 10×1+.
(Host, Exercise) _benchAtSingles() {
  final h = Host(AppModel.memory(playNow, playLog(playNow)).state, playNow);
  h.seed(Commands.start(h.state, playNow));
  final bench = h.state.sessionExercises().firstWhere(
    (e) => e.id == 'bench' && e.tier == Tier.t1,
  );
  expect(bench.scheme.label, '10x1+');
  return (h, bench);
}

void _log(Host h, Exercise ex, int i, int reps) => h.seed(
  Commands.logSet(h.state, ex, i, reps, ex.weight!, h.clock, h.restTargets),
);

Future<void> _end(WidgetTester tester) async {
  await tapText(tester, 'End workout');
  await guard(tester);
  await tapText(tester, 'End workout', last: true);
  await guard(tester);
}

void main() {
  testWidgets('ending with sets not logged fails no stage: no 5RM asked, no '
      'reset, the lift keeps its weight and stage', (tester) async {
    final (h, bench) = _benchAtSingles();
    _log(h, bench, 1, 1);
    final before = h.state.gz[bench.key];
    await open(tester, h, height: 800);
    await _end(tester);
    expect(find.textContaining('New 5RM', findRichText: true), findsNothing);
    expect(h.state.active, isNull);
    expect(h.state.gz[bench.key], before);
    expect(
      h.batches.last.where((l) => l.contains('"exercise":"bench"')),
      isEmpty,
    );
    await close(tester);
  });

  testWidgets('a missed 10×1+ asks for a 5RM read off sets of 5 or more, '
      'never the singles', (tester) async {
    final (h, bench) = _benchAtSingles();
    for (var i = 1; i <= 10; i++) {
      _log(h, bench, i, i == 10 ? 0 : 1);
    }
    expect(bench.weight, 225);
    await open(tester, h, height: 800);
    await _end(tester);
    expect(
      find.text('New 5RM for bench press', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('170', findRichText: true), findsOneWidget);
    await close(tester);
  });
}
