import 'package:flutter/widgets.dart';

import '../engine/norms.dart';
import '../exercises/body_weight_screen.dart';
import '../exercises/exercises_screen.dart';
import '../exercises/lift_screen.dart';
import '../exercises/strength_page.dart';
import '../history/history_screen.dart';
import '../log/commands.dart';
import '../log/events.dart';
import '../settings/prefs.dart';
import '../settings_ui/settings_nav.dart';
import '../settings_ui/setup_screen.dart';
import '../stretch/stretch_coach.dart';
import '../stretch/stretch_routine.dart';
import '../stretch/stretch_writes.dart';
import '../stretch_ui/device_coach.dart';
import '../stretch_ui/player_screen.dart';
import '../stretch_ui/routine_screen.dart';
import '../stretch_ui/stretch_screen.dart';
import '../ui/pick_time.dart';
import '../ui/theme.dart';
import '../workout/flow.dart';
import 'app_model.dart';

/// The stretch player's voice and taps, from the Stretching settings.
typedef CoachOf = StretchCoach Function(Prefs prefs);

StretchCoach deviceCoach(Prefs prefs) =>
    DeviceCoach(sound: prefs.stretchSound, haptics: prefs.stretchHaptics);

/// The screens pushed over the tabs (`BackStack.kt`): each slides in from
/// the trailing edge and back out, is rebuilt whenever [model] changes, and
/// writes through `AppModel.apply`.
final class Pages {
  Pages(this.model, this.coachOf, {this.account});

  final AppModel model;
  final CoachOf coachOf;
  final AccountSlot? account;

  /// Settings and every page under it.
  late final settings = SettingsNav(model, _push, account: account);

