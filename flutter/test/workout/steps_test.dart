import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/workout/format.dart';

import 'harness.dart';

String _value(WidgetTester tester, String label) =>
    tester.widget<NumberField>(field(label)).value;

bool _live(WidgetTester tester, String label) =>
    tester.widget<NumberField>(field(label)).live;

void main() {
  testWidgets('a drag turns the current set\'s weight and reps at once, and '
      'any other set\'s only after a hold', (tester) async {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    await open(tester, h);
    final t1 = [
      for (final ex in h.state.sessionExercises()) h.prefs.plates.prescribe(ex),
    ].firstWhere((e) => e.tier == Tier.t1);
    final name = '${t1.name} set 1';
    final next = '${t1.name} set 2';
    expect(_live(tester, '$name weight'), isTrue);
    await turn(tester, '$next weight', 2);
    expect(shownNumber(tester, '$next weight'), '${t1.weight}');
    await turn(tester, '$next weight', 2, hold: true);
    expect(shownNumber(tester, '$next weight'), '${t1.weight! + 10}');
    await turn(tester, '$next weight', -2, hold: true);
    await turn(tester, '$name weight', 2);
    await turn(tester, '$name weight', -1);
    await turn(tester, '$name reps', -1);
    expect(_value(tester, '$name weight'), '${t1.weight! + 5}');
    expect(_value(tester, '$name reps'), '${t1.scheme.reps - 1}');
    expect(shownNumber(tester, '$next weight'), '${t1.weight}');
    h.wait(60);
    await tapWrite(tester, 'Log $name');
    final set = h.state.active!.sets.values.single.event;
    expect((set.weight, set.count), (t1.weight! + 5, t1.scheme.reps - 1));
    expect(_live(tester, '$name weight'), isFalse);
    expect(_live(tester, '$next weight'), isTrue);
    await close(tester);
  });
}
