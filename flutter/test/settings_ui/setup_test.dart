import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/home/year_chart.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/settings_ui/setup_screen.dart';
import 'package:repsilon/ui/components.dart' show Segmented;
import 'package:repsilon/ui/celebration.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';

import '../stretch_ui/harness.dart' show FakeCoach;
import 'harness.dart';

const light =
    'Leave them empty to start light: the empty bar, 95 lb on the deadlift. '
    'The program adds weight as you go.';

Finder text(String s) => find.text(s, findRichText: true);

Future<void> setup(WidgetTester tester, Host host) => open(
  tester,
  host,
  (c, nav) => nav.push(c, (_) => SetupScreen(model: host.model)),
  height: 1600,
);

Future<void> type(WidgetTester tester, String label, String value) async {
  await tester.enterText(
    find.descendant(
      of: find.bySemanticsLabel(label),
      matching: find.byType(EditableText),
    ),
    value,
  );
  await tester.pump();
}

const fiveRms = {
  Lift.squat: '225',
  Lift.bench: '155',
  Lift.deadlift: '275',
  Lift.ohp: '105',
};

/// The app over [host], as `main` runs it.
Future<void> launch(WidgetTester tester, Host host) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(720, 1560);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Repsilon(
      model: host.model,
      coachOf: (_) => FakeCoach(),
      celebrations: Celebrations(prefs.CelebrationPrefs(MemoryStore())),
    ),
  );
  await settle(tester);
}

Palette paletteAt(WidgetTester tester, Type screen) =>
    RepsilonTheme.of(tester.element(find.byType(screen, skipOffstage: false)));

