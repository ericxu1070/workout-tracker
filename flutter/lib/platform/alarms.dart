import 'package:flutter/services.dart';

import '../log/app_state.dart';
import '../remind/habit.dart';
import '../ui/theme.dart';

const alarmsChannel = MethodChannel('dev.gzclp.tracker/alarms');

/// What a tapped notification, home-screen widget or entry of the app icon's
/// menu asked for: the weigh-in sheet, the food page's camera or its barcode
/// scanner, the stop cardio sheet, the workout the rest belongs to, or the
/// gym pass; [logWater] logs a cup and [startWorkout] starts the next workout.
enum NoticeAction {
  logWeight,
  logFood,
  scanFood,
  logWater,
  stopCardio,
  openWorkout,
  startWorkout,
  openPass,
}

/// A button on the workout notification: what it says, and the [tap] it sends
/// back to the app, which names the one set it is about.
typedef NoticeButton = ({String label, String tap});

/// The phone's notifications and alarms, posted by the Android app even
/// while the Flutter engine is not running.
abstract interface class Alarms {
  /// Shows a countdown to [end] labeled [label], and at [end] vibrates and
  /// posts "Rest over", with the screen off too.
  Future<void> startRest(DateTime end, String label);

  /// Ends the rest. With [label], only the rest that [label] started.
  Future<void> cancelRest([String? label]);

  /// Shows the silent workout notification for [workout] while it runs on
  /// a clock, its time so far, its [next] set and any rest counting down;
  /// clears it, and its rest, for null or a top-sets session. [log] and
  /// [undo] are its buttons. The iPhone draws it in [colors].
  Future<void> syncWorkout(
    ActiveSession? workout, [
    String? next,
    NoticeButton? log,
    NoticeButton? undo,
    Palette? colors,
  ]);

  /// Replaces the times [kind]'s reminder posts at, each within a 10 minute
  /// window: local date-times, read in the phone's zone when armed, so a
  /// reboot or a zone change re-arms them where the clock says. Leave out a
  /// time once its reminder no longer applies (today's weigh-in, meal or
  /// stretch is in, water is on pace); an empty list turns [kind] off.
  Future<void> scheduleReminder(HabitKind kind, List<DateTime> times);

  /// Clears [kind]'s notification if it is showing.
  Future<void> dismissReminder(HabitKind kind);

  /// Shows the ongoing notification for [run], or clears it for null. The
  /// iPhone draws it in [colors].
  Future<void> syncCardio(CardioRun? run, [Palette? colors]);

  /// Shows the silent Quick log notification, with Log weight, Log food
  /// and a cup of water, while [on], and after a reboot; clears it when off.
  Future<void> syncQuickLog(bool on);

  Future<bool> notificationsAllowed();

  /// Asks for the notification permission where Android has a prompt
  /// (13 and later); true once notifications are allowed.
  Future<bool> requestNotifications();

  /// Opens the system's notification settings for this app.
  Future<void> openNotificationSettings();

  /// The oldest action a notification, widget or icon menu tap asked for and the app has
  /// not taken yet; null once all are.
  Future<NoticeAction?> takeAction();
}

const _kinds = {
  HabitKind.weighIn: 'WEIGH_IN',
  HabitKind.meal: 'MEAL',
  HabitKind.stretch: 'STRETCH',
  HabitKind.water: 'WATER',
  HabitKind.workout: 'WORKOUT',
};

const _actions = {
  'dev.gzclp.tracker.LOG_WEIGHT': NoticeAction.logWeight,
  'dev.gzclp.tracker.LOG_FOOD': NoticeAction.logFood,
  'dev.gzclp.tracker.SCAN_FOOD': NoticeAction.scanFood,
  'dev.gzclp.tracker.LOG_WATER': NoticeAction.logWater,
  'dev.gzclp.tracker.STOP_CARDIO': NoticeAction.stopCardio,
  'dev.gzclp.tracker.OPEN_WORKOUT': NoticeAction.openWorkout,
  'dev.gzclp.tracker.START_WORKOUT': NoticeAction.startWorkout,
  'dev.gzclp.tracker.OPEN_PASS': NoticeAction.openPass,
};

String _two(int n) => n.toString().padLeft(2, '0');

String _localTime(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${_two(t.month)}-${_two(t.day)}'
    'T${_two(t.hour)}:${_two(t.minute)}';

Map<String, int>? _colors(Palette? p) => p == null
    ? null
    : {
        for (final (name, color) in [
          ('bg', p.bg),
          ('fg', p.fg),
          ('fg2', p.fg2),
          ('accent', p.accent),
        ])
          name: color.toARGB32() & 0xFFFFFF,
      };

final class ChannelAlarms implements Alarms {
  const ChannelAlarms([this.channel = alarmsChannel]);

  final MethodChannel channel;

  @override
  Future<void> startRest(DateTime end, String label) => channel.invokeMethod(
    'startRest',
    {'end': end.millisecondsSinceEpoch, 'label': label},
  );

  @override
  Future<void> cancelRest([String? label]) =>
      channel.invokeMethod('cancelRest', {'label': label});

  @override
  Future<void> syncWorkout(
    ActiveSession? workout, [
    String? next,
    NoticeButton? log,
    NoticeButton? undo,
    Palette? colors,
  ]) => channel.invokeMethod(
    'syncWorkout',
    workout == null || !workout.clock
        ? <String, Object?>{}
        : {
            'title': workout.day.title,
            'start': workout.startedAt.epochSecond * 1000,
            'next': ?next,
            for (final (name, b) in [('log', log), ('undo', undo)])
              if (b != null) name: {'label': b.label, 'tap': b.tap},
            'colors': ?_colors(colors),
          },
  );

  @override
  Future<void> scheduleReminder(HabitKind kind, List<DateTime> times) =>
      channel.invokeMethod('scheduleReminder', {
        'kind': _kinds[kind],
        'times': [for (final t in times) _localTime(t)],
      });

  @override
  Future<void> dismissReminder(HabitKind kind) =>
      channel.invokeMethod('dismissReminder', {'kind': _kinds[kind]});

  @override
  Future<void> syncCardio(CardioRun? run, [Palette? colors]) =>
      channel.invokeMethod(
        'syncCardio',
        run == null
            ? <String, Object?>{}
            : {
                'name': run.name,
                'start': run.startedAt.epochSecond * 1000,
                'offset': run.startedAt.offset,
                'colors': ?_colors(colors),
              },
      );

  @override
  Future<void> syncQuickLog(bool on) =>
      channel.invokeMethod('syncQuickLog', {'on': on});

  @override
  Future<bool> notificationsAllowed() async =>
      await channel.invokeMethod<bool>('notificationsAllowed') ?? false;

  @override
  Future<bool> requestNotifications() async =>
      await channel.invokeMethod<bool>('requestNotifications') ?? false;

  @override
  Future<void> openNotificationSettings() =>
      channel.invokeMethod('openNotificationSettings');

  @override
  Future<NoticeAction?> takeAction() async =>
      _actions[await channel.invokeMethod<String>('takeAction')];
}
