import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/mirror.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/plates.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/water.dart';
import 'package:repsilon/platform/app_icon.dart';
import 'package:repsilon/remind/habit.dart';
import 'package:repsilon/settings/prefs.dart' as prefs;
import 'package:repsilon/stretch/coach_lines.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/ui/components.dart' show GroupRow;
import 'package:repsilon/ui/format.dart';
import 'package:repsilon/ui/haptics.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';
import 'harness.dart';

Future<void> root(WidgetTester tester, Host host, {double width = 360}) =>
    open(tester, host, (c, nav) => nav.open(c), width: width);

Future<void> page(
  WidgetTester tester,
  Host host,
  SettingsPage p, {
  double width = 360,
}) =>
    open(tester, host, (c, nav) => nav.page(c, p), width: width, height: 2000);

Finder text(String s) => find.text(s, findRichText: true);

Color colorOf(WidgetTester tester, String s) =>
    tester.widget<RichText>(text(s).last).text.style!.color!;

void main() {
  group('Settings root', () {
    testWidgets('lists every page with its value, in order', (tester) async {
      final host = Host();
      await root(tester, host);
      const order = [
        'Settings',
        'Training',
        'Program',
        'Lifting',
        'Stretching',
        'Goals',
        'App',
        'Reminders',
        'Appearance',
        'Haptics',
        'Backup and sync',
        'Account',
        'Advanced',
        'The science behind Repsilon',
      ];
      for (final row in order) {
        expect(text(row), findsOneWidget, reason: row);
      }
      final tops = [for (final row in order) tester.getTopLeft(text(row)).dy];
      expect(tops, [...tops]..sort(), reason: 'top to bottom: $order');
      expect(text('Signed out'), findsOneWidget);
      expect(text('GZCLP'), findsOneWidget);
      expect(text('After workout'), findsOneWidget);
      expect(text('2 on'), findsOneWidget);
      expect(text('Dark · Iris'), findsOneWidget);
      expect(text('Allow notifications'), findsNothing);
      expect(text('Sync failed'), findsNothing);
    });

    testWidgets('before any workout, as after a skipped onboarding, Program '
        'is listed and opens: a preset chosen writes chooseProgram, and '
        'Exercises per workout opens its days', (tester) async {
      final host = Host(build: []);
      expect(host.model.state.started, isFalse);
      await root(tester, host);
      expect(text('GZCLP'), findsOneWidget);
      await tapText(tester, 'Program');
      expect(text('Presets'), findsOneWidget);
      final want = lines(Commands.chooseProgram(host.model.state, 'ppl'));
      expect(want, isNotEmpty);
      await tapText(tester, 'Push, pull, legs');
      expect(host.written(), want);
      expect(host.model.state.programId, 'ppl');
      await tapText(tester, 'Exercises per workout');
      expect(text('Push A'), findsOneWidget);
      expect(text('No weight yet'), findsWidgets);
      for (var i = 0; i < 2; i++) {
        await tester.binding.handlePopRoute();
        await settle(tester);
      }
      expect(text('Push, pull, legs'), findsOneWidget);
    });

    testWidgets('Haptics is one switch on the root, on by default; off, it '
        'is saved and silences every haptic (ADR 79)', (tester) async {
      addTearDown(() => Haptics.on = true);
      final host = Host();
      await root(tester, host);
      expect(host.model.prefs.haptics, isTrue);
      expect(Haptics.on, isTrue);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Haptics').last),
        isSemantics(
          label: 'Haptics',
          hasToggledState: true,
          isToggled: true,
          hasTapAction: true,
        ),
      );
      await tapLabel(tester, 'Haptics');
      expect(host.model.prefs.haptics, isFalse);
      expect(host.prefStore['haptics'], false);
      expect(Haptics.on, isFalse);
      await tapLabel(tester, 'Haptics');
      expect(host.model.prefs.haptics, isTrue);
      expect(Haptics.on, isTrue);
    });

    testWidgets("the Account slot's value, red on a problem", (tester) async {
      var problem = false;
      final host = Host(
        account: (
          value: () => 'me@example.com',
          problem: () => problem,
          rows: (_, _) => [const Text('Account rows')],
        ),
      );
      await root(tester, host);
      expect(text('me@example.com'), findsOneWidget);
      expect(colorOf(tester, 'me@example.com'), darkLook.fg2);
      problem = true;
      host.model.changeSettings((_) {});
      await settle(tester);
      expect(colorOf(tester, 'me@example.com'), darkLook.red);
      await tapText(tester, 'Account');
      expect(text('Account rows'), findsOneWidget);
    });

    testWidgets('the program value names the current split', (tester) async {
      final host = Host();
      final split = host.model.state.customPrograms.keys.single;
      await host.model.apply(Commands.chooseProgram(host.model.state, split));
      await root(tester, host);
      expect(text('My push, pull, legs'), findsOneWidget);
    });

    testWidgets('reminders count Off, and Advanced reads Sync failed', (
      tester,
    ) async {
      final host = Host();
      host.model.changeSettings((p) {
        p.weighInReminder = false;
        p.mealReminder = false;
        p.folderUri = 'content://tree/sync';
        p.lastSyncError = 'No room';
      });
      await root(tester, host);
      expect(text('Off'), findsOneWidget);
      expect(colorOf(tester, 'Sync failed'), darkLook.red);
    });

    testWidgets('reminders count the workout reminder, and on a fresh '
        'install start Off (Eric 2026-12-17)', (tester) async {
      final host = Host();
      host.model.changeSettings((p) => p.startRemindersOff());
      await root(tester, host);
      expect(text('Off'), findsOneWidget);
      host.model.changeSettings((p) => p.workoutReminder = true);
      await tester.pump();
      expect(text('1 on'), findsOneWidget);
    });

    testWidgets('Settings has no Save meal photos row: every meal photo '
        'is in the gallery', (tester) async {
      await root(tester, Host());
      expect(find.text('Save meal photos'), findsNothing);
      expect(find.text('Pictures/Food'), findsNothing);
    });

    testWidgets('Allow notifications shows while they are off and asks', (
      tester,
    ) async {
      final host = Host(allowed: false);
      await root(tester, host);
      expect(text('Allow notifications'), findsOneWidget);
      expect(
        tester.getTopLeft(text('Allow notifications')).dy,
        greaterThan(tester.getTopLeft(text('Haptics')).dy),
      );
      expect(
        tester.getTopLeft(text('Allow notifications')).dy,
        lessThan(tester.getTopLeft(text('Backup and sync')).dy),
      );
      expect(colorOf(tester, 'Allow notifications'), darkLook.accent);
      await tapText(tester, 'Allow notifications');
      expect(host.alarms.prompts, 1);
      expect(text('Allow notifications'), findsNothing);
    });

    testWidgets('a row opens its page; Back returns to the root', (
      tester,
    ) async {
      await root(tester, Host());
      await tapText(tester, 'Lifting');
      expect(text('Bar and plates'), findsOneWidget);
      await tapLabel(tester, 'Back');
      expect(text('Bar and plates'), findsNothing);
      expect(text('Appearance'), findsOneWidget);
    });
  });

  group('Program', () {
    testWidgets('lists splits and presets; a tap writes chooseProgram, '
        'twice writes once', (tester) async {
      final host = Host();
      await page(tester, host, SettingsPage.program);
      expect(text('Your programs'), findsOneWidget);
      expect(text('3-week cycle'), findsNothing);
      expect(text('T1, T2, T3 progression'), findsNothing);
      expect(
        find.bySemanticsLabel(
          RegExp('4 workouts: full body, full body, full body, full body'),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          RegExp('4 workouts: upper body, lower body, upper body, lower body'),
        ),
        findsOneWidget,
      );
      for (final name in [
        'Bro split',
        'Push, pull, legs',
        'Upper, lower',
        'Full body',
      ]) {
        expect(text(name), findsOneWidget, reason: name);
      }
      final want = lines(Commands.chooseProgram(host.model.state, 'bro'));
      await tester.tap(text('Bro split'));
      await tester.tap(text('Bro split'));
      await settle(tester);
      expect(host.written(), want);
      expect(host.model.state.programId, 'bro');
    });

    testWidgets('a split shows a figure a day by its exercises, and follows '
        'them as they change', (tester) async {
      final host = Host();
      await page(tester, host, SettingsPage.program);
      Finder strip(String days) =>
          find.bySemanticsLabel(RegExp(RegExp.escape('6 workouts: $days')));
      expect(
        strip(
          'upper body, full body, lower body, upper body, upper body, '
          'lower body',
        ),
        findsNWidgets(2),
      );
      final split = host.model.state.customPrograms.values.single;
      final push = split.days.first;
      await host.model.apply(
        Commands.addSplitExercise(host.model.state, split.id, push.id, 'Squat'),
      );
      await settle(tester);
      expect(
        strip(
          'full body, full body, lower body, upper body, upper body, '
          'lower body',
        ),
        findsOneWidget,
      );
      for (final s
          in host.model.state.customPrograms[split.id]!.days.first.slots) {
        await host.model.apply(
          Commands.removeSplitExercise(
            host.model.state,
            split.id,
            push.id,
            s.ex,
          ),
        );
      }
      await settle(tester);
      expect(
        strip(
          'no exercises, full body, lower body, upper body, upper body, '
          'lower body',
        ),
        findsOneWidget,
      );
    });

    for (final (width, scale) in [(360.0, 1.0), (320.0, 2.0)]) {
      testWidgets('a current 14-day split wraps its figures at $width dp and '
          '${(scale * 100).round()}% text', (tester) async {
        final host = Host();
        final id = host.model.state.customPrograms.keys.single;
        for (var i = 0; i < 8; i++) {
          await host.model.apply(
            Commands.addDay(host.model.state, id, 'Extra $i'),
          );
        }
        await host.model.apply(Commands.chooseProgram(host.model.state, id));
        await open(
          tester,
          host,
          (c, nav) => nav.page(c, SettingsPage.program),
          width: width,
          height: 2000,
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.bySemanticsLabel(RegExp('14 workouts: .*no exercises')),
          findsOneWidget,
        );
      });
    }

    testWidgets('a split row makes it current; its chevron opens it', (
      tester,
    ) async {
      final host = Host();
      final split = host.model.state.customPrograms.values.single;
      await page(tester, host, SettingsPage.program);
      final want = lines(Commands.chooseProgram(host.model.state, split.id));
      await tapText(tester, split.name);
      expect(host.written(), want);
      await tapLabel(tester, 'Edit ${split.name}');
      expect(text('Set all'), findsOneWidget);
    });

    testWidgets('Exercises per workout opens the days, or the split', (
      tester,
    ) async {
      final host = Host();
      await page(tester, host, SettingsPage.program);
      await tapText(tester, 'Exercises per workout');
      expect(text('Add exercise'), findsWidgets);
      await tapLabel(tester, 'Back');
      await host.model.apply(
        Commands.chooseProgram(
          host.model.state,
          host.model.state.customPrograms.keys.single,
        ),
      );
      await settle(tester);
      await tapText(tester, 'Exercises per workout');
      expect(text('Set all'), findsOneWidget);
    });

    testWidgets('cycle steps write setIncrements in 5 lb steps, 0 to 50', (
      tester,
    ) async {
      final host = Host();
      await page(tester, host, SettingsPage.program);
      expect(text('+5 lb'), findsNWidgets(2));
      expect(text('+10 lb'), findsOneWidget);
      final want = lines(
        Commands.setIncrements(host.model.state, const Increments(5, 15, 5)),
      );
      await tapLabel(tester, 'Larger step for Lower body');
      expect(host.written(), want);
      await tapLabel(tester, 'Smaller step for Upper body');
      await tapLabel(tester, 'Smaller step for Upper body');
      expect(host.model.state.increments.upperStep, 0);
      host.written();
      await tapLabel(tester, 'Smaller step for Upper body');
      expect(host.written(), isEmpty);
    });

    testWidgets('New program offers scratch first, then each preset with its '
        'workouts a week, and a preset opens the guide at its review on a '
        'copy with no name yet', (tester) async {
      final host = Host(build: fixture(split: false));
      await page(tester, host, SettingsPage.program);
      await tapText(tester, 'New program');
      expect(text('Start from scratch'), findsOneWidget);
      expect(text('GZCLP'), findsOneWidget);
      expect(text('6\u00a0a week'), findsWidgets);
      expect(find.textContaining('workouts'), findsNothing);
      await tapText(tester, 'Upper, lower');
      expect(text('Your program'), findsOneWidget);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '',
      );
      expect(host.written(), isEmpty);
    });
  });

  group('Lifting', () {
    testWidgets('the rest timer comes first, then the workout switches, '
        'then the bar and plates', (tester) async {
      await page(tester, Host(), SettingsPage.lifting);
      final order = ['Rest timer', 'Warm-up sets', 'Bar and plates'];
      final tops = [for (final t in order) tester.getTopLeft(text(t)).dy];
      expect(tops, [...tops]..sort(), reason: '$order');
    });

    testWidgets('bar, plates, rests and switches save to settings', (
      tester,
    ) async {
      final host = Host();
      final p = host.model.prefs;
      await page(tester, host, SettingsPage.lifting);
      expect(text('45 lb'), findsOneWidget);
      expect(text('4 pairs'), findsOneWidget);
      expect(text('3:00'), findsOneWidget);
      await tapLabel(tester, 'Heavier bar');
      expect(p.plates.bar, 50);
      await tapLabel(tester, 'One less pair of 2.5 lb plates');
      expect(p.plates.pairs[2.5], 0);
      await tapLabel(tester, 'One less pair of 2.5 lb plates');
      expect(p.plates.pairs[2.5], 0);
      expect(text('1 pair'), findsNWidgets(3));
      await tapLabel(tester, 'Shorter T1 rest');
      expect(p.rest('t1'), 165);
      await tapLabel(tester, 'Show plates');
      expect(p.showPlates, isFalse);
      await tapLabel(tester, 'Warm-up sets');
      expect(p.warmups, isFalse);
      await tapLabel(tester, 'Auto-adapt weights');
      expect(p.autoAdaptWeights, isTrue);
      expect(host.written(), isEmpty);
      expect(Plates.sizes, hasLength(8));
    });

    testWidgets('Rest alerts turned back on asks for notifications once', (
      tester,
    ) async {
      final host = Host(allowed: false);
      host.model.changeSettings((p) => p.restAlerts = false);
      await page(tester, host, SettingsPage.lifting);
      await tapLabel(tester, 'Rest alerts');
      expect(host.model.prefs.restAlerts, isTrue);
      expect(host.alarms.prompts, 1);
      await tapLabel(tester, 'Rest alerts');
      expect(host.model.prefs.restAlerts, isFalse);
      expect(host.alarms.prompts, 1);
    });
  });

  group('Goals', () {
    for (final (width, scale) in [(360.0, 1.0), (430.0, 1.0), (320.0, 2.0)]) {
      testWidgets('the cardio and water rows lay out alike and match in '
          'height at $width dp and ${(scale * 100).round()}% text', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await page(tester, Host(), SettingsPage.goals, width: width);
        Rect row(String label) => tester.getRect(
          find.ancestor(of: text(label), matching: find.byType(GroupRow)).first,
        );
        expect(
          row('Water each day').height - Sizes.hairline,
          row('Cardio each week').height,
        );
      });
    }

    testWidgets('cardio steps 15 min; water steps 100 ml and follows the '
        'recommendation again on it', (tester) async {
      final host = Host();
      final p = host.model.prefs;
      final recommended = WaterLog.recommendedMlOn(
        host.model.state,
        monday.date,
      );
      await page(tester, host, SettingsPage.goals);
      expect(text('2 hr 30 min'), findsOneWidget);
      expect(text('${thousands(recommended)} ml'), findsOneWidget);
      await tapLabel(tester, 'Larger weekly cardio goal');
      expect(p.cardioGoalMin, 165);
      await tapLabel(tester, 'More water');
      expect(p.waterGoalOverrideMl, recommended + 100);
      await tapLabel(tester, 'Less water');
      expect(p.waterGoalOverrideMl, isNull);
    });
  });

  group('Stretching', () {
    testWidgets('guidance switches; the default routine with Show more', (
      tester,
    ) async {
      final host = Host();
      final p = host.model.prefs;
      await page(tester, host, SettingsPage.stretching);
      await tapLabel(tester, 'Stretch sound');
      expect(p.stretchSound, isTrue);
      await tapLabel(tester, 'Stretch haptics');
      expect(p.stretchHaptics, isFalse);
      expect(text('Flexibility').hitTestable(), findsNothing);
      await tapText(tester, 'Show more');
      await tapText(tester, 'Flexibility');
      expect(p.stretchRoutine, 'flexibility');
      await tapLabel(tester, 'Back');
      await page(tester, host, SettingsPage.stretching);
      expect(text('Show less'), findsOneWidget);
    });

    testWidgets('the coach voice is Brian until another is chosen, and stays', (
      tester,
    ) async {
      final host = Host();
      expect(host.model.prefs.coachVoice, CoachVoice.brian);
      await page(tester, host, SettingsPage.stretching);
      expect(text('Voice by ElevenLabs.'), findsOneWidget);
      await tapText(tester, 'Lily');
      expect(prefs.Prefs(host.prefStore).coachVoice, CoachVoice.lily);
      await tapText(tester, 'Phone voice');
      expect(prefs.Prefs(host.prefStore).coachVoice, CoachVoice.phone);
    });
  });

  group('Reminders', () {
    testWidgets('each kind on and off with its time; a change reschedules', (
      tester,
    ) async {
      final host = Host(allowed: false);
      final p = host.model.prefs;
      await page(tester, host, SettingsPage.reminders);
      expect(text('7:00 AM'), findsOneWidget);
      expect(text('Stretch time'), findsNothing);
      expect(text('Allow notifications'), findsOneWidget);

      await tapLabel(tester, 'Stretch reminder');
      expect(p.stretchReminder, isTrue);
      expect(host.alarms.prompts, 1);
      expect(text('8:00 PM'), findsOneWidget);
      expect(host.alarms.reminders[HabitKind.stretch], isNotEmpty);

      final before = host.alarms.reminders[HabitKind.weighIn]!.first;
      host.picked = 6 * 60 + 30;
      await tapText(tester, 'Weigh-in time');
      expect(p.weighInMinutes, 390);
      expect(text('6:30 AM'), findsOneWidget);
      final after = host.alarms.reminders[HabitKind.weighIn]!.first;
      expect(after.hour * 60 + after.minute, 390);
      expect(after, isNot(before));

      await tapLabel(tester, 'Weigh-in reminder');
      expect(p.weighInReminder, isFalse);
      expect(text('Weigh-in time'), findsNothing);
      expect(host.alarms.reminders[HabitKind.weighIn], isNull);

      await tapLabel(tester, 'Meal reminder');
      await tapLabel(tester, 'Water pace reminder');
      expect(p.mealReminder, isFalse);
      expect(p.waterReminder, isTrue);
    });
  });

  group('Quick log', () {
    testWidgets('off by default; on asks for notifications and posts once '
        'allowed; off clears it', (tester) async {
      final host = Host(allowed: false);
      final p = host.model.prefs;
      expect(p.quickLog, isFalse);
      await page(tester, host, SettingsPage.reminders);
      expect(text('Quick log in notifications'), findsOneWidget);
      expect(
        text(
          'A silent notification with Log weight and Log food. With a gym '
          'pass saved, tapping it shows the pass, on the lock screen too.',
        ),
        findsNothing,
      );
      await tapLabel(tester, 'Quick log in notifications');
      expect(p.quickLog, isTrue);
      expect(host.alarms.prompts, 1);
      expect(host.alarms.quickLog, isTrue);
      await tapLabel(tester, 'Quick log in notifications');
      expect(p.quickLog, isFalse);
      expect(host.alarms.quickLog, isFalse);
    });

    testWidgets('a denied prompt posts nothing, and Allow notifications '
        'shows', (tester) async {
      final host = Host(allowed: false)..alarms.grant = false;
      await page(tester, host, SettingsPage.reminders);
      await tapLabel(tester, 'Meal reminder');
      await tapLabel(tester, 'Weigh-in reminder');
      expect(text('Allow notifications'), findsNothing);
      await tapLabel(tester, 'Quick log in notifications');
      expect(host.model.prefs.quickLog, isTrue);
      expect(host.alarms.quickLog, isFalse);
      expect(text('Allow notifications'), findsOneWidget);
      host.alarms.grant = true;
      await tapText(tester, 'Allow notifications');
      await host.model.resumed();
      expect(host.alarms.quickLog, isTrue);
    });
  });

  group('Appearance', () {
    testWidgets('mode and tint save as the theme; gender and build', (
      tester,
    ) async {
      final host = Host();
      final p = host.model.prefs;
      await page(tester, host, SettingsPage.appearance);
      await tapText(tester, 'Light');
      expect(p.theme.mode, prefs.Mode.light);
      await tapLabel(tester, 'Azure');
      expect(p.theme, lightTheme);
      final azure = tester.getSemantics(find.bySemanticsLabel('Azure'));
      expect(azure, isSemantics(isSelected: true));
      await tapText(tester, 'Female');
      expect(p.bodyFemale, isTrue);
      await tapText(tester, 'Normal');
      expect(p.bodyBuild, 'normal');
    });

    testWidgets('a tap on a color asks for its app icon, also on the picked '
        'one, and a phone that refuses keeps the theme', (tester) async {
      final asked = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(appIconChannel, (call) async {
        asked.add(call.arguments);
        throw PlatformException(code: 'icon');
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(appIconChannel, null),
      );
      final host = Host();
      final p = host.model.prefs;
      await page(tester, host, SettingsPage.appearance);
      for (final mode in Mode.values) {
        await tapText(tester, mode.label);
      }
      expect(asked, isEmpty);
      await tapLabel(tester, 'Pine');
      await tapLabel(tester, 'Pine');
      expect(asked, ['pine', 'pine']);
      expect(p.theme.tint, prefs.Tint.pine);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the swatches share one row, also on the narrowest phone', (
      tester,
    ) async {
      double rows(WidgetTester t) => {
        for (final tint in Tint.values)
          t.getCenter(find.bySemanticsLabel(tint.label)).dy,
      }.length.toDouble();
      await page(tester, Host(), SettingsPage.appearance, width: 480);
      expect(rows(tester), 1);
      await page(tester, Host(), SettingsPage.appearance, width: 320);
      expect(rows(tester), 1);
    });
  });

  group('Advanced', () {
    testWidgets('folder status: Choose, not synced, synced, failed', (
      tester,
    ) async {
      final host = Host();
      await page(tester, host, SettingsPage.advanced);
      expect(text('Choose'), findsOneWidget);
      expect(text('Restore from folder'), findsNothing);
      expect(
        text(
          'Copies the log to a folder you share with Syncthing, for the '
          'desktop app.',
        ),
        findsNothing,
      );
      host.model.changeSettings((p) => p.folderUri = 'content://tree/sync');
      await settle(tester);
      expect(text('Chosen folder'), findsOneWidget);
      expect(text('Not synced yet'), findsOneWidget);
      host.model.changeSettings(
        (p) => p.lastSyncMillis = DateTime.utc(
          2030,
          3,
          11,
          14,
          42,
        ).millisecondsSinceEpoch,
      );
      await settle(tester);
      expect(text('Last synced Mon, Mar 11, 7:42 AM'), findsOneWidget);
      host.model.changeSettings((p) => p.lastSyncError = 'No room');
      await settle(tester);
      expect(colorOf(tester, 'Last sync failed: No room'), darkLook.red);
    });

    testWidgets('before the start, Restore from folder', (tester) async {
      await page(tester, Host(build: []), SettingsPage.advanced);
      expect(text('Restore from folder'), findsOneWidget);
    });

    testWidgets('a folder holding another log offers restore or another', (
      tester,
    ) async {
      final host = Host();
      host.model.changeSettings((p) {
        p.folderUri = 'content://tree/sync';
        p.lastSyncError = notHere;
      });
      await page(tester, host, SettingsPage.advanced);
      expect(colorOf(tester, notHere), darkLook.red);
      expect(text('Restore from this folder'), findsOneWidget);
      expect(text('Replaces everything logged on this phone.'), findsOneWidget);
      expect(text('Choose another folder'), findsOneWidget);
    });
  });

  testWidgets('every stepper reads its label, and its buttons theirs', (
    tester,
  ) async {
    await page(tester, Host(), SettingsPage.lifting);
    for (final l in ['Lighter bar', 'Heavier bar', 'Longer Cycle rest']) {
      expect(find.bySemanticsLabel(l), findsOneWidget, reason: l);
    }
  });
}
