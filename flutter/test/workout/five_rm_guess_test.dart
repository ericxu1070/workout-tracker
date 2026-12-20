import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';

import 'harness.dart';

void main() {
  test('the 5RM offered comes from a set of 5 reps or more, else the last '
      '5RM', () {
    final h = Host(AppState());
    h.seed(Commands.setup({Lift.bench: 200}, 'gzclp'));
    final bench = h.state.exercise(
      h.state.program.days
          .expand((d) => d.slots)
          .firstWhere((s) => s.ex == 'bench' && s.tier == Tier.t1),
    );
    expect(Commands.fiveRmGuess(h.state, bench), 200);
    h.seed(Commands.quickLog(h.state, 'Bench press', 1, 1, 300, h.clock));
    expect(Commands.fiveRmGuess(h.state, bench), 200);
    h.seed(Commands.quickLog(h.state, 'Bench press', 1, 5, 180, h.clock));
    expect(Commands.fiveRmGuess(h.state, bench), 180);
  });
}