  Future<void> _push(
    BuildContext context,
    WidgetBuilder page, {
    bool replace = false,
  }) {
    final route = PageRouteBuilder<void>(
      transitionDuration: Motion.of(context, Motion.sheetIn),
      reverseTransitionDuration: Motion.of(context, Motion.sheetOut),
      pageBuilder: (context, _, _) => ColoredBox(
        color: RepsilonTheme.of(context).bg,
        child: ListenableBuilder(
          listenable: model,
          builder: (context, _) => page(context),
        ),
      ),
      transitionsBuilder: (context, animation, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Motion.sheetEase)),
        child: child,
      ),
    );
    final nav = Navigator.of(context);
    return replace ? nav.pushReplacement(route) : nav.push(route);
  }

  /// Home's Start: the lifting part, or the workout in progress; Starting
  /// weights while the log has no program start.
  Future<void> workout(BuildContext context) => _push(
    context,
    (context) => !model.state.started
        ? SetupScreen(
            model: model,
            onBack: () => Navigator.of(context).maybePop(),
          )
        : WorkoutFlow(
            state: model.state,
            prefs: model.prefs,
            alarms: model.alarms,
            now: model.now,
            onEvents: model.apply,
            stillLifting: () => model.stillLifting,
            onKeepGoing: model.keepGoing,
            meals: model.meals,
          ),
  );

  /// Home's Stretching: every routine, each with its own page.
  Future<void> stretching(BuildContext context) => _push(
    context,
    (context) => StretchScreen(
      state: model.state,
      today: model.now().date,
      defaultId: model.prefs.stretchRoutine,
      onStart: (r) => _player(context, r),
      onOpen: (r) => _routine(context, r.key),
      onNewRoutine: (name) => _define(
        context,
        Commands.newStretchRoutine(model.state, name, const []),
      ),
    ),
  );

  /// Home's History: Week, Month and All; a workout opens its page and a
  /// lift its own. [pickTime] asks for a clock time.
  Future<void> history(BuildContext context, PickTime pickTime) => _push(
    context,
    (context) => HistoryScreen(
      state: model.state,
      now: model.now,
      apply: model.apply,
      pickTime: pickTime,
      meals: model.meals,
      onBack: () => Navigator.of(context).maybePop(),
      onOpen: (id) => session(context, id, pickTime),
      onExercise: (id) => lift(context, id),
    ),
  );

  /// One finished workout, until it is gone.
  Future<void> session(BuildContext context, String id, PickTime pickTime) =>
      _push(context, (context) {
        final s =
            model.state.sessions.where((s) => s.id == id).firstOrNull ??
            model.state.oneOffs[id];
        if (s == null) return _gone(context);
        return SessionScreen(
          state: model.state,
          session: s,
          apply: model.apply,
          pickTime: pickTime,
          onBack: () => Navigator.of(context).maybePop(),
          onExercise: (ex) => lift(context, ex),
        );
      });

  /// Home's Exercises: the library, body weight and each lift's page.
  Future<void> exercises(BuildContext context) => _push(
    context,
    (context) => ExercisesScreen(
      state: model.state,
      now: model.now,
      apply: model.apply,
      female: model.prefs.bodyFemale,
      birthYear: model.prefs.birthYear,
      onBack: () => Navigator.of(context).maybePop(),
      onOpen: (id) => lift(context, id),
      onBodyWeight: () => bodyWeight(context),
      onStrength: () => strength(context),
    ),
  );

  /// One exercise's page; from Strength, a rated lift opens on Percentile.
  Future<void> lift(
    BuildContext context,
    String id, {
    bool fromStrength = false,
  }) => _push(
    context,
    (context) => LiftScreen(
      state: model.state,
      id: id,
      now: model.now,
      apply: model.apply,
      female: model.prefs.bodyFemale,
      birthYear: model.prefs.birthYear,
      initialView: fromStrength && NormLift.of(id) != null ? 2 : 0,
      onBack: () => Navigator.of(context).maybePop(),
      onOpen: (step) => lift(context, step),
      onStrength: () => strength(context),
    ),
  );

  /// Strength: the total's percentile among lifters like you, and each
  /// rated lift's.
  Future<void> strength(BuildContext context) => _push(
    context,
    (context) => StrengthPage(
      state: model.state,
      now: model.now,
      apply: model.apply,
      female: model.prefs.bodyFemale,
      birthYear: model.prefs.birthYear,
      onBack: () => Navigator.of(context).maybePop(),
      onBirthYear: (year) => model.changeSettings((p) => p.birthYear = year),
      onOpen: (id) => lift(context, id, fromStrength: true),
    ),
  );

  /// Every weigh-in, with the 7-day average.
  Future<void> bodyWeight(BuildContext context) => _push(
    context,
    (context) => BodyWeightScreen(
      state: model.state,
      now: model.now,
      apply: model.apply,
      onBack: () => Navigator.of(context).maybePop(),
    ),
  );

  Widget _gone(BuildContext context) {
    final route = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted && (route?.isCurrent ?? false)) {
        Navigator.of(context).maybePop();
      }
    });
    return const SizedBox.expand();
  }

  /// Writes [events], which define one routine, and opens its page, in
  /// place of the page it was copied from when [replace].
  Future<void> _define(
    BuildContext context,
    List<Event> events, {
    bool replace = false,
  }) async {
    final id = events.whereType<StretchRoutineDefine>().firstOrNull?.routine;
    final written = await model.apply(events);
    if (id != null && written.isNotEmpty && context.mounted) {
      await _routine(context, id, replace: replace);
    }
  }

  Future<void> _routine(
    BuildContext context,
    String key, {
    bool replace = false,
  }) => _push(context, (context) {
    final routine = StretchRoutines.all(
      model.state,
      model.now().date,
    ).where((r) => r.key == key).firstOrNull;
    if (routine == null) {
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && (route?.isCurrent ?? false)) {
          Navigator.of(context).maybePop();
        }
      });
      return const SizedBox.expand();
    }
    return StretchRoutineScreen(
      routine: routine,
      onBack: () => Navigator.of(context).maybePop(),
      onStart: () => _player(context, routine),
      onDuplicate: () => _define(
        context,
        duplicateStretchRoutine(model.state, routine),
        replace: true,
      ),
      onEdit: (edit) => model.apply(edit.events(model.state, routine.id)),
    );
  }, replace: replace);

  Future<void> _player(BuildContext context, StretchRoutine routine) {
    final coach = coachOf(model.prefs);
    return _push(
      context,
      (context) => StretchPlayerScreen(
        routine: routine,
        coach: coach,
        now: model.now,
        onBack: () => Navigator.of(context).pop(),
        onFinish: (logged) {
          model.apply([logged]);
          Navigator.of(context).pop();
        },
        onLeave: (logged) => model.apply([logged]),
      ),
    );
  }
}
