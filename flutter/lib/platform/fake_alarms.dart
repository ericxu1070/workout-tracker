import '../log/app_state.dart';
import '../remind/habit.dart';
import '../ui/theme.dart';
import 'alarms.dart';

/// [Alarms] held in memory for tests: what the phone would show and arm.
final class FakeAlarms implements Alarms {
  FakeAlarms({this.allowed = false, this.grant = true});

  ({DateTime end, String label})? rest;
  final reminders = <HabitKind, List<DateTime>>{};
  final dismissed = <HabitKind>[];
  CardioRun? cardio;
  ActiveSession? workout;
  String? next;
  NoticeButton? log;
  NoticeButton? undo;

  /// What the workout and the cardio notice were last drawn in.
  Palette? workoutColors;
  Palette? cardioColors;
  bool quickLog = false;
  bool allowed;

  /// Whether the user allows notifications when asked.
  bool grant;
  int prompts = 0;
  int settingsOpened = 0;
  NoticeAction? action;

  /// Cups tapped and not taken yet.
  int cups = 0;

  @override
  Future<void> startRest(DateTime end, String label) async =>
      rest = (end: end, label: label);

  @override
  Future<void> cancelRest([String? label]) async {
    if (label == null || rest?.label == label) rest = null;
  }

  @override
  Future<void> syncWorkout(
    ActiveSession? workout, [
    String? next,
    NoticeButton? log,
    NoticeButton? undo,
    Palette? colors,
  ]) async {
    this.workout = workout?.clock == true ? workout : null;
    this.next = this.workout == null ? null : next;
    this.log = log;
    this.undo = undo;
    workoutColors = colors;
    if (this.workout == null) rest = null;
  }

  @override
  Future<void> scheduleReminder(HabitKind kind, List<DateTime> times) async {
    if (times.isEmpty) {
      reminders.remove(kind);
    } else {
      reminders[kind] = List.unmodifiable(times);
    }
  }

  @override
  Future<void> dismissReminder(HabitKind kind) async => dismissed.add(kind);

  @override
  Future<void> syncCardio(CardioRun? run, [Palette? colors]) async {
    cardio = run;
    cardioColors = colors;
  }

  @override
  Future<void> syncQuickLog(bool on) async => quickLog = on && allowed;

  @override
  Future<bool> notificationsAllowed() async => allowed;

  @override
  Future<bool> requestNotifications() async {
    if (allowed) return true;
    prompts++;
    return allowed = grant;
  }

  @override
  Future<void> openNotificationSettings() async => settingsOpened++;

  @override
  Future<NoticeAction?> takeAction() async {
    if (cups > 0) {
      cups--;
      return NoticeAction.logWater;
    }
    final taken = action;
    action = null;
    return taken;
  }
}
