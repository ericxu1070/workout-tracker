import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/open_food_facts.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/food_ui/food_camera.dart';
import 'package:repsilon/food_ui/meal_sheet.dart';
import 'package:repsilon/food_ui/scan_sheet.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/water/water_screen.dart';

import '../stretch_ui/harness.dart' show app, surface;
import 'fixtures.dart';
import '../number_input.dart';

Future<Recorder> open(
  WidgetTester tester,
  Kit kit, {
  List<Event>? seed,
  Recorder? log,
  double scale = 1,
  bool noticeSeen = true,
  Future<LocalTime?> Function(LocalTime)? pickTime,
}) async {
  surface(tester, 360, 1600);
  final r = log ?? Recorder(() => now, seed ?? foodSeed);
  await tester.pumpWidget(
    app(
      food(kit, r, noticeSeen: noticeSeen, pickTime: pickTime),
      scale: scale,
    ),
  );
  await tester.pumpAndSettle();
  return r;
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> wait410(WidgetTester tester) => tester.runAsync(
  () => Future<void>.delayed(const Duration(milliseconds: 410)),
);

Stamp onDay(Day d) => Stamp(d, now.secondOfDay, now.offset);

List<String> mealFiles(Kit kit) => [
  for (final m in kit.food.meals())
    for (final f in m.photos) f.uri.pathSegments.last,
];

void main() {
  testWidgets('food.screen: the day, water, packaged food and meals', (
    tester,
  ) async {
    await open(tester, Kit().seeded());
    for (final t in [
      'Food',
      'Today',
      'Water',
      'Packaged food',
      'Breakfast · 300–420 kcal',
      'Lunch · 450–620 kcal',
      'Take photo',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.bySemanticsLabel('Choose photo'), findsOneWidget);
    final after = tester.widget<MiniStep>(
      find.byWidgetPredicate((w) => w is MiniStep && w.label == 'Day after'),
    );
    expect(after.enabled, isFalse);
  });

  testWidgets('food.meal-rows: confirmed foods, time, photos and calories', (
    tester,
  ) async {
    await open(tester, Kit().seeded());
    expect(find.text('Oatmeal'), findsOneWidget);
    expect(find.text('8:12 AM · 300–420 kcal'), findsOneWidget);
    expect(find.text('Chicken salad'), findsOneWidget);
    expect(find.text('12:40 PM · 2 photos · 450–620 kcal'), findsOneWidget);
  });

  testWidgets('food.meal-rows: no food confirmed reads Meal, time below', (
    tester,
  ) async {
    final kit = Kit()
      ..meal(oatmeal, 0xc9b79c)
      ..meal(lunch, 0x6aa84f)
      ..meal(lunch, 0x6aa84f, 2);
    await open(tester, kit, seed: const []);
    expect(find.text('Meal'), findsNWidgets(2));
    expect(find.text('8:12 AM'), findsOneWidget);
    expect(find.text('12:40 PM · 2 photos'), findsOneWidget);
    final title = tester.getTopLeft(find.text('Meal').first);
    final time = tester.getTopLeft(find.text('8:12 AM'));
    expect(time.dx, title.dx);
    expect(time.dy, greaterThan(title.dy));
    expect(find.text('Lunch'), findsOneWidget);
  });

  testWidgets('food.meals-empty and the day stepper', (tester) async {
    await open(tester, Kit(), seed: const []);
    expect(find.text('No meals yet today'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('No meals yet today'),
        matching: find.byType(GroupHeader),
      ),
      findsOneWidget,
      reason: 'it sits on the section labels\' inset, as one of them',
    );
    final p = RepsilonTheme.of(tester.element(find.byType(FoodScreen)));
    final ring = tester.widget<CustomPaint>(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is RingPainter,
      ),
    );
    expect(
      (ring.painter! as RingPainter).track,
      withAlpha(p.accent, 0.25),
      reason: 'the ring shows its whole track, so it reads as progress',
    );
    await tester.tap(find.bySemanticsLabel('Day before'));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('No meals logged'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Day after'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('a past day shows its own meals, water and scans', (
    tester,
  ) async {
    await open(tester, Kit().seeded());
    await tester.tap(find.bySemanticsLabel('Day before'));
    await tester.pumpAndSettle();
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('7:05 PM'), findsOneWidget);
    expect(find.text('400 / 2,500 ml'), findsOneWidget);
    expect(find.text('Greek yogurt'), findsNothing);
  });

  group('food.water-row', () {
    testWidgets('the pill logs one cup on the day, with Undo', (tester) async {
      final kit = Kit();
      final log = await open(tester, kit);
      expect(find.text('1,080 / 2,500 ml'), findsOneWidget);
      final before = log.state;
      await tester.tap(find.text('+250 ml'));
      await tester.tap(find.text('+250 ml'));
      await tester.pumpAndSettle();
      expect(log.calls, hasLength(1));
      expect(
        log.lines(),
        asLines(WaterLog.logWater(before, 250, onDay(today)), now),
      );
      expect(find.text('1,330 / 2,500 ml'), findsOneWidget);
      expect(find.text('Logged 250 ml'), findsOneWidget);
      expect(find.byType(WaterScreen), findsNothing);
      final id = (log.calls.single.single as WaterLogged).id;
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(log.lines().last, asLines(WaterLog.clearWater(id), now).single);
      expect(find.text('1,080 / 2,500 ml'), findsOneWidget);
    });

    testWidgets('the pill is its own button, named for what it logs', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final log = await open(tester, Kit());
      final pill = find.bySemanticsLabel(RegExp('^Log 250 ml of water'));
      expect(pill, findsOneWidget);
      expect(
        tester.getSemantics(pill),
        matchesSemantics(
          label: 'Log 250 ml of water\n+250 ml',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          hasEnabledState: true,
          isEnabled: true,
        ),
      );
      await tester.tap(pill);
      await tester.pumpAndSettle();
      expect(log.calls, hasLength(1));
      semantics.dispose();
    });

    testWidgets('the Undo bar leaves after 8 s', (tester) async {
      await open(tester, Kit());
      await tester.tap(find.text('+250 ml'));
      await tester.pumpAndSettle();
      expect(find.text('Logged 250 ml'), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      expect(find.text('Logged 250 ml'), findsNothing);
    });

    testWidgets('shell.undo-bar: Take photo and Choose photo sit above the '
        'bar and take taps while it shows, at 320 dp and 200% text', (
      tester,
    ) async {
      final kit = Kit();
      kit.photos.picks.add([kit.photo(0x6aa84f, at(today, 13, 20))]);
      surface(tester, 320, 640);
      await tester.pumpWidget(
        app(food(kit, Recorder(() => now, foodSeed)), width: 320, scale: 2),
      );
      await tester.pumpAndSettle();
      await tapText(tester, '+250 ml');
      expect(find.text('Logged 250 ml'), findsOneWidget);
      final bar = tester.getRect(
        find
            .descendant(
              of: find.byType(UndoBar),
              matching: find.byType(PhysicalShape),
            )
            .first,
      );
      for (final b in ['Take photo', 'Choose photo']) {
        final button = b == 'Take photo'
            ? find
                  .ancestor(of: find.text(b), matching: find.byType(Pressable))
                  .first
            : find.bySemanticsLabel(b);
        expect(tester.getRect(button).overlaps(bar), isFalse, reason: b);
        expect(button.hitTestable(), findsOneWidget, reason: b);
      }
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      expect(find.text('Add meal'), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('a dropped write shows no Undo', (tester) async {
      final log = Recorder(() => now, foodSeed)..dropping = true;
      await open(tester, Kit(), log: log);
      await tester.tap(find.text('+250 ml'));
      await tester.pumpAndSettle();
      expect(find.text('Logged 250 ml'), findsNothing);
    });

    testWidgets('a past day logs on that day', (tester) async {
      final log = await open(tester, Kit());
      final before = log.state;
      await tester.tap(find.bySemanticsLabel('Day before'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+250 ml'));
      await tester.pumpAndSettle();
      expect(
        log.lines(),
        asLines(WaterLog.logWater(before, 250, onDay(today.minusDays(1))), now),
      );
    });

    testWidgets('above 130% text the pill goes under the labels', (
      tester,
    ) async {
      await open(tester, Kit(), scale: 1.4);
      final pill = tester.getTopLeft(find.text('+250 ml'));
      final label = tester.getTopLeft(find.text('Water intake'));
      expect(pill.dy, greaterThan(label.dy));
    });

    testWidgets('water.screen: the row opens the tracker; Back returns', (
      tester,
    ) async {
      await open(tester, Kit());
      final row = find.bySemanticsLabel(RegExp('^Water intake'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(WaterScreen), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(WaterScreen), findsNothing);
      expect(find.text('Food'), findsOneWidget);
    });
  });

  group('food.packaged and food.scanned-sheet', () {
    testWidgets('a scanned food shows and opens its sheet', (tester) async {
      await open(tester, Kit());
      expect(find.text('10:15 AM · Hillside Dairy · 150 kcal'), findsOneWidget);
      await tapText(tester, 'Greek yogurt');
      for (final t in [
        'Hillside Dairy · Open Food Facts',
        'Calories',
        '150 kcal',
        'Servings',
        '1',
        'Time',
        '10:15 AM',
        'Barcode',
        '0001234567890',
        'Done',
      ]) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      expect(find.bySemanticsLabel('Remove food'), findsOneWidget);
      await tapText(tester, 'Done');
      expect(find.text('Calories'), findsNothing);
    });

    testWidgets('Remove food asks, then unconfirms it once', (tester) async {
      final log = await open(tester, Kit());
      await tapText(tester, 'Greek yogurt');
      await tester.tap(find.bySemanticsLabel('Remove food'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Remove this food?'), findsOneWidget);
      expect(find.text("It comes off this day's food."), findsOneWidget);
      await tapText(tester, 'Cancel');
      expect(find.text('Calories'), findsOneWidget);
      expect(log.calls, isEmpty);
      await tester.tap(find.bySemanticsLabel('Remove food'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      final remove = find.text('Remove food').last;
      await tester.tap(remove);
      await tester.tap(remove, warnIfMissed: false);
      await tester.pumpAndSettle();
      final yogurtEst = foodSeed.whereType<FoodEstimate>().last;
      expect(log.lines(), asLines([unconfirmed(yogurtEst)], now));
      expect(find.text('Greek yogurt'), findsNothing);
    });
  });

  group('food.scan', () {
    testWidgets('notice: asked once, then the scanner opens', (tester) async {
      final kit = Kit();
      await open(tester, kit, noticeSeen: false);
      await tapText(tester, 'Scan barcode');
      expect(find.text('Before you scan'), findsOneWidget);
      expect(
        find.text(
          'To find the product, the app sends its barcode, and nothing else, '
          'to Open Food Facts.',
        ),
        findsOneWidget,
      );
      expect(kit.scanned, 0);
      await tapText(tester, 'Cancel');
      expect(kit.noticeSeen, 0);
      await tapText(tester, 'Scan barcode');
      await tapText(tester, 'Scan barcode');
      expect(kit.noticeSeen, 1);
      expect(kit.scanned, 1);
      await tapText(tester, 'Scan barcode');
      expect(kit.scanned, 2);
      expect(find.text('Before you scan'), findsNothing);
    });

    testWidgets('looking, found, servings and Add N kcal once', (tester) async {
      final kit = Kit();
      final answer = Completer<Lookup>();
      kit
        ..scans.add(const ScanCode('0001234567890'))
        ..pending['0001234567890'] = answer.future;
      final log = await open(
        tester,
        kit,
        seed: [
          for (final e in foodSeed)
            if (e is! FoodEstimate || e.barcode == null) e,
        ],
      );
      final before = log.state;
      await tapText(tester, 'Scan barcode');
      expect(find.text('Looking up barcode'), findsOneWidget);
      expect(
        find.text('Asking Open Food Facts about 0001234567890.'),
        findsOneWidget,
      );
      answer.complete(const Found(yogurt));
      await tester.pumpAndSettle();
      expect(find.text('Hillside Dairy · Open Food Facts'), findsOneWidget);
      expect(find.text('150 kcal per 1 cup (170 g)'), findsOneWidget);
      expect(find.text(' serving'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^Increase servings')));
      await tester.pumpAndSettle();
      expect(find.text('1.5'), findsOneWidget);
      expect(find.text(' servings'), findsOneWidget);
      await tester.tap(find.text('Add 225 kcal'));
      await tester.tap(find.text('Add 225 kcal'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(log.calls, hasLength(1));
      expect(
        log.lines(),
        asLines([
          FoodEstimate(
            meal: FoodLog.scanName(now),
            label: 'Greek yogurt',
            kcalLow: 225,
            kcalHigh: 225,
            confirmed: true,
            barcode: '0001234567890',
            brand: 'Hillside Dairy',
            servings: 1.5,
          ),
        ], now),
      );
      expect(
        log.calls.single.single,
        isA<FoodEstimate>().having(
          (e) => e.meal,
          'meal',
          scannedEstimate(before, yogurt, 1.5, now).meal,
        ),
      );
      expect(find.text('Add 225 kcal'), findsNothing);
    });

    testWidgets('a scan on a past day logs on that day', (tester) async {
      final kit = Kit()
        ..scans.add(const ScanCode('42'))
        ..answer = (_) =>
            const Found(Product('42', 'Bar', null, 200, '1 serving'));
      final log = await open(tester, kit);
      await tester.tap(find.bySemanticsLabel('Day before'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Scan barcode');
      expect(find.text('200 kcal per serving'), findsOneWidget);
      expect(find.text('Open Food Facts'), findsOneWidget);
      await tapText(tester, 'Add 200 kcal');
      expect(
        (log.calls.single.single as FoodEstimate).meal,
        FoodLog.scanName(onDay(today.minusDays(1))),
      );
    });

    testWidgets('a lookup after its sheet closed is dropped', (tester) async {
      final kit = Kit();
      final answer = Completer<Lookup>();
      kit
        ..scans.add(const ScanCode('77'))
        ..pending['77'] = answer.future;
      final log = await open(tester, kit);
      await tapText(tester, 'Scan barcode');
      await tapText(tester, 'Cancel');
      answer.complete(const Found(yogurt));
      await tester.pumpAndSettle();
      expect(find.text('Add 150 kcal'), findsNothing);
      expect(log.calls, isEmpty);
    });

    testWidgets('a cancelled scan opens nothing', (tester) async {
      final kit = Kit();
      await open(tester, kit);
      await tapText(tester, 'Scan barcode');
      expect(kit.scanned, 1);
      expect(find.text('Looking up barcode'), findsNothing);
    });

    testWidgets('food.scan.problems: each says why, with two ways on', (
      tester,
    ) async {
      final kit = Kit();
      await open(tester, kit);
      final cases = <(ScanResult, Lookup?, String, String)>[
        (
          const ScanCannotStart(),
          null,
          'Scanner unavailable',
          'The scanner could not start on this phone, so take a photo of the '
              'food instead.',
        ),
        (
          const ScanCode('1'),
          const NotFound(),
          'Product not found',
          'Open Food Facts does not know this barcode, so take a photo of the '
              'food instead.',
        ),
        (
          const ScanCode('2'),
          const NoCalories(),
          'No calories listed',
          'Open Food Facts has this product but not its calories, so take a '
              'photo of the food instead.',
        ),
        (
          const ScanCode('3'),
          const Offline(),
          'No connection',
          'The barcode could not be looked up offline, so scan it again once '
              'you are online.',
        ),
        (
          const ScanCode('4'),
          const Failed(),
          'Lookup failed',
          'Open Food Facts did not answer, so scan it again in a moment.',
        ),
      ];
      for (final (result, lookup, title, message) in cases) {
        kit
          ..scans.add(result)
          ..answer = (_) => lookup ?? const Failed();
        await tapText(tester, 'Scan barcode');
        expect(find.text(title), findsOneWidget);
        expect(find.text(message), findsOneWidget);
        expect(find.text('Scan again'), findsOneWidget);
        await tester.tapAt(const Offset(180, 20));
        await tester.pumpAndSettle();
      }
      kit.scans
        ..add(const ScanCannotStart())
        ..add(const ScanCannotStart());
      await tapText(tester, 'Scan barcode');
      await tapText(tester, 'Scan again');
      expect(kit.scanned, 7);
      await tapText(tester, 'Take photo');
      expect(kit.photos.opened, 1);
    });

    testWidgets('a lookup that throws reads as Lookup failed', (tester) async {
      final kit = Kit()
        ..scans.add(const ScanCode('9'))
        ..answer = (_) => throw const SocketException('down');
      await open(tester, kit);
      await tapText(tester, 'Scan barcode');
      expect(find.text('Lookup failed'), findsOneWidget);
    });
  });

  group('food.add-meal', () {
    testWidgets('three picked photos save as three meals at their own times', (
      tester,
    ) async {
      final kit = Kit();
      final a = kit.photo(0x6aa84f, at(today, 13, 20));
      final b = kit.photo(0xe69138, at(today, 8, 5));
      final c = kit.photo(0xcc4125, at(today, 13, 5));
      kit.photos.picks.add([a, b, c]);
      await open(tester, kit, seed: const []);
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      expect(find.text('Add 3 meals'), findsOneWidget);
      expect(find.byType(MealPhoto), findsNWidgets(3));
      for (final t in ['1:20 PM', '8:05 AM', '1:05 PM']) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      await tapText(tester, 'Save 3 meals');
      expect(mealFiles(kit), [
        FoodLog.name(at(today, 8, 5)),
        FoodLog.name(at(today, 13, 5)),
        FoodLog.name(at(today, 13, 20)),
      ]);
      expect([a, b, c].any((f) => f.existsSync()), isFalse);
      expect(kit.food.meals(), hasLength(3));
      expect(find.text('Breakfast'), findsOneWidget);
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.byType(MealPhoto), findsNWidgets(3));
    });

    testWidgets('a tap selects a photo, and its day and time change alone', (
      tester,
    ) async {
      final kit = Kit();
      kit.photos.picks.add([
        kit.photo(0x6aa84f, at(today, 8, 0)),
        kit.photo(0xe69138),
      ]);
      await open(
        tester,
        kit,
        seed: const [],
        pickTime: (t) async => (hour: 19, minute: 15),
      );
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This photo does not say when it was taken. Set when you ate it.',
        ),
        findsOneWidget,
        reason: 'the photo without a time is selected first, with its note',
      );
      await tester.tap(find.bySemanticsLabel(RegExp('^Meal 1 of 2')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This photo does not say when it was taken. Set when you ate it.',
        ),
        findsNothing,
      );
      await tester.tap(find.bySemanticsLabel('Day before').last);
      await tester.pumpAndSettle();
      await tapText(tester, '8:00 AM');
      await tapText(tester, 'Save 2 meals');
      expect(mealFiles(kit), [
        FoodLog.name(at(today.minusDays(1), 19, 15)),
        FoodLog.name(now),
      ]);
    });

    testWidgets('a meal snapped at 01:30 lands on the day before, as Dinner', (
      tester,
    ) async {
      final kit = Kit();
      final late = at(today, 1, 30);
      kit.photos.picks.add([kit.photo(0x6aa84f, late)]);
      await open(tester, kit, seed: const []);
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Save meal');
      expect(mealFiles(kit), [FoodLog.name(late)]);
      await tapText(tester, 'Save meal');
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Dinner'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Day after'));
      await tester.pumpAndSettle();
      expect(find.text('No meals yet today'), findsOneWidget);
    });

    testWidgets('a photo without a time says so and starts at now', (
      tester,
    ) async {
      final kit = Kit();
      kit.photos.picks.add([kit.photo(0x6aa84f)]);
      await open(tester, kit, seed: const []);
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This photo does not say when it was taken. Set when you ate it.',
        ),
        findsOneWidget,
      );
      expect(find.text('3:07 PM'), findsOneWidget);
    });

    testWidgets('day, time picker, Add another photo and a future time', (
      tester,
    ) async {
      final kit = Kit();
      final shot = kit.photo(0x6aa84f);
      final more = kit.photo(0xe69138);
      kit.photos.shots.addAll([shot, more]);
      LocalTime? asked;
      await open(
        tester,
        kit,
        seed: const [],
        pickTime: (t) async {
          asked = t;
          return (hour: 18, minute: 30);
        },
      );
      await tapText(tester, 'Take photo');
      expect(find.text('Add meal'), findsOneWidget);
      expect(kit.photos.opened, 1, reason: 'the system camera takes one');
      expect(find.text('Today'), findsWidgets);
      await tapText(tester, 'Add another photo');
      expect(kit.photos.opened, 2);
      expect(find.text('Add 2 meals'), findsOneWidget);
      expect(find.byType(MealPhoto), findsNWidgets(2));
      await tapText(tester, '3:07 PM');
      expect(asked, (hour: 15, minute: 7));
      expect(find.text('6:30 PM'), findsNWidgets(2));
      expect(find.text('Choose an earlier time'), findsOneWidget);
      await tapText(tester, 'Choose an earlier time');
      expect(mealFiles(kit), isEmpty);
      await tester.tap(find.bySemanticsLabel('Day before').last);
      await tester.pumpAndSettle();
      expect(find.text('Yesterday'), findsWidgets);
      await tapText(tester, 'Save 2 meals');
      expect(mealFiles(kit), [
        FoodLog.name(at(today.minusDays(1), 18, 30)),
        FoodLog.name(now),
      ]);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.text('3:07 PM'), findsOneWidget);
    });

    testWidgets('a meal saved for today brings the tab back to today', (
      tester,
    ) async {
      final kit = Kit();
      kit.photos.picks.add([kit.photo(0x6aa84f, at(today, 9, 0))]);
      await open(tester, kit, seed: const []);
      await tester.tap(find.bySemanticsLabel('Day before'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Save meal');
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Breakfast'), findsOneWidget);
    });

    testWidgets('closing the sheet drops its photos; a second Save is one', (
      tester,
    ) async {
      final kit = Kit();
      final dropped = kit.photo(0x6aa84f, at(today, 9, 0));
      kit.photos.picks
        ..add([dropped])
        ..add([kit.photo(0x6aa84f, at(today, 9, 0))]);
      await open(tester, kit, seed: const []);
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(dropped.existsSync(), isFalse);
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save meal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save meal'));
      await tester.tap(find.text('Save meal'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(mealFiles(kit), [FoodLog.name(at(today, 9, 0))]);
    });
  });

  group('food.camera', () {
    Future<void> shoot(WidgetTester tester, Kit kit, int n) async {
      for (var i = 0; i < n; i++) {
        await tapText(tester, 'Take photo');
        kit.clock = kit.clock.plusSeconds(60);
      }
    }

    Future<Recorder> openCamera(WidgetTester tester, Kit kit) async {
      final log = await open(tester, kit, seed: const []);
      await tapText(tester, 'Take photo');
      expect(find.byType(FoodCamera), findsOneWidget);
      return log;
    }

    testWidgets('three shots, then Done, are three meals under Lunch', (
      tester,
    ) async {
      final kit = Kit().withCamera();
      await openCamera(tester, kit);
      await shoot(tester, kit, 3);
      expect(find.byType(FoodCamera), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^3 photos taken')), findsOneWidget);
      expect(kit.camera!.opened, 1, reason: 'one camera session for all');
      expect(kit.photos.opened, 0, reason: 'the system camera stays shut');
      await tapText(tester, 'Done');
      expect(find.byType(FoodCamera), findsNothing);
      expect(mealFiles(kit), [
        FoodLog.name(now),
        FoodLog.name(now.plusSeconds(60)),
        FoodLog.name(now.plusSeconds(120)),
      ]);
      expect(kit.food.meals(), hasLength(3));
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.text('Meal'), findsNWidgets(3));
      expect(kit.camera!.closed, greaterThan(0));
    });

    testWidgets('a photo removed from the row is deleted and not saved', (
      tester,
    ) async {
      final kit = Kit().withCamera();
      await openCamera(tester, kit);
      await shoot(tester, kit, 3);
      await tester.tap(find.bySemanticsLabel('Remove photo 2'));
      await tester.pumpAndSettle();
      expect(kit.camera!.shots[1].existsSync(), isFalse);
      expect(find.bySemanticsLabel(RegExp('^2 photos taken')), findsOneWidget);
      await tapText(tester, 'Done');
      expect(mealFiles(kit), [
        FoodLog.name(now),
        FoodLog.name(now.plusSeconds(120)),
      ]);
    });

    testWidgets('Back with photos asks first; Discard deletes them', (
      tester,
    ) async {
      final kit = Kit().withCamera();
      await openCamera(tester, kit);
      await shoot(tester, kit, 2);
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Keep these 2 photos?'), findsOneWidget);
      expect(find.byType(FoodCamera), findsOneWidget);
      await tapText(tester, 'Discard');
      expect(find.byType(FoodCamera), findsNothing);
      expect(mealFiles(kit), isEmpty);
      expect(kit.camera!.shots.any((f) => f.existsSync()), isFalse);
      expect(find.text('No meals yet today'), findsOneWidget);
    });

    testWidgets('Back with a photo asks first; Keep saves it', (tester) async {
      final kit = Kit().withCamera();
      await openCamera(tester, kit);
      await shoot(tester, kit, 1);
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Keep this photo?'), findsOneWidget);
      await tapText(tester, 'Keep photo');
      expect(find.byType(FoodCamera), findsNothing);
      expect(mealFiles(kit), [FoodLog.name(now)]);
    });

    testWidgets('the phone\'s Back asks too, and again closes the question', (
      tester,
    ) async {
      final kit = Kit().withCamera();
      surface(tester, 360, 1600);
      final log = Recorder(() => now, const []);
      await tester.pumpWidget(
        app(
          Navigator(
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => food(kit, log),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapText(tester, 'Take photo');
      await shoot(tester, kit, 2);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).last);
      await nav.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Keep these 2 photos?'), findsOneWidget);
      await nav.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Keep these 2 photos?'), findsNothing);
      expect(find.byType(FoodCamera), findsOneWidget);
      expect(mealFiles(kit), isEmpty);
      await nav.maybePop();
      await tester.pumpAndSettle();
      await tapText(tester, 'Keep 2 photos');
      expect(mealFiles(kit), hasLength(2));
    });

    testWidgets('Back with no photos leaves at once', (tester) async {
      final kit = Kit().withCamera();
      await openCamera(tester, kit);
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(FoodCamera), findsNothing);
      expect(find.textContaining('Keep'), findsNothing);
      expect(kit.camera!.closed, greaterThan(0));
    });

    testWidgets('a camera that cannot start says so and shoots nothing', (
      tester,
    ) async {
      final kit = Kit().withCamera();
      kit.camera!.fail = true;
      await openCamera(tester, kit);
      expect(
        find.textContaining('The camera could not start.'),
        findsOneWidget,
      );
      await tapText(tester, 'Take photo');
      expect(kit.camera!.shots, isEmpty);
    });

    testWidgets('the scan sheet\'s Take photo opens the camera', (
      tester,
    ) async {
      final kit = Kit().withCamera();
      kit.scans.add(const ScanCannotStart());
      await open(tester, kit, seed: const []);
      await tapText(tester, 'Scan barcode');
      await tapText(tester, 'Take photo');
      expect(find.byType(FoodCamera), findsOneWidget);
    });
  });

  group('food.error', () {
    testWidgets('no camera app', (tester) async {
      final kit = Kit();
      kit.photos.fail = StateError('none');
      await open(tester, kit);
      await tapText(tester, 'Take photo');
      expect(find.text('No camera app found.'), findsOneWidget);
    });

    testWidgets('a picked photo that cannot be read', (tester) async {
      final kit = Kit();
      kit.photos.fail = const FileSystemException('Could not open the photo');
      await open(tester, kit);
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      expect(
        find.text('Photo not added: Could not open the photo'),
        findsOneWidget,
      );
    });

    testWidgets('a meal that cannot be saved', (tester) async {
      final kit = Kit(failWrites: true);
      kit.photos.picks.add([kit.photo(0x6aa84f, at(today, 9, 0))]);
      await open(tester, kit, seed: const []);
      await tester.tap(find.bySemanticsLabel('Choose photo'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Save meal');
      expect(find.text('Meal not saved: Disk full'), findsOneWidget);
      expect(mealFiles(kit), isEmpty);
    });
  });

  group('food.meal-sheet and food.estimates', () {
    testWidgets('one photo: Top estimates, a tap confirms and teaches', (
      tester,
    ) async {
      final kit = Kit()..meal(at(today, 7, 30), 0xc9b79c);
      final log = await open(tester, kit, seed: const []);
      await tapText(tester, '7:30 AM');
      expect(find.text('Today, 7:30 AM'), findsOneWidget);
      expect(find.text('Top estimates'), findsOneWidget);
      expect(find.text('Logged 3 times · 300–420 kcal'), findsOneWidget);
      expect(find.text('350–520 kcal'), findsOneWidget);
      expect(find.text('Custom estimate'), findsOneWidget);
      expect(find.text('Remove photo'), findsNothing);
      expect(find.text('Photo 1 of 1'), findsNothing);
      await tapText(tester, 'Granola');
      final name = FoodLog.name(at(today, 7, 30));
      expect(
        log.lines(),
        asLines([
          FoodEstimate(
            meal: name,
            label: 'Granola',
            kcalLow: 350,
            kcalHigh: 520,
            confirmed: true,
          ),
        ], now),
      );
      expect(kit.learned, [(name, 'Granola')]);
      expect(find.text('Granola'), findsOneWidget);
      expect(find.text('7:30 AM · 350–520 kcal'), findsOneWidget);
      await tapText(tester, 'Granola');
      expect(find.text('Confirmed estimate'), findsOneWidget);
      expect(find.text('Other suggestions'), findsOneWidget);
      expect(find.text('Custom estimate'), findsNothing);
    });

    testWidgets('several photos page, each with its own estimates', (
      tester,
    ) async {
      await open(tester, Kit().seeded());
      await tapText(tester, 'Chicken salad');
      expect(find.text('2 photos · 450–620 kcal'), findsOneWidget);
      expect(find.text('Photo 1 of 2'), findsOneWidget);
      expect(
        find.text('Take photo'),
        findsOneWidget,
        reason: 'only the page adds photos, each as its own meal',
      );
      expect(find.text('Confirmed estimate'), findsOneWidget);
      expect(find.text('Remove photo'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Next photo'));
      await tester.pumpAndSettle();
      expect(find.text('Photo 2 of 2'), findsOneWidget);
      expect(find.text('Top estimates'), findsOneWidget);
      expect(find.text('Confirmed estimate'), findsNothing);
      await tester.fling(
        find.descendant(
          of: find.byType(PhotoEstimates),
          matching: find.byType(MealPhoto),
        ),
        const Offset(300, 0),
        800,
      );
      await tester.pumpAndSettle();
      expect(find.text('Photo 1 of 2'), findsOneWidget);
    });

    testWidgets('a slow drag moves the photos under the finger, and letting '
        'go past half settles on the next', (tester) async {
      await open(tester, Kit().seeded());
      await tapText(tester, 'Chicken salad');
      final photo = find.descendant(
        of: find.byType(PhotoEstimates),
        matching: find.byType(MealPhoto),
      );
      final start = tester.getTopLeft(photo).dx;
      final g = await tester.startGesture(tester.getCenter(photo));
      final width = tester.getSize(photo).width;
      for (var i = 0; i < 30; i++) {
        await g.moveBy(Offset(-width * 0.6 / 30, 0));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(photo, findsNWidgets(2));
      expect(
        tester.getTopLeft(photo.first).dx,
        closeTo(start - width * 0.6, kTouchSlop + width * 0.6 / 30),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await g.up();
      await tester.pumpAndSettle();
      expect(photo, findsOneWidget);
      expect(tester.getTopLeft(photo).dx, start);
      expect(find.text('Photo 2 of 2'), findsOneWidget);
      expect(find.text('Top estimates'), findsOneWidget);
    });

    testWidgets('a slow drag short of half springs back to the same photo', (
      tester,
    ) async {
      await open(tester, Kit().seeded());
      await tapText(tester, 'Chicken salad');
      final photo = find.descendant(
        of: find.byType(PhotoEstimates),
        matching: find.byType(MealPhoto),
      );
      final g = await tester.startGesture(tester.getCenter(photo));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(-8, 0));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 200));
      await g.up();
      await tester.pumpAndSettle();
      expect(find.text('Photo 1 of 2'), findsOneWidget);
      expect(find.text('Confirmed estimate'), findsOneWidget);
    });
  });

  group('food.estimate-edit', () {
    testWidgets('Custom estimate starts from the first guess and saves', (
      tester,
    ) async {
      final kit = Kit()..meal(at(today, 7, 30), 0xc9b79c);
      final log = await open(tester, kit, seed: const []);
      await tapText(tester, '7:30 AM');
      await tapText(tester, 'Custom estimate');
      expect(find.text('Edit estimate'), findsOneWidget);
      expect(find.bySemanticsLabel('Delete meal'), findsNothing);
      expect(find.text('300'), findsOneWidget);
      expect(find.text('420'), findsOneWidget);
      await turnNumber(tester, 'Low kcal', 1);
      await tester.pumpAndSettle();
      await typeNumber(tester, 'High kcal', '9x99');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).first, '  ');
      await tester.pumpAndSettle();
      await tapText(tester, 'Save');
      expect(
        log.lines(),
        asLines([
          FoodEstimate(
            meal: FoodLog.name(at(today, 7, 30)),
            label: 'Meal',
            kcalLow: 325,
            kcalHigh: 999,
            confirmed: true,
          ),
        ], now),
      );
      expect(find.bySemanticsLabel('Delete meal'), findsOneWidget);
    });

    testWidgets('High stays above Low; Cancel writes nothing', (tester) async {
      final kit = Kit()..meal(at(today, 7, 30), 0xc9b79c);
      final log = await open(tester, kit, seed: const []);
      await tapText(tester, '7:30 AM');
      await tapText(tester, 'Custom estimate');
      for (var i = 0; i < 6; i++) {
        await turnNumber(tester, 'High kcal', -1);
        await tester.pumpAndSettle();
      }
      expect(find.text('301'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await turnNumber(tester, 'Low kcal', 1);
        await tester.pumpAndSettle();
      }
      expect(find.text('350'), findsOneWidget);
      expect(find.text('351'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Cancel'));
      await tester.pumpAndSettle();
      expect(log.calls, isEmpty);
      expect(find.text('Custom estimate'), findsOneWidget);
    });

    testWidgets('Edit on a confirmed estimate; closing keeps a change', (
      tester,
    ) async {
      final kit = Kit().seeded();
      final log = await open(tester, kit);
      await tapText(tester, 'Oatmeal');
      await tapText(tester, 'Edit');
      expect(find.text('Oatmeal'), findsWidgets);
      await turnNumber(tester, 'High kcal', 1);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(
        log.lines(),
        asLines([
          FoodEstimate(
            meal: FoodLog.name(oatmeal),
            label: 'Oatmeal',
            kcalLow: 300,
            kcalHigh: 425,
            confirmed: true,
          ),
        ], now),
      );
    });

    testWidgets('closing with an unchanged edit writes nothing', (
      tester,
    ) async {
      final kit = Kit().seeded();
      final log = await open(tester, kit);
      await tapText(tester, 'Oatmeal');
      await tapText(tester, 'Edit');
      await tester.tapAt(const Offset(180, 20));
      await tester.pumpAndSettle();
      expect(log.calls, isEmpty);
    });
  });

  group('food.delete-meal', () {
    testWidgets('Delete meal asks, then deletes photos and estimates once', (
      tester,
    ) async {
      final kit = Kit().seeded();
      final log = await open(tester, kit);
      await tapText(tester, 'Chicken salad');
      await tester.tap(find.bySemanticsLabel('Delete meal'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Delete this meal?'), findsOneWidget);
      expect(
        find.text(
          'Its 2 photos are deleted from this phone and cannot be recovered.',
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Cancel');
      expect(find.text('Photo 1 of 2'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Delete meal'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      final delete = find.text('Delete meal').last;
      await tester.tap(delete);
      await tester.tap(delete, warnIfMissed: false);
      await tester.pumpAndSettle();
      final lunchEst = foodSeed.whereType<FoodEstimate>().toList()[1];
      expect(log.lines(), asLines([unconfirmed(lunchEst)], now));
      expect(kit.forgotten, [FoodLog.name(lunch), FoodLog.name(lunch, 2)]);
      expect(mealFiles(kit), [FoodLog.name(dinner), FoodLog.name(oatmeal)]);
      expect(find.text('Breakfast · 300–420 kcal'), findsOneWidget);
      expect(find.text('Lunch · 450–620 kcal'), findsNothing);
      expect(kit.food.meals(), hasLength(2));
    });

    testWidgets('one photo: "Its photo is deleted"', (tester) async {
      await open(tester, Kit().seeded());
      await tapText(tester, 'Oatmeal');
      await tester.tap(find.bySemanticsLabel('Delete meal'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text(
          'Its photo is deleted from this phone and cannot be recovered.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Remove photo asks, then removes that photo only', (
      tester,
    ) async {
      final kit = Kit().seeded();
      final log = await open(tester, kit);
      await tapText(tester, 'Chicken salad');
      await tapText(tester, 'Remove photo');
      expect(find.text('Remove this photo?'), findsOneWidget);
      expect(
        find.text(
          'It is deleted from this phone and cannot be recovered. The meal '
          'keeps its other photos.',
        ),
        findsOneWidget,
      );
      final remove = find.text('Remove photo').last;
      await tester.tap(remove);
      await tester.tap(remove, warnIfMissed: false);
      await tester.pumpAndSettle();
      final lunchEst = foodSeed.whereType<FoodEstimate>().toList()[1];
      expect(log.lines(), asLines([unconfirmed(lunchEst)], now));
      expect(mealFiles(kit), [
        FoodLog.name(dinner),
        FoodLog.name(oatmeal),
        FoodLog.name(lunch, 2),
      ]);
      expect(find.text('Today, 12:40 PM'), findsOneWidget);
      expect(find.text('Photo 1 of 2'), findsNothing);
      expect(find.text('Top estimates'), findsOneWidget);
    });
  });
}
