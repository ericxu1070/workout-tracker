import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/platform/alarms.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/remind/habit.dart';

import '../kotlin_app.dart';
import '../workout/harness.dart' show gzclp;

const _run = CardioRun(
  'c1',
  'run',
  'Outdoor run',
  Stamp(Day(2026, 12, 12), 18 * 3600 + 5 * 60, -8 * 3600),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the channel', () {
    final calls = <MethodCall>[];
    Object? reply;

    setUp(() {
      calls.clear();
      reply = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(alarmsChannel, (call) async {
            calls.add(call);
            return reply;
          });
    });

    test('sends what the Android side reads', () async {
      const alarms = ChannelAlarms();
      await alarms.startRest(
        DateTime.fromMillisecondsSinceEpoch(1797112800000),
        'Rest after squat set 1',
      );
      await alarms.cancelRest('Rest after squat set 1');
      await alarms.cancelRest();
      await alarms.scheduleReminder(HabitKind.weighIn, [
        DateTime.utc(2026, 12, 13, 7),
        DateTime(2027, 1, 2, 21, 30),
      ]);
      await alarms.scheduleReminder(HabitKind.water, []);
      await alarms.dismissReminder(HabitKind.meal);
      await alarms.syncCardio(_run);
      await alarms.syncCardio(null);
      await alarms.syncQuickLog(true);
      await alarms.syncQuickLog(false);
      final h = gzclp();
      h.seed(Commands.start(h.state, h.clock));
      await alarms.syncWorkout(h.state.active);
      await alarms.syncWorkout(h.state.active, 'Squat · 190 lb × 3');
      await alarms.syncWorkout(null);
      final t = gzclp();
      t.seed(Commands.startTop(t.state, t.clock));
      await alarms.syncWorkout(t.state.active);
      await alarms.openNotificationSettings();

      expect(
        [
          for (final c in calls) [c.method, c.arguments],
        ],
        [
          [
            'startRest',
            {'end': 1797112800000, 'label': 'Rest after squat set 1'},
          ],
          [
            'cancelRest',
            {'label': 'Rest after squat set 1'},
          ],
          [
            'cancelRest',
            {'label': null},
          ],
          [
            'scheduleReminder',
            {
              'kind': 'WEIGH_IN',
              'times': ['2026-12-13T07:00', '2027-01-02T21:30'],
            },
          ],
          [
            'scheduleReminder',
            {'kind': 'WATER', 'times': <String>[]},
          ],
          [
            'dismissReminder',
            {'kind': 'MEAL'},
          ],
          [
            'syncCardio',
            {'name': 'Outdoor run', 'start': 1797127500000, 'offset': -28800},
          ],
          ['syncCardio', <String, Object?>{}],
          [
            'syncQuickLog',
            {'on': true},
          ],
          [
            'syncQuickLog',
            {'on': false},
          ],
          [
            'syncWorkout',
            {
              'title': h.state.active!.day.title,
              'start': h.clock.epochSecond * 1000,
            },
          ],
          [
            'syncWorkout',
            {
              'title': h.state.active!.day.title,
              'start': h.clock.epochSecond * 1000,
              'next': 'Squat · 190 lb × 3',
            },
          ],
          ['syncWorkout', <String, Object?>{}],
          ['syncWorkout', <String, Object?>{}],
          ['openNotificationSettings', null],
        ],
      );
    });

    test('reads the answers', () async {
      const alarms = ChannelAlarms();
      reply = true;
      expect(await alarms.notificationsAllowed(), isTrue);
      expect(await alarms.requestNotifications(), isTrue);
      reply = 'dev.gzclp.tracker.LOG_WEIGHT';
      expect(await alarms.takeAction(), NoticeAction.logWeight);
      reply = 'dev.gzclp.tracker.LOG_FOOD';
      expect(await alarms.takeAction(), NoticeAction.logFood);
      reply = 'dev.gzclp.tracker.OPEN_PASS';
      expect(await alarms.takeAction(), NoticeAction.openPass);
      reply = 'dev.gzclp.tracker.STOP_CARDIO';
      expect(await alarms.takeAction(), NoticeAction.stopCardio);
      reply = 'dev.gzclp.tracker.OPEN_WORKOUT';
      expect(await alarms.takeAction(), NoticeAction.openWorkout);
      reply = null;
      expect(await alarms.takeAction(), isNull);
      expect(await alarms.notificationsAllowed(), isFalse);
    });

    test('every method has a handler on the Android side', () {
      final android = [
        'Alarms.kt',
        'MainActivity.kt',
      ].map((f) => File('$_kotlin/$f').readAsStringSync()).join();
      for (final m in [
        'startRest',
        'cancelRest',
        'scheduleReminder',
        'dismissReminder',
        'syncCardio',
        'syncQuickLog',
        'syncWorkout',
        'notificationsAllowed',
        'requestNotifications',
        'openNotificationSettings',
        'takeAction',
      ]) {
        expect(android, contains('"$m" ->'), reason: m);
      }
      for (final kind in ['WEIGH_IN', 'MEAL', 'STRETCH', 'WATER']) {
        expect(
          File('$_kotlin/remind/Reminders.kt').readAsStringSync(),
          contains('    $kind('),
          reason: kind,
        );
      }
    });
  });

  group('the fake', () {
    test('cancels only the rest the label started', () async {
      final alarms = FakeAlarms();
      await alarms.startRest(DateTime.utc(2026, 12, 12, 18), 'set 2');
      await alarms.cancelRest('set 1');
      expect(alarms.rest?.label, 'set 2');
      await alarms.cancelRest('set 2');
      expect(alarms.rest, isNull);
      await alarms.startRest(DateTime.utc(2026, 12, 12, 18), 'set 3');
      await alarms.cancelRest();
      expect(alarms.rest, isNull);
    });

    test('keeps each kind\'s times until an empty list turns it off', () async {
      final alarms = FakeAlarms();
      final at = DateTime.utc(2026, 12, 13, 7);
      await alarms.scheduleReminder(HabitKind.weighIn, [at]);
      await alarms.scheduleReminder(HabitKind.stretch, [at]);
      await alarms.scheduleReminder(HabitKind.stretch, []);
      expect(alarms.reminders, {
        HabitKind.weighIn: [at],
      });
    });

    test('asks only while notifications are off', () async {
      final alarms = FakeAlarms(grant: false);
      expect(await alarms.requestNotifications(), isFalse);
      alarms.grant = true;
      expect(await alarms.requestNotifications(), isTrue);
      expect(await alarms.requestNotifications(), isTrue);
      expect(alarms.prompts, 2);
      expect(await alarms.notificationsAllowed(), isTrue);
    });

    test('hands a notification action over once', () async {
      final alarms = FakeAlarms()..action = NoticeAction.stopCardio;
      expect(await alarms.takeAction(), NoticeAction.stopCardio);
      expect(await alarms.takeAction(), isNull);
    });

    test('shows and clears the cardio run', () async {
      final alarms = FakeAlarms();
      await alarms.syncCardio(_run);
      expect(alarms.cardio, _run);
      await alarms.syncCardio(null);
      expect(alarms.cardio, isNull);
    });
  });

  group('the manifest', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    test('asks for what the alarms need', () {
      for (final p in [
        'VIBRATE',
        'POST_NOTIFICATIONS',
        'USE_EXACT_ALARM',
        'RECEIVE_BOOT_COMPLETED',
      ]) {
        expect(
          manifest,
          contains('<uses-permission android:name="android.permission.$p" />'),
        );
      }
      expect(
        manifest,
        contains(
          '<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32" />',
        ),
      );
    });

    test('registers the receivers under the Kotlin app\'s names', () {
      expect(
        manifest,
        contains(
          '<receiver android:name=".rest.RestAlarmReceiver" android:exported="false" />',
        ),
      );
      final boot = RegExp(
        r'<receiver android:name=".remind.WeighInReceiver" android:exported="false">(.*?)</receiver>',
        dotAll: true,
      ).firstMatch(manifest)![1]!;
      expect(
        RegExp(r'android:name="android.intent.action.(\w+)"')
            .allMatches(boot)
            .map((m) => m[1]),
        [
          'BOOT_COMPLETED',
          'MY_PACKAGE_REPLACED',
          'TIME_SET',
          'TIMEZONE_CHANGED',
        ],
      );
    });

    test('carries the Kotlin app\'s status bar marks', () {
      for (final mark in ['rest', 'weight', 'meal', 'stretch', 'water']) {
        final name = 'res/drawable/ic_stat_$mark.xml';
        expect(
          File('android/app/src/main/$name').readAsStringSync(),
          File('$kotlinApp/src/main/$name').readAsStringSync(),
          reason: name,
        );
      }
    }, skip: withoutKotlin);
  });
}

const _kotlin = 'android/app/src/main/kotlin/dev/gzclp/tracker';
