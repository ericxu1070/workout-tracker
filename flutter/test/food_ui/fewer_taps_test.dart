import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart' show Offset, Size, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/classifier.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/food_ui/meal_sheet.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import 'usual_fixtures.dart';

/// A photo save that waits for [gate], as on a slow phone.
final class _SlowWriter implements MealPhotoWriter {
  final gate = Completer<void>();

  @override
  Future<void> write(File source, File out, Stamp at) async {
    await gate.future;
    source.copySync(out.path);
  }
}

final _lunchAt = at(today, 12, 35);
final _name = FoodLog.name(_lunchAt);

Future<Recorder> _open(
  WidgetTester tester,
  Kit kit, {
  FoodLog? slow,
  Future<List<Prediction>> Function(File)? guess,
  List<Event>? seed,
  Size size = const Size(360, 1600),
}) async {
  surface(tester, size.width, size.height);
  kit.clock = _lunchAt;
  final r = Recorder(() => kit.clock, seed ?? usualSeed);
  await tester.pumpWidget(
    app(
      Live(r, (_) {
        final s = kit.screen(r);
        return FoodScreen(
          state: s.state,
          now: s.now,
          apply: s.apply,
          food: slow ?? s.food,
          photos: s.photos,
          guesses: guess ?? s.guesses,
          pickTime: s.pickTime,
          lookup: s.lookup,
          water: s.water,
          lens: s.lens,
          learn: s.learn,
          forget: s.forget,
          photoTime: s.photoTime,
        );
      }),
    ),
  );
  await tester.pumpAndSettle();
  return r;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _onSheet(String s) =>
    find.descendant(of: find.byType(MealSheet), matching: find.text(s));

Future<void> _shoot(WidgetTester tester, [int n = 1]) async {
  await _tap(tester, find.text('Take photo'));
  for (var i = 0; i < n; i++) {
    await _tap(tester, find.text('Take photo'));
  }
  await _tap(tester, find.text('Done'));
}

void main() {
  testWidgets('one camera photo: Done opens its sheet, already saved, and a '
      'usual food logs and closes it', (tester) async {
    final kit = Kit().withCamera();
    final log = await _open(tester, kit);
    await _shoot(tester);
    expect(kit.food.meals().single.at, _lunchAt);
    expect(log.lines(), isEmpty);
    await _tap(tester, _onSheet('Chicken salad'));
    expect(find.byType(MealSheet), findsNothing);
    expect(log.state.foodEstimates[_name]!.confirmed, isTrue);
    expect(kit.learned, [(_name, 'Chicken salad')]);
    expect(find.text('Logged Chicken salad'), findsOneWidget);

    await _tap(tester, find.bySemanticsLabel('Undo'));
    expect(log.state.foodEstimates[_name]!.confirmed, isFalse);
    expect(kit.forgotten, [_name]);
    expect(kit.food.meals(), hasLength(1), reason: 'the photo stays');
  });

  testWidgets('one chosen photo opens its sheet after Save meal', (
    tester,
  ) async {
    final kit = Kit();
    kit.photos.picks.add([kit.photo(0x6aa84f, _lunchAt)]);
    await _open(tester, kit);
    await _tap(tester, find.bySemanticsLabel('Choose photo'));
    await _tap(tester, find.text('Save meal'));
    expect(_onSheet('Chicken salad'), findsOneWidget);
  });

  testWidgets('two camera photos open no sheet', (tester) async {
    final kit = Kit().withCamera();
    await _open(tester, kit);
    await _shoot(tester, 2);
    expect(kit.food.meals(), hasLength(2));
    expect(find.byType(MealSheet), findsNothing);
  });

  testWidgets('closing the sheet keeps the photo', (tester) async {
    final kit = Kit().withCamera();
    final log = await _open(tester, kit);
    await _shoot(tester);
    await tester.tapAt(const Offset(180, 4));
    await tester.pumpAndSettle();
    expect(find.byType(MealSheet), findsNothing);
    expect(kit.food.meals(), hasLength(1));
    expect(log.lines(), isEmpty);
  });

  testWidgets('a slow save opens the sheet when done, but not over what the '
      'user went on to', (tester) async {
    for (final moved in [false, true]) {
      final kit = Kit().withCamera();
      final writer = _SlowWriter();
      final slow = FoodLog(DirShelf(Directory('${kit.dir.path}/f')), writer);
      await _open(tester, kit, slow: slow);
      await _shoot(tester);
      expect(find.byType(MealSheet), findsNothing);
      if (moved) await _tap(tester, find.bySemanticsLabel('Day before'));
      writer.gate.complete();
      await tester.pumpAndSettle();
      expect(slow.meals(), hasLength(1));
      expect(find.byType(MealSheet), moved ? findsNothing : findsOneWidget);
      await tester.pumpWidget(app(const SizedBox()));
    }
  });

  testWidgets('a double tap on a usual food logs it once', (tester) async {
    final kit = usualKit();
    final log = await _open(tester, kit);
    await _tap(tester, find.text('Meal').last);
    final row = tester.getCenter(_onSheet('Chicken salad'));
    await tester.tapAt(row);
    await tester.tapAt(row);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(row);
    await tester.pumpAndSettle();
    expect(log.lines(), hasLength(1));
  });

  testWidgets('a pick the log did not take keeps the sheet open', (
    tester,
  ) async {
    final kit = usualKit();
    final log = await _open(tester, kit);
    await _tap(tester, find.text('Meal').last);
    log.dropping = true;
    await _tap(tester, _onSheet('Chicken salad'));
    expect(find.byType(MealSheet), findsOneWidget);
    expect(kit.learned, isEmpty);
    log.dropping = false;
    await _tap(tester, _onSheet('Chicken salad'));
    expect(find.byType(MealSheet), findsNothing);
  });

  testWidgets('Undo of a changed food brings back the one before', (
    tester,
  ) async {
    final kit = usualKit();
    final log = await _open(tester, kit);
    await _tap(tester, find.text('Meal').last);
    await _tap(tester, _onSheet('Granola'));
    await _tap(tester, find.text('Granola'));
    await _tap(tester, _onSheet('Chicken salad'));
    await _tap(tester, find.bySemanticsLabel('Undo'));
    final e = log.state.foodEstimates[_name]!;
    expect((e.label, e.confirmed), ('Granola', true));
  });

  testWidgets('a screen reader reads the sheet, not the page behind it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final page = find.semantics.byLabel('Day before');
    await _open(tester, Kit().withCamera());
    expect(page, findsOne);
    await _shoot(tester);
    expect(page, findsNothing);
    expect(find.semantics.byLabel('Your usual'), findsOne);
    await _tap(tester, _onSheet('Chicken salad'));
    expect(page, findsOne);
    handle.dispose();
  });

  testWidgets('Undo after the meal was deleted writes nothing', (tester) async {
    final kit = usualKit();
    final log = await _open(tester, kit);
    await _tap(tester, find.text('Meal').last);
    await _tap(tester, _onSheet('Granola'));
    await _tap(tester, find.text('Granola'));
    await _tap(tester, _onSheet('Chicken salad'));
    await _tap(tester, find.text('Chicken salad').last);
    await _tap(tester, find.bySemanticsLabel('Delete meal'));
    await tester.pump(const Duration(milliseconds: 500));
    await _tap(tester, find.text('Delete meal'));
    final before = log.lines().length;
    await _tap(tester, find.bySemanticsLabel('Undo'));
    expect(log.lines(), hasLength(before));
    expect(log.state.foodEstimates[_name]!.confirmed, isFalse);
  });

  testWidgets('a guess still running as the sheet opens and closes does no '
      'harm', (tester) async {
    final kit = Kit().withCamera();
    final late = Completer<List<Prediction>>();
    final log = await _open(tester, kit, guess: (_) => late.future);
    await _shoot(tester);
    await _tap(tester, _onSheet('Chicken salad'));
    late.complete(guesses);
    await tester.pumpAndSettle();
    expect(find.byType(MealSheet), findsNothing);
    expect(log.lines(), hasLength(1));
  });

  testWidgets('a pick in a meal of two photos keeps its sheet open', (
    tester,
  ) async {
    final kit = Kit()
      ..meal(_lunchAt, 0x6aa84f)
      ..meal(_lunchAt, 0xe69138, 2);
    await _open(tester, kit);
    await _tap(tester, find.text('Meal').last);
    await _tap(tester, _onSheet('Granola'));
    expect(find.byType(MealSheet), findsOneWidget);
    expect(_onSheet('Confirmed estimate'), findsOneWidget);
  });

  testWidgets('late guesses move no food, and none logs under a finger aimed '
      'before they came', (tester) async {
    for (final size in const [
      Size(411, 914),
      Size(393, 852),
      Size(360, 780),
      Size(320, 640),
    ]) {
      for (final seed in [usualSeed, <Event>[]]) {
        final late = Completer<List<Prediction>>();
        final log = await _open(
          tester,
          Kit().withCamera(),
          guess: (_) => late.future,
          seed: seed,
          size: size,
        );
        await _shoot(tester);
        final custom = _onSheet('Custom estimate');
        await tester.ensureVisible(custom);
        await tester.pumpAndSettle(pickHold);
        final usual = _onSheet('Chicken salad');
        final before = seed.isEmpty ? null : tester.getTopLeft(usual);
        final aimed = tester.getCenter(custom);
        late.complete(guesses);
        await tester.pump();
        await tester.pump();
        if (before != null) {
          expect(tester.getTopLeft(usual), before, reason: '$size');
        }
        await tester.tapAt(aimed);
        await tester.pumpAndSettle();
        expect(log.lines(), isEmpty, reason: '$size');
        await tester.pumpWidget(app(const SizedBox()));
      }
    }
  });

  testWidgets('a second tap after a pick does not reach the page', (
    tester,
  ) async {
    final kit = usualKit();
    final log = await _open(tester, kit);
    await _tap(tester, find.text('Meal').last);
    await tester.pump(pickHold);
    await tester.tap(_onSheet('Granola'));
    final again = find.text('Again');
    for (var ms = 50; ms < 500; ms += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(again, warnIfMissed: false);
      expect(log.lines(), hasLength(1), reason: '$ms ms after the pick');
    }
    await tester.pumpAndSettle();
    expect(find.byType(MealSheet), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(again);
    await tester.pumpAndSettle();
    expect(log.lines(), hasLength(2));
  });

  testWidgets('a tap while the sheet still rises logs nothing', (tester) async {
    final kit = usualKit();
    final log = await _open(tester, kit);
    await tester.tap(find.text('Meal').last);
    await tester.pump();
    for (var ms = 0; ms < 300; ms += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(_onSheet('Chicken salad'), warnIfMissed: false);
    }
    await tester.pumpAndSettle();
    expect(log.lines(), isEmpty);
    expect(find.byType(MealSheet), findsOneWidget);
  });

  testWidgets('two slow saves open only the newer photo', (tester) async {
    final kit = Kit().withCamera();
    final writer = _SlowWriter();
    final slow = FoodLog(DirShelf(Directory('${kit.dir.path}/f')), writer);
    await _open(tester, kit, slow: slow);
    await _shoot(tester);
    kit.clock = at(today, 12, 50);
    await _shoot(tester);
    writer.gate.complete();
    await tester.pumpAndSettle();
    expect(slow.meals(), hasLength(2));
    final sheet = tester.widget<MealSheet>(find.byType(MealSheet));
    expect(sheet.meal.at, kit.clock);
  });
}
