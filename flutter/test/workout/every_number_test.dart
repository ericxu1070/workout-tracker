import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/food_ui/meal_sheet.dart';
import 'package:repsilon/home/home_log.dart';
import 'package:repsilon/home/train_at_home.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/settings_ui/setup_screen.dart';
import 'package:repsilon/strength_ui/strength_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/workout/pickers.dart';

import '../home/harness.dart' show HomeCoach;
import 'harness.dart';

/// Pumps [child] at the top of a phone-sized page, rebuilt by its setState.
Future<void> put(
  WidgetTester tester,
  Host h,
  Widget Function(BuildContext context, StateSetter set) child,
) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(720, 1560);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    page(h, (_) => Center(child: StatefulBuilder(builder: child))),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

String shown(WidgetTester tester, String label) =>
    tester.widget<NumberField>(field(label)).value;

void main() {
  testWidgets('a 5RM turns from 135 in fives, and types to the pound', (
    tester,
  ) async {
    final h = gzclp();
    final values = <Lift, String>{};
    await put(
      tester,
      h,
      (_, set) => FiveRmRows(
        values: values,
        state: h.state,
        onChanged: (l, v) => set(() => values[l] = v),
      ),
    );
    final squat = '${Lift.squat.label} 5-rep max';
    await turn(tester, squat, 1);
    expect(values, {Lift.squat: '135'});
    await turn(tester, squat, 3);
    expect(values, {Lift.squat: '150'});
    await type(tester, squat, '152');
    expect(values, {Lift.squat: '152'});
  });

  testWidgets('a birth year saves once, as it stops turning', (tester) async {
    final h = gzclp();
    final saved = <int?>[];
    await put(
      tester,
      h,
      (_, set) => BirthYear(
        birthYear: saved.lastOrNull,
        min: 1940,
        max: 2017,
        onBirthYear: (y) => set(() => saved.add(y)),
      ),
    );
    await turn(tester, 'Birth year', 1);
    expect(saved, isEmpty, reason: 'a swipe scrolls the page');
    await turn(tester, 'Birth year', 1, hold: true);
    expect(saved, [2000]);
    await turn(tester, 'Birth year', -4, hold: true);
    expect(saved, [2000, 1996]);
  });

  testWidgets('a typed birth year is saved with the field still open', (
    tester,
  ) async {
    final saved = <int?>[1985];
    await put(
      tester,
      gzclp(),
      (_, set) => BirthYear(
        birthYear: saved.last,
        min: 1940,
        max: 2017,
        onBirthYear: (y) => set(() => saved.add(y)),
      ),
    );
    await tester.tap(field('Birth year'));
    await tester.pump(const Duration(milliseconds: 400));
    await type(tester, 'Birth year', '197');
    expect(saved, [1985]);
    await type(tester, 'Birth year', '1971');
    expect(saved, [1985, 1971]);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    await tester.pump();
    expect(saved, [1985, 1971]);
    expect(shown(tester, 'Birth year'), '1971');
  });

  testWidgets('a typed birth year out of range says so and is not saved', (
    tester,
  ) async {
    final h = gzclp();
    final saved = <int?>[];
    await put(
      tester,
      h,
      (_, _) => BirthYear(
        birthYear: 1990,
        min: 1940,
        max: 2017,
        onBirthYear: saved.add,
      ),
    );
    await tester.tap(field('Birth year'));
    await tester.pump(const Duration(milliseconds: 400));
    await type(tester, 'Birth year', '2024');
    expect(find.text('Enter a year from 1940 to 2017.'), findsOneWidget);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    await tester.pump();
    expect(shown(tester, 'Birth year'), '1990');
    expect(saved, isEmpty);
  });

  testWidgets('a calorie bound turns by 25 and stops at 0', (tester) async {
    var kcal = 50;
    await put(
      tester,
      gzclp(),
      (_, set) => KcalRow(
        'Low',
        kcal,
        first: true,
        onSet: (v) => set(() => kcal = v),
        onDone: () {},
      ),
    );
    await turn(tester, 'Low kcal', 3);
    expect(kcal, 125);
    await turn(tester, 'Low kcal', -9);
    expect(kcal, 0);
  });

  testWidgets('Quick log saves the sets, reps and weight turned', (
    tester,
  ) async {
    final h = gzclp();
    final logs = <(int, int, int?, int?)>[];
    await put(
      tester,
      h,
      (_, _) => QuickLogSheet(
        state: h.state,
        now: h.clock,
        exercise: 'squat',
        onClose: () {},
        onLog: (_, sets, reps, weight, right) =>
            logs.add((sets, reps, weight, right)),
      ),
    );
    final labels = [
      for (final f in tester.widgetList<NumberField>(find.byType(NumberField)))
        f.label,
    ];
    expect(labels, hasLength(3));
    expect([for (final l in labels) shown(tester, l)], ['1', '10', '']);
    await turn(tester, labels[0], 1);
    await turn(tester, labels[1], -1);
    expect(shown(tester, labels[1]), '9');
    await turn(tester, labels[1], 3);
    await turn(tester, labels[2], 2);
    await guard(tester);
    await tester.tap(find.textContaining(RegExp(r'^Log \d')).last);
    await tester.pump();
    expect(logs, [(2, 12, 10, null)]);
    await close(tester);
  });

  testWidgets('Train at home turns from the gray suggestion', (tester) async {
    final h = gzclp();
    final move = trainAtHome(h.state.builtins, const [], h.clock).firstWhere(
      (m) => !h.state.builtins.hold(m.id) && !h.state.builtins.oneSided(m.id),
    );
    final logs = <(int, int, int?)>[];
    await put(
      tester,
      h,
      (_, _) => HomeLog(
        state: h.state,
        move: move,
        coach: HomeCoach.new,
        running: true,
        onLog: (sets, reps, right) => logs.add((sets, reps, right)),
      ),
    );
    await turn(tester, 'Reps', 2);
    await guard(tester);
    await tester.tap(find.textContaining(RegExp(r'^Log \d')));
    await tester.pump();
    expect(logs, [(move.sets, move.reps + 2, null)]);
    await close(tester);
  });

  testWidgets('a top set logs the weight and reps turned', (tester) async {
    final h = gzclp()..seed(Commands.startTop(gzclp().state, monday));
    await open(tester, h);
    final weight = int.parse(
      tester.widget<NumberField>(field('Squat top set weight')).placeholder,
    );
    final reps = int.parse(
      tester.widget<NumberField>(field('Squat top set reps')).placeholder,
    );
    await turn(tester, 'Squat top set weight', 2);
    await turn(tester, 'Squat top set reps', -1);
    expect(h.batches, isEmpty);
    await tapWrite(tester, 'Log Squat top set');
    final set = h.state.active!.sets.values.single.event;
    final step = h.state.step('squat').gcd(5);
    expect((set.weight, set.actualReps), (weight + 2 * step, reps - 1));
    await close(tester);
  });
}
