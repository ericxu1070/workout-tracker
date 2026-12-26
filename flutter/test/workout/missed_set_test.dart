import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/plates.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:repsilon/workout/session.dart';

import 'harness.dart';

void main() {
  /// A workout with [reps] done on the squat's first sets, at 190.
  Host squats(List<int> reps) {
    final h = gzclp();
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.state.sessionExercises().first;
    for (final (i, r) in reps.indexed) {
      h.seed(
        Commands.logSet(h.state, ex, i + 1, r, 190, h.clock, h.restTargets),
      );
    }
    return h;
  }

  String weight(WidgetTester t, int set) =>
      shownNumber(t, 'Squat set $set weight');
  final offer = find.text('Go lighter from here?', findRichText: true);

  testWidgets('a missed set offers one step less, and one tap gives it to the '
      'sets left without a write or a change to the program', (t) async {
    final h = squats([3, 2]);
    await open(t, h);
    final writes = h.batches.length;
    expect(offer, findsOneWidget);
    expect([for (var i = 1; i <= 5; i++) weight(t, i)], List.filled(5, '190'));
    final lower = 190 - h.state.step('squat');
    await tapText(t, 'Use $lower lb');
    await t.pumpAndSettle();
    expect(offer, findsNothing);
    expect(
      [for (var i = 1; i <= 5; i++) weight(t, i)],
      ['190', '190', '$lower', '$lower', '$lower'],
    );
    expect(h.batches.length, writes);
    expect(h.state.sessionExercises().first.weight, 190);
    await tapWrite(t, 'Log Squat set 3');
    expect(weight(t, 4), '$lower');
    expect(offer, findsNothing);
    await close(t);
  });

  testWidgets('ignored, it changes nothing', (t) async {
    final h = squats([2]);
    await open(t, h);
    expect(offer, findsOneWidget);
    await tapWrite(t, 'Log Squat set 2');
    await t.pumpAndSettle();
    expect(weight(t, 3), '190');
    await close(t);
  });

  testWidgets('no offer after a set that met its target, or with no set left', (
    t,
  ) async {
    for (final reps in [
      <int>[],
      [3],
      [2, 3],
      [3, 3, 3, 3, 1],
    ]) {
      await open(t, squats(reps));
      expect(offer, findsNothing, reason: '$reps');
      await close(t);
    }
  });

  testWidgets('clearing the missed set takes the lower weight back', (t) async {
    final h = squats([3, 2]);
    await open(t, h);
    final lower = 190 - h.state.step('squat');
    await tapText(t, 'Use $lower lb');
    await t.pumpAndSettle();
    await tapWrite(t, 'Clear Squat set 2');
    await tapWrite(t, 'Log Squat set 2');
    await t.pumpAndSettle();
    expect(weight(t, 3), '190');
    await close(t);
  });

  testWidgets('no offer while the next set has a weight of its own', (t) async {
    final h = squats([1]);
    await open(t, h);
    expect(offer, findsOneWidget);
    await turn(t, 'Squat set 2 weight', -2);
    await t.pumpAndSettle();
    expect(weight(t, 2), isNot('190'));
    expect(offer, findsNothing);
    await close(t);
  });

  testWidgets('no offer while a set before the missed one is open', (t) async {
    final h = squats([]);
    final ex = h.state.sessionExercises().first;
    h.seed(Commands.logSet(h.state, ex, 3, 1, 190, h.clock, h.restTargets));
    await open(t, h);
    expect(offer, findsNothing);
    await close(t);
  });

  testWidgets('a barbell lift is offered only a weight its plates make', (
    t,
  ) async {
    final h = squats([1]);
    h.prefs.plates = Plates(pairs: {...Plates.defaults, 2.5: 0});
    final step = h.state.step('squat');
    expect(h.prefs.plates.perSide(190 - step), isNull);
    final offered = lighterWeight(
      h.state,
      h.state.sessionExercises().first,
      const {},
      h.prefs.plates,
    )!;
    expect(offered, lessThan(190 - step));
    expect(h.prefs.plates.perSide(offered), isNotNull);
    await open(t, h);
    expect(find.text('Use $offered lb', findRichText: true), findsOneWidget);
    await close(t);
  });

  test('after "How was that set?" a barbell lift gets a weight its plates '
      'make, and any other lift one step', () {
    final h = squats([]);
    final plates = Plates(pairs: {...Plates.defaults, 2.5: 0});
    final day = h.state.sessionExercises();
    int next(Exercise ex, int w, Effort e) =>
        effortWeight(h.state, ex, w, e, plates);
    final (squat, pulldown) = (day.first, day.last);
    expect([squat, pulldown].map((x) => h.state.builtins.barbell(x.id)), [
      true,
      false,
    ]);
    expect(
      [
        for (final w in [180, 190, 200]) plates.perSide(w),
      ],
      [null, null, null],
    );
    expect(
      [for (final e in Effort.values) next(squat, 190, e)],
      [195, 190, 175],
    );
    expect(next(squat, 45, Effort.hard), 45);
    expect(next(pulldown, 100, Effort.hard), 100 - h.state.step(pulldown.id));
  });

  testWidgets('clearing a second missed set goes back to the weight taken '
      'after the first', (t) async {
    final h = squats([1]);
    await open(t, h);
    final lower = 190 - h.state.step('squat');
    final lowest = lower - h.state.step('squat');
    await tapText(t, 'Use $lower lb');
    await t.pumpAndSettle();
    final ex = h.state.sessionExercises().first;
    h.write(Commands.logSet(h.state, ex, 2, 1, lower, h.clock, h.restTargets));
    await t.pumpAndSettle();
    await tapText(t, 'Use $lowest lb');
    await t.pumpAndSettle();
    expect(weight(t, 3), '$lowest');
    await tapWrite(t, 'Clear Squat set 2');
    await t.pumpAndSettle();
    expect([weight(t, 2), weight(t, 3)], ['$lower', '$lower']);
    await close(t);
  });

  /// Logs set 2 with [reps] in an open workout.
  Future<void> second(WidgetTester t, int reps, double height) async {
    final h = squats([3]);
    await open(t, h, height: height);
    final ex = h.state.sessionExercises().first;
    h.write(Commands.logSet(h.state, ex, 2, reps, 190, h.clock, h.restTargets));
    await t.pumpAndSettle();
    expect(offer, reps < 3 ? findsOneWidget : findsNothing);
  }

  testWidgets('the offer changes no row of the list', (t) async {
    Future<List<double>> tops(int reps) async {
      await second(t, reps, 1000);
      final rows = [
        for (final e in find.byType(SetRow).evaluate())
          t.getTopLeft(find.byWidget(e.widget)).dy,
      ];
      await close(t);
      return rows;
    }

    expect(await tops(1), await tops(3));
  });

  testWidgets(
    'where the offer would cover the next set, the page moves to it',
    (t) async {
      await second(t, 1, 780);
      final next = find.byWidgetPredicate((w) => w is SetRow && w.current);
      expect(t.getRect(next).bottom, lessThan(t.getRect(offer).top));
      expect(t.getRect(next).top, greaterThan(0));
      await close(t);
    },
  );

  testWidgets('a screen reader hears the offer, and a weight turned away and '
      'back shows it again', (t) async {
    final h = squats([1]);
    await open(t, h);
    expect(
      t.getSemantics(offer),
      isSemantics(label: 'Go lighter from here?', isLiveRegion: true),
    );
    await turn(t, 'Squat set 2 weight', -2);
    expect(offer, findsNothing);
    await turn(t, 'Squat set 2 weight', 2);
    await t.pumpAndSettle();
    expect(weight(t, 2), '190');
    expect(offer, findsOneWidget);
    final lower = 190 - h.state.step('squat');
    await tapText(t, 'Use $lower lb');
    await t.pumpAndSettle();
    expect(weight(t, 2), '$lower');
    await close(t);
  });
}
