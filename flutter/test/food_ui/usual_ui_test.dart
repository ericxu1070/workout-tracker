import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/food_ui/meal_sheet.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/water/water_screen.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import 'usual_fixtures.dart';

Future<Recorder> _open(
  WidgetTester tester,
  Kit kit, {
  List<Event>? seed,
  int cupMl = 250,
  bool cupUsual = false,
  int hour = 15,
}) async {
  surface(tester, 360, 1600);
  kit.clock = at(today, hour, 7);
  final r = Recorder(() => kit.clock, seed ?? usualSeed);
  await tester.pumpWidget(app(food(kit, r, cupMl: cupMl, cupUsual: cupUsual)));
  await tester.pumpAndSettle();
  return r;
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  group('Your usual', () {
    testWidgets('a lunch photo offers the usual lunches first, and one tap '
        'logs last time\'s food and calories', (tester) async {
      final kit = usualKit();
      final log = await _open(tester, kit);
      await _tap(tester, 'Meal');
      expect(find.text('Your usual'), findsOneWidget);
      Finder onSheet(String s) =>
          find.descendant(of: find.byType(MealSheet), matching: find.text(s));
      expect(onSheet('Chicken salad'), findsOneWidget);
      expect(onSheet('450–620 kcal'), findsOneWidget);
      expect(find.text('Salmon and rice'), findsNothing);
      final usualY = tester.getTopLeft(find.text('Your usual')).dy;
      final topY = tester.getTopLeft(find.text('Top estimates')).dy;
      expect(usualY, lessThan(topY));
      await _tap(tester, 'Chicken salad');
      final name = FoodLog.name(usualLunch);
      expect(
        log.lines(),
        asLines([
          FoodEstimate(
            meal: name,
            label: 'Chicken salad',
            kcalLow: 450,
            kcalHigh: 620,
            confirmed: true,
          ),
        ], kit.clock),
      );
      expect(kit.learned, [(name, 'Chicken salad')]);
    });

    testWidgets('a breakfast photo lists the scanned yogurt at one number, '
        'and a guess the usual list holds is not shown twice', (tester) async {
      final kit = Kit()..meal(at(today, 9, 0), 0xc9b79c);
      final log = await _open(tester, kit);
      await _tap(tester, 'Meal');
      expect(find.text('Oatmeal'), findsOneWidget);
      expect(find.text('Logged 3 times · 300–420 kcal'), findsNothing);
      expect(find.text('Greek yogurt'), findsOneWidget);
      expect(find.text('225 kcal'), findsOneWidget);
      await _tap(tester, 'Greek yogurt');
      expect(
        log.lines(),
        asLines([
          FoodEstimate(
            meal: FoodLog.name(at(today, 9, 0)),
            label: 'Greek yogurt',
            kcalLow: 225,
            kcalHigh: 225,
            confirmed: true,
          ),
        ], kit.clock),
      );
      await _tap(tester, 'Save meal');
      expect(find.text('9:00 AM · 225 kcal'), findsOneWidget);
    });

    testWidgets('with no history there is no usual list', (tester) async {
      final kit = usualKit();
      await _open(tester, kit, seed: const []);
      await _tap(tester, 'Meal');
      expect(find.text('Your usual'), findsNothing);
      expect(find.text('Top estimates'), findsOneWidget);
    });
  });

  group('Again', () {
    testWidgets('the usual lunch logs once at one tap, with no photo, under '
        'Lunch, and Undo takes it back', (tester) async {
      final kit = Kit();
      final log = await _open(tester, kit);
      expect(find.text('Your usual lunch'), findsOneWidget);
      expect(find.text('Oatmeal'), findsNothing);
      final below = tester.getTopLeft(find.text('Packaged food'));
      await _tap(tester, 'Again');
      expect(tester.getTopLeft(find.text('Packaged food')), below);
      expect(find.text('Again').hitTestable(), findsNothing);
      expect(find.bySemanticsLabel('Log Chicken salad again'), findsNothing);
      expect(find.text('Lunch · 450–620 kcal'), findsOneWidget);
      expect(
        log.lines(),
        asLines([
          FoodEstimate(
            meal: FoodLog.scanName(kit.clock),
            label: 'Chicken salad',
            kcalLow: 450,
            kcalHigh: 620,
            confirmed: true,
          ),
        ], kit.clock),
      );
      await _tap(tester, 'Undo');
      expect(find.text('Again').hitTestable(), findsOneWidget);
      expect(find.text('Lunch · 450–620 kcal'), findsNothing);
      await _tap(tester, 'Again');
      final names = [
        for (final e in log.state.foodEstimates.values)
          if (e.confirmed && e.label == 'Chicken salad') e.meal,
      ];
      expect(names, hasLength(13));
      expect(names.last, FoodLog.scanName(kit.clock.plusSeconds(1)));
    });

    testWidgets('a usual scan keeps its barcode and servings under Packaged '
        'food; one already eaten shows a check; past days offer none', (
      tester,
    ) async {
      final kit = Kit();
      final log = await _open(tester, kit, hour: 10);
      expect(find.text('Your usual breakfast'), findsOneWidget);
      expect(find.text('Again').hitTestable(), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Logged\$')), findsOneWidget);
      await _tap(tester, 'Again');
      final e = log.state.foodEstimates[FoodLog.scanName(kit.clock)]!;
      expect((e.barcode, e.servings, e.kcalLow), (yogurt.barcode, 1.5, 225));
      expect(find.text('Again').hitTestable(), findsNothing);
      await tester.tap(find.bySemanticsLabel('Day before'));
      await tester.pumpAndSettle();
      expect(find.text('Your usual breakfast'), findsNothing);
    });
  });

  group('Your kcal', () {
    testWidgets('after five lunches, Custom estimate starts at their middle '
        'calories', (tester) async {
      await _open(tester, usualKit());
      await _tap(tester, 'Meal');
      await _tap(tester, 'Custom estimate');
      expect(find.text('450'), findsOneWidget);
      expect(find.text('620'), findsOneWidget);
    });

    testWidgets('before five, it starts at the first guess', (tester) async {
      await _open(
        tester,
        usualKit(),
        seed: [
          for (final e in usualSeed)
            if (e is! FoodEstimate || !e.meal.contains('T12')) e,
          for (var d = 1; d <= 4; d++)
            FoodEstimate(
              meal: FoodLog.name(at(today.minusDays(d), 12, 0)),
              label: 'Soup',
              kcalLow: 200,
              kcalHigh: 300,
              confirmed: true,
            ),
        ],
      );
      await _tap(tester, 'Meal');
      await _tap(tester, 'Custom estimate');
      expect(find.text('300'), findsOneWidget);
      expect(find.text('420'), findsOneWidget);
    });
  });

  group('a barcode scanned before', () {
    testWidgets('opens at once with last time\'s servings, label and '
        'calories while the lookup is out, then takes its answer and keeps '
        'the servings', (tester) async {
      final kit = usualKit();
      final answer = Completer<Lookup>();
      kit
        ..scans.add(ScanCode(yogurt.barcode))
        ..pending[yogurt.barcode] = answer.future;
      final log = await _open(tester, kit);
      await _tap(tester, 'Scan barcode');
      expect(find.text('Looking up barcode'), findsNothing);
      expect(find.text('Greek yogurt'), findsWidgets);
      expect(find.text('Your usual'), findsOneWidget);
      expect(find.text('1.5'), findsOneWidget);
      expect(find.text('Add 225 kcal'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^Increase servings')));
      await tester.pumpAndSettle();
      answer.complete(const Found(yogurt));
      await tester.pumpAndSettle();
      expect(find.text('150 kcal per 1 cup (170 g)'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      await _tap(tester, 'Add 300 kcal');
      expect(
        log.calls.single.single,
        isA<FoodEstimate>()
            .having((e) => e.kcalLow, 'kcal', 300)
            .having((e) => e.servings, 'servings', 2)
            .having((e) => e.barcode, 'barcode', yogurt.barcode),
      );
    });

    testWidgets('stays as remembered when the lookup is offline, and one '
        'scan is not yet usual', (tester) async {
      final kit = usualKit();
      kit
        ..scans.add(ScanCode(yogurt.barcode))
        ..answer = (_) => const Offline();
      await _open(
        tester,
        kit,
        seed: [
          FoodEstimate(
            meal: FoodLog.scanName(at(today.minusDays(1), 10, 0)),
            label: 'Greek yogurt',
            kcalLow: 75,
            kcalHigh: 75,
            confirmed: true,
            barcode: yogurt.barcode,
            brand: yogurt.brand,
            servings: 0.5,
          ),
        ],
      );
      await _tap(tester, 'Scan barcode');
      expect(find.text('No connection'), findsNothing);
      expect(find.text('0.5'), findsOneWidget);
      expect(find.text('Add 75 kcal'), findsOneWidget);
      expect(find.text('Your usual'), findsNothing);
    });

    testWidgets('a barcode never scanned still waits for its lookup', (
      tester,
    ) async {
      final kit = usualKit();
      kit
        ..scans.add(const ScanCode('0009999999999'))
        ..pending['0009999999999'] = Completer<Lookup>().future;
      await _open(tester, kit);
      await _tap(tester, 'Scan barcode');
      expect(find.text('Looking up barcode'), findsOneWidget);
    });
  });

  group('Your water', () {
    testWidgets('the learned cup reads Usually N ml until it is changed', (
      tester,
    ) async {
      await _open(tester, usualKit(), cupMl: 500, cupUsual: true);
      expect(find.text('+500 ml'), findsOneWidget);
      await tester.tap(find.text('Water intake'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(WaterScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(Tag),
          matching: find.text('Usually 500 ml'),
        ),
        findsOneWidget,
      );
      final slider = find.byType(CupSizeSlider);
      await tester.tapAt(tester.getBottomRight(slider) - const Offset(4, 8));
      await tester.pumpAndSettle();
      expect(find.textContaining('Usually'), findsNothing);
    });

    testWidgets('a cup set by hand shows no tag', (tester) async {
      await _open(tester, usualKit(), cupMl: 500);
      await tester.tap(find.text('Water intake'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.textContaining('Usually'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(CupSizeSlider),
          matching: find.text('500 ml'),
        ),
        findsOneWidget,
      );
    });
  });
}
