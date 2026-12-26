import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/gym_pass_ui.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/app/workout_bar.dart';
import 'package:repsilon/cardio/cardio_screen.dart';
import 'package:repsilon/food/scanner.dart';
import 'package:repsilon/food_ui/food_camera.dart';
import 'package:repsilon/food_ui/food_screen.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/engine/activities.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/platform/alarms.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/water/water_screen.dart';
import 'package:repsilon/workout/flow.dart';

import 'harness.dart';
import '../food_ui/fixtures.dart' show Kit;
import '../number_input.dart';

FoodKit withCamera(Kit kit) => (
  food: kit.food,
  gallery: null,
  photos: kit.photos,
  guesses: (_) async => const [],
  lookup: (_) async => throw StateError('No lookup'),
  lens: kit.withCamera().camera,
  learn: null,
  forget: null,
);

final camera = find.byType(FoodCamera);

/// Setup at its last step, Your plan.
Rig lastStep() {
  final rig = Rig();
  rig.prefs
    ..onboarding = 'Program'
    ..level = 'regular'
    ..bodyGoal = 'bulk'
    ..weekTime = 'normal'
    ..place = 'gym';
  SetupDraft(rig.prefs)
      .apply(Commands.chooseProgram(rig.model.state, Programs.gzclp));
  return rig;
}

Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settle(tester);
}

/// Brings the app back to the front, as a notification tap does.
Future<void> resume(WidgetTester tester) async {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await settle(tester);
}

Future<void> tapped(WidgetTester tester, Rig rig, NoticeAction action) async {
  rig.alarms.action = action;
  await resume(tester);
}

final logWeight = find.text('Log weight');
final streakSheet = find.text('Today still needs');

Future<void> openStreak(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel(RegExp('^No streak yet')));
  await settle(tester);
  expect(streakSheet.hitTestable(), findsOneWidget);
}

/// The next workout, begun.
Future<void> begin(Rig rig) => rig.model.apply([
  SessionStart(
    sessionId: 'w1',
    program: Programs.gzclp,
    day: Programs.of(Programs.gzclp).days.first.id,
  ),
]);

Future<void> run(Rig rig) => rig.model.apply(
  Commands.startCardio(rig.model.state, Activities.typed('Running')!, now),
);

