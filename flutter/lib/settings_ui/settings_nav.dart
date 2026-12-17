import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/app_model.dart';
import '../engine/programs.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../log/water.dart';
import '../settings/prefs.dart';
import '../ui/pick_time.dart';
import '../ui/pick_time.dart' as clock show pickTime;
import 'program_screens.dart';
import 'rows.dart';
import 'settings_screen.dart';

/// Pushes [page] over the current screen, in place of it when [replace].
typedef Push = Future<void> Function(
  BuildContext context,
  WidgetBuilder page, {
  bool replace,
});

/// What the account worker fills in: the Account row's value, red when
/// [problem], and the Account page's rows, which open their sheets through
/// [ShowSheet].
typedef AccountSlot = ({
  String Function() value,
  bool Function() problem,
  List<Widget> Function(BuildContext context, ShowSheet show) rows,
});

/// Settings and the pages under it, each pushed over the last; every one
/// reads [model] and writes through it.
final class SettingsNav {
  SettingsNav(this.model, this.push, {this.account, this.pickTime});

  final AppModel model;
  final Push push;
  final AccountSlot? account;
  final PickTime? pickTime;

  /// Whether the phone lets the app post notifications, as last asked.
  final allowed = ValueNotifier(true);

  Future<void> refreshAllowed() async =>
      allowed.value = await model.alarms.notificationsAllowed();

  Future<void> allowNotifications() async =>
      allowed.value = await model.alarms.requestNotifications();

  /// Turns a reminder on or off, asking for notifications when it goes on.
  void reminder(void Function(Prefs, bool) set, bool on) {
    model.changeSettings((p) => set(p, on));
    if (on) allowNotifications();
  }

  /// Turns the Quick log notification on or off; turned on, it asks for
  /// notifications and posts once they are allowed.
  Future<void> quickLog(bool on) async {
    model.changeSettings((p) => p.quickLog = on);
    await model.syncQuickLog();
    if (!on) return;
    await allowNotifications();
    await model.syncQuickLog();
  }

  Future<void> time(
    BuildContext context,
    void Function(Prefs, int) set,
    int minutes,
  ) async {
    final picked = await (pickTime ?? (t) => clock.pickTime(context, t))((
      hour: minutes ~/ 60,
      minute: minutes % 60,
    ));
    if (picked != null) {
      model.changeSettings((p) => set(p, picked.hour * 60 + picked.minute));
    }
  }

  int get waterGoalMl => WaterLog.goalMl(
    model.state,
    model.now().date,
    model.prefs.waterGoalOverrideMl,
  );

  /// Stepping onto the recommended goal follows it again.
  void setWaterGoal(int ml) {
    final recommended = WaterLog.recommendedMlOn(model.state, model.now().date);
    model.changeSettings(
      (p) => p.waterGoalOverrideMl = ml == recommended ? null : ml,
    );
  }

  Future<void> open(BuildContext context) {
    unawaited(refreshAllowed());
    return push(context, (_) => SettingsScreen(nav: this));
  }

  Future<void> page(BuildContext context, SettingsPage page) {
    unawaited(refreshAllowed());
    return push(context, (_) => SettingsScreen(nav: this, page: page));
  }

  /// Exercises per workout: the preset's days, or the split's page.
  Future<void> days(BuildContext context) => model.state.program.custom
      ? split(context, model.state.programId)
      : push(context, (_) => DaysScreen(nav: this));

  Future<void> split(BuildContext context, String id) =>
      push(context, (context) {
        final s = model.state.customPrograms[id];
        return s == null ? const Gone() : SplitScreen(nav: this, split: s);
      });

  Future<void> splitDay(BuildContext context, String id, String day) =>
      push(context, (context) {
        final s = model.state.customPrograms[id];
        final d = s?.day(day);
        return s == null || d == null
            ? const Gone()
            : SplitDayScreen(nav: this, split: s, day: d);
      });

  /// Copies preset [from] as "My name" and opens the new split.
  Future<void> newSplit(BuildContext context, String from) async {
    final name = 'My ${_lowerFirst(Programs.of(from).name)}';
    final events = Commands.copySplit(model.state, from, name);
    final id = events.whereType<ProgramDefine>().firstOrNull?.program;
    final written = await model.apply(events);
    if (id != null && written.isNotEmpty && context.mounted) {
      await split(context, id);
    }
  }

  /// A program of the user's own, made the one in use: completes with its
  /// id once its page is left, or null when none was made.
  Future<String?> buildProgram(BuildContext context) async {
    final before = model.state.customPrograms.keys.toSet();
    final from = model.state.program;
    await newSplit(context, from.gzclp ? 'full_body' : from.id);
    final id = model.state.customPrograms.keys
        .where((k) => !before.contains(k))
        .firstOrNull;
    if (id != null) await model.apply(Commands.chooseProgram(model.state, id));
    return id;
  }

  static String _lowerFirst(String s) =>
      s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);
}

/// A page whose split or day is gone: it leaves as soon as it shows.
class Gone extends StatefulWidget {
  const Gone({super.key});

  @override
  State<Gone> createState() => _GoneState();
}

class _GoneState extends State<Gone> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).maybePop();
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
