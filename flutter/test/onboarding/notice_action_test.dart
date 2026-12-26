import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/gym_pass_ui.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/cardio/cardio_screen.dart';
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
    expect(camera, findsOneWidget);
    expect(shot.existsSync(), isTrue);
  });

  testWidgets('quick log: Log food again keeps the meal not saved yet', (
    tester,
  ) async {
    final kit = Kit();
    final rig = Rig(log: started());
    await launch(tester, rig, foods: withCamera(kit));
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