/// Food's Add meal, holding a photo chosen from the library, not saved yet.
Future<File> addMeal(WidgetTester tester, Kit kit) async {
  await tapText(tester, 'Meals');
  final picked = kit.photo(0x6aa84f);
  kit.photos.picks.add([picked]);
  await tester.tap(find.bySemanticsLabel('Choose photo').last);
  for (var i = 0; i < 200 && find.text('Add meal').evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
  await settle(tester);
  expect(find.text('Add meal'), findsOneWidget);
  return picked;
}

final workouts = find.byType(WorkoutFlow, skipOffstage: false);

void main() {
  testWidgets('sheets.weigh-in.open: a weigh-in reminder that starts the '
      'app opens Log weight over Home', (tester) async {
    final rig = Rig(log: started())..alarms.action = NoticeAction.logWeight;
    await launch(tester, rig);
    expect(logWeight, findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(rig.alarms.action, isNull);
  });

  testWidgets('sheets.weigh-in.open: a weigh-in reminder tap closes the '
      'pages over Home and opens Log weight there', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    expect(logWeight, findsNothing);
    await tapText(tester, 'Exercises');
    expect(find.byType(ExercisesScreen), findsOneWidget);
    await tapped(tester, rig, NoticeAction.logWeight);
    expect(find.byType(ExercisesScreen).hitTestable(), findsNothing);
    expect(logWeight, findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    await openNumber(tester, 'Weight in pounds');
    await tester.enterText(numberInput('Weight in pounds'), '180');
    await tester.pump();
    await tester.tap(find.text('Save 180.0 lb'));
    await settle(tester);
    expect(rig.model.state.bodyWeights, hasLength(1));
    expect(logWeight, findsNothing);
    final saved = find.textContaining(RegExp(r'^Saved \d'));
    expect(saved, findsOneWidget);
    expect(
      tester.getRect(saved).bottom,
      lessThan(tester.getRect(find.byType(TabBar)).top),
    );
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('sheets.weigh-in.open: on a log not started yet the tap waits, '
      'and Log weight opens once it starts', (tester) async {
    final rig = Rig();
    rig.prefs.onboarding = Onboarding.done;
    rig.alarms.action = NoticeAction.logWeight;
    await launch(tester, rig);
    expect(logWeight, findsNothing);
    await rig.model.apply(
      Commands.setup({
        Lift.squat: 225,
        Lift.bench: 155,
        Lift.deadlift: 275,
        Lift.ohp: 105,
      }, Programs.gzclp),
    );
    await settle(tester);
    expect(logWeight, findsOneWidget);
  });

  testWidgets('notif.cardio-stop: Stop opens the stop sheet over the running '
      'session and writes nothing until Save', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    await rig.model.apply(
      Commands.startCardio(rig.model.state, Activities.typed('Rowing')!, now),
    );
    final lines = rig.lines.length;
    await tapped(tester, rig, NoticeAction.stopCardio);
    expect(find.byType(CardioScreen), findsOneWidget);
    expect(find.text('Save cardio'), findsOneWidget);
    expect(rig.model.state.cardioActive, isNotNull);
    expect(rig.lines, hasLength(lines));
    await tester.tap(find.text('Save cardio'));
    await settle(tester);
    expect(rig.model.state.cardioActive, isNull);
    expect(rig.model.state.cardio, hasLength(1));
  });

  testWidgets('notif.cardio-stop: with no session running, Stop opens '
      'nothing', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    await tapped(tester, rig, NoticeAction.stopCardio);
    expect(find.byType(CardioScreen, skipOffstage: false), findsNothing);
    expect(find.text('This week'), findsOneWidget);
  });

  testWidgets('notif.rest-countdown: a rest notification tap opens the '
      'workout, once, and nothing without one', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    await tapped(tester, rig, NoticeAction.openWorkout);
    expect(workouts, findsNothing);

    await rig.model.apply([
      SessionStart(
        sessionId: 'w1',
        program: Programs.gzclp,
        day: Programs.of(Programs.gzclp).days.first.id,
      ),
    ]);
    expect(rig.model.state.active, isNotNull);
    await tapText(tester, 'Exercises');
    await tapped(tester, rig, NoticeAction.openWorkout);
    expect(workouts, findsOneWidget);
    expect(find.byType(ExercisesScreen).hitTestable(), findsNothing);

    await tapped(tester, rig, NoticeAction.openWorkout);
    expect(workouts, findsOneWidget);
    expect(find.byType(WorkoutFlow), findsOneWidget);
  });

  testWidgets('quick log: Log food opens the camera over Home once and '
      'writes nothing; Back is Food, then Home', (tester) async {
    final kit = Kit();
    final rig = Rig(log: started());
    await launch(tester, rig, foods: withCamera(kit));
    await tapText(tester, 'Exercises');
    final lines = rig.lines.length;
    await tapped(tester, rig, NoticeAction.logFood);
    expect(camera, findsOneWidget);
    expect(kit.camera!.opened, 1);
    expect(find.byType(ExercisesScreen).hitTestable(), findsNothing);
    expect(rig.lines, hasLength(lines));
    expect(rig.alarms.action, isNull);
    await back(tester);
    expect(camera, findsNothing);
    expect(find.text('Scan barcode').hitTestable(), findsOneWidget);
    await resume(tester);
    expect(camera, findsNothing);
    await back(tester);
    expect(find.byType(FoodScreen), findsNothing);
    expect(find.text('This week'), findsOneWidget);
    await tapText(tester, 'Meals');
    expect(find.byType(FoodScreen), findsOneWidget);
    expect(camera, findsNothing);
  });

  testWidgets('quick log: Log food that starts the app opens the camera, and '
      'one that cannot start still goes back to Food', (tester) async {
    final kit = Kit();
    final foods = withCamera(kit);
    kit.camera!.fail = true;
    final rig = Rig(log: started())..alarms.action = NoticeAction.logFood;
    await launch(tester, rig, foods: foods);
    expect(find.textContaining('The camera could not start'), findsOneWidget);
    await back(tester);
    expect(find.text('Take photo').hitTestable(), findsOneWidget);
    expect(find.text('Scan barcode').hitTestable(), findsOneWidget);
  });

  testWidgets('quick log: Log food again keeps the camera open', (
    tester,
  ) async {
    final kit = Kit();
    final rig = Rig(log: started());
    await launch(tester, rig, foods: withCamera(kit));
    await tapped(tester, rig, NoticeAction.logFood);
    await tapped(tester, rig, NoticeAction.logFood);
    expect(camera.hitTestable(), findsOneWidget);
    expect(find.text('Before you scan'), findsNothing);
  });

  testWidgets('quick log: Log food again keeps the photos taken', (
    tester,
  ) async {
    final kit = Kit();
    final rig = Rig(log: started());
    await launch(tester, rig, foods: withCamera(kit));
    await tapped(tester, rig, NoticeAction.logFood);
    await tapText(tester, 'Take photo');
    final shot = kit.camera!.shots.single;
    await tapped(tester, rig, NoticeAction.logFood);
    expect(camera.hitTestable(), findsOneWidget);
    expect(find.text('Keep this photo?'), findsNothing);
    expect(shot.existsSync(), isTrue);
  });

  testWidgets('quick log: Log food again keeps the meal not saved yet', (
    tester,
  ) async {
    final kit = Kit();
    final rig = Rig(log: started());
    await launch(tester, rig, foods: withCamera(kit));
    final picked = await addMeal(tester, kit);
    await tapped(tester, rig, NoticeAction.logFood);
    expect(find.text('Add meal'), findsOneWidget);
    expect(camera, findsNothing);
    expect(picked.existsSync(), isTrue);
  });

  testWidgets('quick log: Log food opens the camera on the food page already '
      'open, and from its water page', (tester) async {
    final kit = Kit();
    final rig = Rig(log: started());
    await launch(tester, rig, foods: withCamera(kit));
    await tapText(tester, 'Meals');
    expect(camera, findsNothing);
    await tapText(tester, 'Water intake');
    expect(find.byType(WaterScreen), findsOneWidget);
    await tapped(tester, rig, NoticeAction.logFood);
    expect(camera, findsOneWidget);
    expect(find.byType(FoodScreen, skipOffstage: false), findsOneWidget);
    await back(tester);
    await back(tester);
    expect(find.byType(FoodScreen), findsNothing);
  });

  Finder undoCup() => find.text('Undo').hitTestable();
  List<String> cups(Rig rig) => [
    for (final l in rig.lines)
      if (l.contains('water')) l,
  ];

  testWidgets('quick log water: a tap that starts the app logs one cup, and '
      'coming back later logs none', (tester) async {
    final rig = Rig(log: started())..alarms.cups = 1;
    await launch(tester, rig);
    expect(cups(rig), hasLength(1));
    expect(find.textContaining('Logged '), findsOneWidget);
    await resume(tester);
    expect(cups(rig), hasLength(1));
    await tester.tap(undoCup());
    await settle(tester);
    expect(rig.model.state.water, isEmpty);
  });

  testWidgets('quick log water: two fast taps log two cups, and a tap during '
      'another write is not lost', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    rig.alarms.cups = 2;
    await resume(tester);
    expect(cups(rig), hasLength(2));
    final other = rig.model.apply(
      Commands.startCardio(rig.model.state, Activities.typed('Rowing')!, now),
    );
    rig.alarms.cups = 1;
    await resume(tester);
    await other;
    expect(cups(rig), hasLength(3));
    expect(rig.model.state.cardioActive, isNotNull);
    await tester.pump(const Duration(seconds: 9));
  });

  testWidgets('quick log water: over a page or an open sheet it stays there, '
      'with Undo in reach', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    await tapped(tester, rig, NoticeAction.logWeight);
    rig.alarms.cups = 1;
    await resume(tester);
    expect(logWeight, findsOneWidget);
    expect(cups(rig), hasLength(1));
    await tester.tap(undoCup());
    await settle(tester);
    expect(rig.model.state.water, isEmpty);
    expect(logWeight, findsOneWidget);

    await tapped(tester, rig, NoticeAction.logFood);
    rig.alarms.cups = 1;
    await resume(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
    await tester.tap(undoCup());
    await settle(tester);
    expect(rig.model.state.water, isEmpty);
  });

  testWidgets("quick log water: over a tab's own sheet Undo is in reach, and "
      'once it closes the workout bar is clear', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    await rig.model.apply([
      SessionStart(
        sessionId: 'w1',
        program: Programs.gzclp,
        day: Programs.of(Programs.gzclp).days.first.id,
      ),
    ]);
    await settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^No streak yet')));
    await settle(tester);
    expect(find.text('Today still needs').hitTestable(), findsOneWidget);
    rig.alarms.cups = 1;
    await resume(tester);
    expect(cups(rig), hasLength(1));
    expect(undoCup(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Today still needs'), findsNothing);
    expect(
      tester.getRect(undoCup()).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(WorkoutBar)).top),
    );
    await tester.tap(undoCup());
    await settle(tester);
    expect(rig.model.state.water, isEmpty);
  });

  testWidgets('quick log water: an open Track menu closes, so Undo is not '
      'under it', (tester) async {
    final rig = Rig(log: started());
    await launch(tester, rig);
    await tester.tap(find.bySemanticsLabel('Track').last);
    await settle(tester);
    expect(find.text('Cardio').hitTestable(), findsOneWidget);
    rig.alarms.cups = 1;
    await resume(tester);
    expect(find.text('Cardio').hitTestable(), findsNothing);
    expect(cups(rig), hasLength(1));
    await tester.tap(undoCup());
    await settle(tester);
    expect(rig.model.state.water, isEmpty);
  });

  testWidgets('quick log water: a tap during setup waits and is logged once '
      'setup ends', (tester) async {
    final rig = lastStep();
    rig.alarms.cups = 1;
    await launch(tester, rig);
    expect(rig.lines, isEmpty);
    await tapText(tester, 'Start first workout');
    await settle(tester);
    expect(rig.model.state.started, isTrue);
    expect(cups(rig), hasLength(1));
    await resume(tester);
    expect(cups(rig), hasLength(1));
    await tester.pump(const Duration(seconds: 9));
  });

  for (final (end, opened) in [('Later', 1), ('Start first workout', 0)]) {
    testWidgets('food widget: a tap during setup, then $end', (tester) async {
      final kit = Kit();
      final rig = lastStep();
      await launch(tester, rig, foods: withCamera(kit));
      await tapped(tester, rig, NoticeAction.logFood);
      expect(camera, findsNothing);
      await tapText(tester, end);
      await settle(tester);
      expect(rig.model.state.active != null, opened == 0);
      expect(kit.camera!.opened, opened);
      expect(camera, findsExactly(opened));
      await back(tester);
      expect(camera, findsNothing);
      expect(find.byType(FoodScreen), findsExactly(opened));
      await tester.pump(const Duration(seconds: 9));
    });
  }

  group('the icon menu:', () {
    int starts(Rig rig) =>
        rig.lines.where((l) => l.contains('session_start')).length;
    final notice = find.text('Before you scan');

    testWidgets('Start workout that starts the app begins the next workout, '
        'once', (tester) async {
      final rig = Rig(log: started());
      final day = rig.model.state.nextDay;
      rig.alarms.action = NoticeAction.startWorkout;
      await launch(tester, rig);
      expect(rig.model.state.active?.day.id, day.id);
      expect(workouts, findsOneWidget);
      expect(starts(rig), 1);
      await resume(tester);
      await tapped(tester, rig, NoticeAction.startWorkout);
      expect(workouts, findsOneWidget);
      expect(starts(rig), 1);
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('Start workout with one open shows it and writes nothing', (
      tester,
    ) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      await begin(rig);
      final lines = rig.lines.length;
      await tapText(tester, 'Exercises');
      await tapped(tester, rig, NoticeAction.startWorkout);
      expect(find.byType(WorkoutFlow).hitTestable(), findsOneWidget);
      expect(rig.lines, hasLength(lines));
    });

    for (final end in ['Later', 'Start first workout']) {
      testWidgets('Start workout during setup does nothing, then $end', (
        tester,
      ) async {
        final rig = lastStep();
        await launch(tester, rig);
        await tapped(tester, rig, NoticeAction.startWorkout);
        expect(rig.lines, isEmpty);
        await tapText(tester, end);
        await settle(tester);
        expect(starts(rig), end == 'Later' ? 0 : 1);
        await tester.pump(const Duration(seconds: 9));
      });
    }

    testWidgets('Start workout after Later starts as Home does', (
      tester,
    ) async {
      final rig = lastStep();
      await launch(tester, rig);
      await tapText(tester, 'Later');
      await settle(tester);
      await tapped(tester, rig, NoticeAction.startWorkout);
      expect(starts(rig), 1);
      expect(workouts, findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('Scan barcode that starts the app asks its question over '
        'Food, and the scanner opens after it', (tester) async {
      var scans = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        Scanner.channel,
        (_) async {
          scans++;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          Scanner.channel,
          null,
        ),
      );
      final kit = Kit();
      final rig = Rig(log: started())..alarms.action = NoticeAction.scanFood;
      await launch(tester, rig, foods: withCamera(kit));
      expect(notice.hitTestable(), findsOneWidget);
      expect(camera, findsNothing);
      expect(scans, 0);
      await tapText(tester, 'Scan barcode');
      expect(scans, 1);
      await tapped(tester, rig, NoticeAction.scanFood);
      expect(scans, 2);
      expect(notice, findsNothing);
      await resume(tester);
      expect(scans, 2);

      await tapText(tester, 'Water intake');
      await tapped(tester, rig, NoticeAction.scanFood);
      expect(scans, 3);
      expect(find.byType(WaterScreen), findsNothing);

      await tapped(tester, rig, NoticeAction.logFood);
      expect(camera, findsOneWidget);
      await tapped(tester, rig, NoticeAction.scanFood);
      expect(camera, findsNothing);
      expect(scans, 4);
      expect(find.byType(FoodScreen, skipOffstage: false), findsOneWidget);
      await back(tester);
      expect(find.byType(FoodScreen), findsNothing);
    });

    testWidgets('Scan barcode keeps the photos taken', (tester) async {
      final kit = Kit();
      final rig = Rig(log: started());
      await launch(tester, rig, foods: withCamera(kit));
      await tapped(tester, rig, NoticeAction.logFood);
      await tapText(tester, 'Take photo');
      final shot = kit.camera!.shots.single;
      await tapped(tester, rig, NoticeAction.scanFood);
      expect(find.text('Keep this photo?').hitTestable(), findsOneWidget);
      expect(shot.existsSync(), isTrue);
    });

    testWidgets('Scan barcode keeps the meal not saved yet', (tester) async {
      final kit = Kit();
      final rig = Rig(log: started());
      await launch(tester, rig, foods: withCamera(kit));
      final picked = await addMeal(tester, kit);
      await tapped(tester, rig, NoticeAction.scanFood);
      expect(find.text('Add meal').hitTestable(), findsOneWidget);
      expect(notice, findsNothing);
      expect(picked.existsSync(), isTrue);
    });
  });

  testWidgets('food widget: a tap while Progress photos waits for its list '
      'opens the camera once, and Meals opens Food after it', (tester) async {
    final kit = Kit();
    final rig = Rig(log: started());
    await launch(tester, rig, foods: withCamera(kit));
    final reading = Completer<void>();
    rig.model.photosRead = reading.future;
    await tapText(tester, 'Account');
    await tapText(tester, 'Progress photos');
    await tapped(tester, rig, NoticeAction.logFood);
    rig.model.photosRead = null;
    reading.complete();
    await settle(tester);
    expect(camera, findsOneWidget);
    expect(kit.camera!.opened, 1);
    await back(tester);
    expect(find.byType(FoodScreen), findsOneWidget);
    await back(tester);
    expect(find.byType(FoodScreen), findsNothing);
    await tapText(tester, 'Home');
    await tapText(tester, 'Meals');
    expect(find.byType(FoodScreen), findsOneWidget);
    expect(camera, findsNothing);
    expect(kit.camera!.opened, 1);
  });

  group('a tap over something open shows what it opens on top:', () {
    testWidgets("weigh-in over a tab's own sheet", (tester) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      await openStreak(tester);
      await tapped(tester, rig, NoticeAction.logWeight);
      expect(logWeight.hitTestable(), findsOneWidget);
      expect(streakSheet.hitTestable(), findsNothing);
      await back(tester);
      expect(logWeight, findsNothing);
      expect(streakSheet.hitTestable(), findsOneWidget);
    });

    testWidgets('weigh-in over Quick log, which keeps what was typed', (
      tester,
    ) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      await tester.tap(find.bySemanticsLabel('Track').last);
      await settle(tester);
      await tester.longPress(find.text('Workout').last);
      await settle(tester);
      await tapText(tester, 'Quick log');
      await tester.enterText(find.byType(EditableText).first, 'Face pull');
      await settle(tester);
      final lines = rig.lines.length;
      await tapped(tester, rig, NoticeAction.logWeight);
      expect(logWeight.hitTestable(), findsOneWidget);
      await back(tester);
      expect(logWeight, findsNothing);
      expect(find.text('Face pull').hitTestable(), findsWidgets);
      expect(rig.lines, hasLength(lines));
    });

    testWidgets('weigh-in again keeps the weight typed', (tester) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      await tapped(tester, rig, NoticeAction.logWeight);
      await typeNumber(tester, 'Weight in pounds', '180');
      expect(find.text('Save 180.0 lb'), findsOneWidget);
      await tapped(tester, rig, NoticeAction.logWeight);
      expect(find.text('Save 180.0 lb').hitTestable(), findsOneWidget);
      await tapped(tester, rig, NoticeAction.openPass);
      await tapped(tester, rig, NoticeAction.logWeight);
      expect(find.text('Save 180.0 lb').hitTestable(), findsOneWidget);
      expect(rig.model.state.bodyWeights, isEmpty);
      await tester.tap(find.text('Save 180.0 lb'));
      await settle(tester);
      expect(rig.model.state.bodyWeights, hasLength(1));
      expect(logWeight, findsNothing);
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('weigh-in over a meal not saved yet, its Undo in reach', (
      tester,
    ) async {
      final kit = Kit();
      final rig = Rig(log: started());
      await launch(tester, rig, foods: withCamera(kit));
      final picked = await addMeal(tester, kit);
      await tapped(tester, rig, NoticeAction.logWeight);
      expect(logWeight.hitTestable(), findsOneWidget);
      await typeNumber(tester, 'Weight in pounds', '180');
      await tester.tap(find.text('Save 180.0 lb'));
      await settle(tester);
      expect(find.text('Add meal').hitTestable(), findsOneWidget);
      expect(picked.existsSync(), isTrue);
      await tester.tap(find.text('Undo').hitTestable());
      await settle(tester);
      expect(rig.model.state.bodyWeights, isEmpty);
      expect(find.text('Add meal').hitTestable(), findsOneWidget);
    });

    testWidgets('a page over the camera, which keeps its photos and works '
        'again after it', (tester) async {
      final kit = Kit();
      final rig = Rig(log: started());
      await launch(tester, rig, foods: withCamera(kit));
      await tapped(tester, rig, NoticeAction.logFood);
      await tapText(tester, 'Take photo');
      final shot = kit.camera!.shots.single;
      await tapped(tester, rig, NoticeAction.openPass);
      expect(find.byType(PassEditScreen).hitTestable(), findsOneWidget);
      expect(shot.existsSync(), isTrue);
      final opened = kit.camera!.opened;
      await back(tester);
      expect(camera.hitTestable(), findsOneWidget);
      expect(kit.camera!.opened, opened + 1);
      expect(find.text('Done').hitTestable(), findsOneWidget);
    });

    testWidgets('Stop on the cardio page keeps the distance typed', (
      tester,
    ) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      await run(rig);
      final lines = rig.lines.length;
      await tapped(tester, rig, NoticeAction.stopCardio);
      await typeNumber(tester, 'Distance in mi', '1.5');
      expect(numberIn(tester, 'Distance in mi'), '1.5');
      await tapped(tester, rig, NoticeAction.stopCardio);
      expect(find.text('Save cardio').hitTestable(), findsOneWidget);
      expect(numberIn(tester, 'Distance in mi'), '1.5');
      expect(rig.lines, hasLength(lines));
      expect(find.byType(CardioScreen, skipOffstage: false), findsOneWidget);
      await back(tester);
      expect(find.text('Save cardio').hitTestable(), findsNothing);
      await tapped(tester, rig, NoticeAction.stopCardio);
      expect(find.text('Save cardio').hitTestable(), findsOneWidget);
    });

    testWidgets('Stop again with Log weight between lifts the one cardio page, '
        'with the distance typed', (tester) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      await run(rig);
      await tapped(tester, rig, NoticeAction.stopCardio);
      await typeNumber(tester, 'Distance in mi', '1.5');
      await tapped(tester, rig, NoticeAction.logWeight);
      await typeNumber(tester, 'Weight in pounds', '180');
      await tapped(tester, rig, NoticeAction.stopCardio);
      expect(find.byType(CardioScreen, skipOffstage: false), findsOneWidget);
      expect(numberIn(tester, 'Distance in mi'), '1.5');
      await tester.tap(find.text('Save cardio').hitTestable());
      await settle(tester);
      expect(rig.model.state.cardio.values.single.distanceM, 2414);
      await back(tester);
      expect(find.byType(CardioScreen, skipOffstage: false), findsNothing);
      expect(find.text('Save 180.0 lb').hitTestable(), findsOneWidget);
      await back(tester);
      expect(find.text('This week').hitTestable(), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets("a page over a tab's own sheet, which is back after it", (
      tester,
    ) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      await run(rig);
      await openStreak(tester);
      await tapped(tester, rig, NoticeAction.stopCardio);
      expect(find.text('Save cardio').hitTestable(), findsOneWidget);
      await back(tester);
      await back(tester);
      expect(streakSheet.hitTestable(), findsOneWidget);
      await back(tester);
      expect(streakSheet, findsNothing);
      await openStreak(tester);
    });

    testWidgets('weigh-in twice over Home leaves its Undo there, not over the '
        'Track menu', (tester) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      await tapped(tester, rig, NoticeAction.logWeight);
      await tapped(tester, rig, NoticeAction.logWeight);
      await typeNumber(tester, 'Weight in pounds', '180');
      await tester.tap(find.text('Save 180.0 lb'));
      await settle(tester);
      expect(find.text('Undo').hitTestable(), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Track').last);
      await settle(tester);
      expect(find.text('Undo').hitTestable(), findsNothing);
      await tester.pump(const Duration(seconds: 9));
    });

    testWidgets('weigh-in over Home, which still follows what is logged', (
      tester,
    ) async {
      final rig = Rig(log: started());
      await launch(tester, rig);
      await tapped(tester, rig, NoticeAction.logWeight);
      expect(logWeight.hitTestable(), findsOneWidget);
      await begin(rig);
      await settle(tester);
      expect(find.text('Resume workout'), findsOneWidget);
    });

    testWidgets("over a workout's question, which is still there after; a "
        'workout ended above it leaves both', (tester) async {
      final kit = Kit();
      final rig = Rig(log: started());
      await launch(tester, rig, foods: withCamera(kit));
      await begin(rig);
      await tapped(tester, rig, NoticeAction.openWorkout);
      final question = find.text('End workout?');
      await tapText(tester, 'End workout');
      expect(question.hitTestable(), findsOneWidget);
      await tapped(tester, rig, NoticeAction.logWeight);
      expect(logWeight.hitTestable(), findsOneWidget);
      await back(tester);
      expect(question.hitTestable(), findsOneWidget);
      await tapped(tester, rig, NoticeAction.logFood);
      expect(camera.hitTestable(), findsOneWidget);
      await tapped(tester, rig, NoticeAction.openWorkout);
      expect(find.byType(WorkoutFlow).hitTestable(), findsOneWidget);
      expect(rig.model.state.active, isNotNull);
      await rig.model.apply(Commands.end(rig.model.state, now, null));
      await settle(tester);
      expect(camera.hitTestable(), findsOneWidget);
      await back(tester);
      await back(tester);
      await settle(tester);
      expect(workouts, findsNothing);
      expect(find.text('This week').hitTestable(), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
    });
  });

  testWidgets('pass widget: the pass widget opens the passes full screen and '
      'bright, over Account, on the pass shown last', (tester) async {
    final bright = <bool>[];
    final temp = tempAccountKit();
    final kit = (
      pass: temp.pass,
      album: temp.album,
      gallery: null,
      photos: temp.photos,
      scan: temp.scan,
      saveVideo: null,
      makeVideo: null,
      lens: null,
      findLandmarks: null,
      brighten: (bool on) async => bright.add(on),
    );
    for (final (gym, number) in [
      ('Northside Barbell Club', 'NB-0420-1337'),
      ('Harbor Pool', 'HP-7731'),
    ]) {
      await kit.pass.save((
        id: newPass,
        gym: gym,
        number: number,
        format: PassFormat.code128,
      ));
    }
    await kit.pass.shown(kit.pass.passes.last.id);
    final rig = Rig(log: started());
    await launch(tester, rig, kept: kit);
    await tapped(tester, rig, NoticeAction.openPass);
    expect(find.byType(PassScreen), findsOneWidget);
    expect(find.text('Harbor Pool'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);
    expect(bright, [true]);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(bright, [true, false]);
    expect(find.text('Gym passes'), findsOneWidget);
  });

  testWidgets('pass widget: without a pass it opens Add gym pass, on a log '
      'not started too', (tester) async {
    final rig = Rig();
    rig.prefs.onboarding = Onboarding.done;
    rig.alarms.action = NoticeAction.openPass;
    await launch(tester, rig);
    expect(find.byType(PassEditScreen), findsOneWidget);
    expect(find.byType(PassScreen), findsNothing);
  });
}