void main() {
  group('Starting weights', () {
    testWidgets('rows, footer and buttons: any 5RMs that parse start the '
        'program', (tester) async {
      final host = Host(build: []);
      await setup(tester, host);
      expect(text('Starting weights'), findsOneWidget);
      expect(
        text('A recent 5RM for each lift, if you know it.'),
        findsOneWidget,
      );
      expect(text(light), findsOneWidget);
      expect(text('Restore log'), findsOneWidget);
      expect(text('GZCLP').hitTestable(), findsOneWidget);
      expect(text('Bro split').hitTestable(), findsNothing);
      expect(text('5RM'), findsNWidgets(4));
      await type(tester, 'Squat 5-rep max', 'a22567');
      expect(text('2256'), findsOneWidget);
      await type(tester, 'Squat 5-rep max', '10');
      expect(text('T1 10 lb · T2 5 lb'), findsNothing);
      expect(text(fiveRmRange), findsOneWidget);
      await tapText(tester, 'Start program');
      expect(host.written(), isEmpty);
      await type(tester, 'Squat 5-rep max', '22.5');
      expect(text('22.5'), findsOneWidget);
      expect(text('T1 15 lb · T2 15 lb'), findsNothing);
      await type(tester, 'Squat 5-rep max', '225');
      expect(text('T1 190 lb · T2 145 lb'), findsOneWidget);
      expect(text(fiveRmRange), findsNothing);
      expect(text(light), findsOneWidget);
      final want = lines(
        Commands.startProgram(host.model.state, {Lift.squat: 225}),
      );
      final start = text('Start program');
      await tester.tap(start);
      await tester.tap(start, warnIfMissed: false);
      await settle(tester);
      expect(host.written(), want);
      final state = host.model.state;
      expect([
        for (final ex in state.exercisesOf(state.nextDay)) ex.weight,
      ], everyElement(isNotNull));
      expect(state.gz[('squat', Tier.t1)]!.weight, 190);
      expect(state.gz[('bench', Tier.t2)]!.weight, 45);
      expect(state.fiveRm, {
        'squat': 225,
        'bench': 45,
        'deadlift': 95,
        'ohp': 45,
      });
    });

    testWidgets('a built program asks only its own lifts, any of them, and '
        'the workout starts at the weights shown', (tester) async {
      final host = Host(build: []);
      final built = Program('mine', 'My program', [
        ProgramDay('d1', 'Day 1', [
          for (final id in ['squat', 'bench', 'deadlift'])
            Commands.suggestedSlot(host.model.state, id),
        ]),
      ], null);
      await host.model.apply(
        Commands.saveProgram(host.model.state, built, use: true),
      );
      await setup(tester, host);
      expect(text('5RM'), findsNWidgets(3));
      expect(find.bySemanticsLabel('Overhead press 5-rep max'), findsNothing);
      await type(tester, 'Squat 5-rep max', '225');
      await type(tester, 'Deadlift 5-rep max', '275');
      expect(text('3×5 at 205 lb'), findsOneWidget);
      expect(text('3×5 at 255 lb'), findsOneWidget);
      await tapText(tester, 'Start program');
      final state = host.model.state;
      expect(state.started, isTrue);
      expect(
        {for (final ex in state.exercisesOf(state.nextDay)) ex.id: ex.weight},
        {'squat': 205, 'bench': 45, 'deadlift': 255},
      );
      expect(Commands.missingWeight(state), isNull);
    });

    testWidgets('setup.light: with every 5RM left empty, Start program starts '
        'light', (tester) async {
      final host = Host(build: []);
      await setup(tester, host);
      final want = lines(Commands.setupLight(host.model.state));
      await tapText(tester, 'Start program');
      expect(host.written(), want);
    });

    testWidgets('the program chosen before stays: its name and days, and '
        'each row its first week', (tester) async {
      final host = Host(build: []);
      await host.model.apply(Commands.chooseProgram(host.model.state, 'bro'));
      await setup(tester, host);
      expect(text('Bro split').hitTestable(), findsOneWidget);
      await type(tester, 'Squat 5-rep max', '225');
      expect(text('Week 1 at 145 lb'), findsOneWidget);
    });

    testWidgets('a restore message replaces the footer in red', (tester) async {
      final host = Host(build: []);
      host.model.notice = 'No gzclp-log.jsonl in that folder';
      await setup(tester, host);
      expect(text(light), findsNothing);
      final color = tester
          .widget<RichText>(text('No gzclp-log.jsonl in that folder'))
          .text
          .style!
          .color;
      expect(color, Palettes.darkBlue.red);
    });
  });

  group('In the app', () {
    testWidgets("Home's gear opens Settings; Back returns Home", (
      tester,
    ) async {
      await launch(tester, Host());
      await tapLabel(tester, 'Settings');
      expect(text('Advanced'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(text('Advanced'), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('a theme change repaints the app and survives a restart', (
      tester,
    ) async {
      final store = MemoryStore();
      await launch(tester, Host(prefStore: store));
      expect(paletteAt(tester, HomeScreen), Palettes.darkBlue);
      await tapLabel(tester, 'Settings');
      await tapText(tester, 'Appearance');
      await tapText(tester, 'Light');
      await tapLabel(tester, 'Graphite');
      final light = Palettes.of(false, Tint.graphite);
      expect(text('Light · Graphite').hitTestable(), findsNothing);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(text('Light · Graphite'), findsOneWidget);
      expect(paletteAt(tester, HomeScreen), light);

      await tester.pumpWidget(const SizedBox());
      final again = Host(prefStore: store);
      expect(again.model.prefs.theme.mode, prefs.Mode.light);
      await launch(tester, again);
      expect(paletteAt(tester, HomeScreen), light);
    });

    testWidgets('the Past year view chosen survives a restart and writes '
        'nothing to the log', (tester) async {
      final store = MemoryStore();
      final host = Host(prefStore: store);
      await launch(tester, host);
      final year = find.descendant(
        of: find.byType(YearChart),
        matching: find.byType(Segmented),
      );
      expect(tester.widget<Segmented>(year).selected, 0);
      final cardio = find
          .descendant(of: year, matching: find.text('Cardio'))
          .first;
      await Scrollable.ensureVisible(tester.element(cardio), alignment: 0.5);
      await tester.pump();
      await tester.tap(cardio);
      await settle(tester);
      expect(tester.widget<Segmented>(year).selected, 2);
      expect(host.written(), isEmpty);

      await tester.pumpWidget(const SizedBox());
      await launch(tester, Host(prefStore: store));
      final again = tester.widget<Segmented>(year);
      expect(again.options[again.selected], 'Cardio');
    });

    testWidgets("before the start, Home's Start opens Starting weights, "
        'which starts the workout page', (tester) async {
      final host = Host(build: [])..model.prefs.onboarding = Onboarding.done;
      await launch(tester, host);
      await tapText(tester, 'Start workout');
      expect(find.byType(SetupScreen), findsOneWidget);
      await type(tester, 'Squat 5-rep max', '225');
      await tapText(tester, 'Start program');
      expect(find.byType(SetupScreen), findsNothing);
      expect(find.byType(WorkoutFlow), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
