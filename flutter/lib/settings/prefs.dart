import 'dart:math' as math;
import 'dart:async';
import 'dart:convert';

import '../log/time.dart';
import '../engine/plates.dart';
import '../engine/program.dart';
import '../log/predict.dart';
import '../log/water.dart';
import '../stretch/coach_lines.dart';
import 'store.dart';

enum Mode {
  light('Light'),
  dark('Dark'),
  system('System');

  const Mode(this.id);
  final String id;
}

enum Tint {
  iris('Iris'),
  graphite('Graphite'),
  pine('Pine');

  const Tint(this.id);
  final String id;
}

/// Saved themes that are gone and became Pine; any other unknown one reads as
/// the default.
const _nowPine = {'Green', 'Teal', 'Orange'};

typedef Theme = ({Mode mode, Tint tint});

typedef Steps = ({int min, int max, int step});

/// What a stepper's minus and plus set, held inside the range.
extension Stepping on Steps {
  int less(int v) => (v - step).clamp(min, max);
  int more(int v) => (v + step).clamp(min, max);
}

/// The Kotlin type of each key the `gzclp` file may hold, as the legacy
/// channel tags it. `theme`, `laptop_theme`, `cardio_mode` and
/// `water_goal_ml` are older keys the carry-over turns into current ones.
final gzclpTypes = <String, String>{
  'mode': 'String',
  'tint': 'String',
  for (final tier in Prefs.restDefaults.keys) 'rest_$tier': 'Int',
  'folder_uri': 'String',
  'last_sync': 'Long',
  'last_sync_error': 'String',
  'rest_end': 'Long',
  'rest_total': 'Int',
  'rest_label': 'String',
  'warmups': 'Boolean',
  'show_plates': 'Boolean',
  'plate_bar': 'Int',
  for (final size in Plates.sizes) 'plate_pairs_${Plates.label(size)}': 'Int',
  'body_female': 'Boolean',
  'birth_year': 'Int',
  'body_build': 'String',
  'weigh_in_reminder': 'Boolean',
  'weigh_in_minutes': 'Int',
  'workout_mode': 'Int',
  'cardio_goal_min': 'Int',
  'auto_adapt_weights': 'Boolean',
  'save_to_gallery': 'Boolean',
  'water_goal_override_ml': 'Int',
  'water_cup_ml': 'Int',
  'water_reminder': 'Boolean',
  'water_reminded_millis': 'Long',
  'meal_reminder': 'Boolean',
  'scan_notice_seen': 'Boolean',
  'stretch_reminder': 'Boolean',
  'stretch_reminder_minutes': 'Int',
  'stretch_sound': 'Boolean',
  'stretch_haptics': 'Boolean',
  'stretch_routine': 'String',
  'onboarding': 'String',
  'theme': 'String',
  'laptop_theme': 'String',
  'cardio_mode': 'Boolean',
  'water_goal_ml': 'Int',
};

const accountTypes = <String, String>{
  'session': 'String',
  'expired': 'Boolean',
  'backup': 'String',
  'backupSeq': 'Long',
  'lastBackup': 'Long',
  'autoBackup': 'Boolean',
  'backupWaitUntil': 'Long',
  'liftsFull': 'Boolean',
  'liftsSent': 'String',
  'socialSentTo': 'String',
};

const celebrationTypes = <String, String>{'milestone': 'String'};

T _get<T>(PrefStore p, String key, T fallback) => switch (p[key]) {
  final T v => v,
  _ => fallback,
};

void _set(PrefStore p, String key, Object? v) => unawaited(p.put(key, v));

/// Device-local settings, the Kotlin app's `Prefs` key for key. Program data
/// never lives here; it lives in the log.
final class Prefs {
  Prefs(this._p);

  final PrefStore _p;

  static const onboarded = 'done';
  static const defaultTheme = (mode: Mode.dark, tint: Tint.iris);
  static const restDefaults = {
    't1': 180,
    't2': 120,
    't3': 60,
    'cycle': 90,
    'custom': 120,
  };
  static const builds = ['athletic', 'bodybuilder', 'normal'];

  static const restSteps = (min: 15, max: 600, step: 15);
  static const plateBarSteps = (min: 5, max: 100, step: 5);
  static const platePairSteps = (min: 0, max: 20, step: 1);
  static const cardioGoalSteps = (min: 15, max: 20 * 60, step: 15);
  static const waterGoalSteps = (min: 500, max: 8000, step: 100);
  static const waterCupSteps = (
    min: WaterLog.cupMinMl,
    max: WaterLog.cupMaxMl,
    step: WaterLog.cupStepMl,
  );
  static const minutesOfDay = (min: 0, max: 24 * 60 - 1, step: 1);
  static const workoutModes = (min: 0, max: 2, step: 1);

  /// Birth years from 90 to 13 years before [thisYear].
  static Steps birthYears(int thisYear) =>
      (min: thisYear - 90, max: thisYear - 13, step: 1);

  Theme get theme => (
    mode: Mode.values.firstWhere(
      (m) => m.id == _p['mode'],
      orElse: () => defaultTheme.mode,
    ),
    tint: Tint.values.firstWhere(
      (t) => t.id == _p['tint'],
      orElse: () =>
          _nowPine.contains(_p['tint']) ? Tint.pine : defaultTheme.tint,
    ),
  );
  set theme(Theme v) {
    _set(_p, 'mode', v.mode.id);
    _set(_p, 'tint', v.tint.id);
  }

  int rest(String tier) => _get(_p, 'rest_$tier', restDefaults[tier]!);
  void setRest(String tier, int sec) => _set(_p, 'rest_$tier', sec);

  /// The rest set by hand for a tier id or a custom band key
  /// (`Rests.bandKey`); null while it is left on its default.
  int? restByHand(String key) => _get<int?>(_p, 'rest_$key', null);

  String? get folderUri => _get<String?>(_p, 'folder_uri', null);
  set folderUri(String? v) => _set(_p, 'folder_uri', v);

  int get lastSyncMillis => _get(_p, 'last_sync', 0);
  set lastSyncMillis(int v) => _set(_p, 'last_sync', v);

  String? get lastSyncError => _get<String?>(_p, 'last_sync_error', null);
  set lastSyncError(String? v) => _set(_p, 'last_sync_error', v);

  int get restEndMillis => _get(_p, 'rest_end', 0);
  set restEndMillis(int v) => _set(_p, 'rest_end', v);

  int get restTotalSec => _get(_p, 'rest_total', 0);
  set restTotalSec(int v) => _set(_p, 'rest_total', v);

  String get restLabel => _get(_p, 'rest_label', '');
  set restLabel(String v) => _set(_p, 'rest_label', v);

  /// Whether a rest that runs out buzzes through the "Rest over"
  /// notification. The Flutter app's own setting.
  bool get restAlerts => _get(_p, 'rest_alerts', true);
  set restAlerts(bool v) => _set(_p, 'rest_alerts', v);

  /// Whether the open workout page keeps the screen on while no rest runs.
  bool get keepScreenOn => _get(_p, 'keep_screen_on', true);
  set keepScreenOn(bool v) => _set(_p, 'keep_screen_on', v);

  /// Whether the first rest already asked to allow notifications.
  bool get restAsked => _get(_p, 'rest_asked', false);
  set restAsked(bool v) => _set(_p, 'rest_asked', v);

  /// The JSON stored under [key]; null when it cannot be read.
  Object? _json(String key) {
    try {
      return jsonDecode(_get(_p, key, ''));
    } on FormatException {
      return null;
    }
  }

  /// The list stored under [key]; a value that cannot be read counts as empty.
  List<Object?> _list(String key) => switch (_json(key)) {
    final List<Object?> rows => rows,
    _ => const [],
  };

  /// The rows [key] holds for [workout], kept for one workout at a time.
  List<Object?> _rows(String key, String workout) => switch (_list(key)) {
    [final String id, ...final rows] when id == workout => rows,
    _ => const [],
  };

  static final _tiers = Tier.values.asNameMap();

  /// The weight each first set of a new lift was logged at when its workout
  /// asked how it felt, by workout and exercise; gone once the app closes.
  final rated = <(String, String), int>{};

  /// The answers given in [workout].
  Efforts efforts(String workout) => {
    for (final row in _rows('efforts', workout))
      if (row case [
        final String ex,
        final String tier,
        final int set,
        final int weight,
      ])
        if (_tiers[tier] case final t?) (ex, t, set): weight,
  };
  void setEfforts(String workout, Efforts v) => _set(
    _p,
    'efforts',
    jsonEncode([
      workout,
      for (final MapEntry(key: (ex, tier, set), value: weight) in v.entries)
        [ex, tier.name, set, weight],
    ]),
  );

  /// The exercises of [workout] whose warm-ups are checked off.
  Set<(String, Tier)> warmed(String workout) => {
    for (final row in _rows('warmed', workout))
      if (row case [final String ex, final String tier])
        if (_tiers[tier] case final t?) (ex, t),
  };

  void setWarmed(String workout, Set<(String, Tier)> v) => _set(
    _p,
    'warmed',
    jsonEncode([
      workout,
      for (final (ex, tier) in v) [ex, tier.name],
    ]),
  );

  /// The sets of the open workout logged from its notification, each named by
  /// `noticeMark`.
  List<String> get noticeSets => [..._list('notice_sets').whereType<String>()];
  set noticeSets(List<String> v) => _set(_p, 'notice_sets', jsonEncode(v));

  bool get warmups => _get(_p, 'warmups', true);
  set warmups(bool v) => _set(_p, 'warmups', v);

  bool get showPlates => _get(_p, 'show_plates', true);
  set showPlates(bool v) => _set(_p, 'show_plates', v);

  Plates get plates => Plates(
    bar: _get(_p, 'plate_bar', 45),
    pairs: {
      for (final size in Plates.sizes)
        size: _get(
          _p,
          'plate_pairs_${Plates.label(size)}',
          Plates.defaults[size]!,
        ),
    },
  );
  set plates(Plates v) {
    _set(_p, 'plate_bar', v.bar);
    for (final MapEntry(key: size, value: n) in v.pairs.entries) {
      _set(_p, 'plate_pairs_${Plates.label(size)}', n);
    }
  }

  bool get bodyFemale => _get(_p, 'body_female', false);
  set bodyFemale(bool v) => _set(_p, 'body_female', v);

  /// The gender chosen by hand; null while [bodyFemale] is only the default.
  bool? get bodyFemaleSet => _get<bool?>(_p, 'body_female', null);

  int? get birthYear => switch (_get(_p, 'birth_year', 0)) {
    final y when y > 0 => y,
    _ => null,
  };
  set birthYear(int? v) => _set(_p, 'birth_year', v ?? 0);

  String get bodyBuild => _get(_p, 'body_build', 'athletic');
  set bodyBuild(String v) => _set(_p, 'body_build', v);

  /// The build chosen by hand; null while [bodyBuild] is only the default.
  String? get bodyBuildSet => _get<String?>(_p, 'body_build', null);

  /// What the user trains for, a `BodyGoal` id; null until chosen.
  String? get bodyGoal => switch (_get(_p, 'body_goal', '')) {
    '' => null,
    final g => g,
  };
  set bodyGoal(String? v) => _set(_p, 'body_goal', v ?? '');

  /// The setup's level, a `Level` name; null until chosen.
  String? get level => switch (_get(_p, 'level', '')) {
    '' => null,
    final l => l,
  };
  set level(String? v) => _set(_p, 'level', v ?? '');

  /// The setup's time a week, a `WeekTime` name; null until chosen.
  String? get weekTime => switch (_get(_p, 'week_time', '')) {
    '' => null,
    final t => t,
  };
  set weekTime(String? v) => _set(_p, 'week_time', v ?? '');

  /// Where the setup's user trains, a `Place` name; null until chosen.
  String? get place => switch (_get(_p, 'place', '')) {
    '' => null,
    final t => t,
  };
  set place(String? v) => _set(_p, 'place', v ?? '');

  /// The setup's own log lines, written to the log only once the setup
  /// ends; empty when there are none.
  String get setupDraft => _get(_p, 'setup_draft', '');
  set setupDraft(String v) => _set(_p, 'setup_draft', v);

  /// The setup's starting weights and typed 5RMs; empty for none, or for a
  /// stored value that cannot be read.
  Map<String, Object?> get setupWeights => switch (_json('setup_weights')) {
    final Map<String, Object?> m => m,
    _ => const {},
  };
  set setupWeights(Map<String, Object?> v) =>
      _set(_p, 'setup_weights', v.isEmpty ? '' : jsonEncode(v));

  /// The step the setup was left on, which Home's "Finish setup" card
  /// resumes; null when there is none to finish.
  String? get setupLeft => switch (_get(_p, 'setup_left', '')) {
    '' => null,
    final t => t,
  };
  set setupLeft(String? v) => _set(_p, 'setup_left', v ?? '');

  /// The lifts whose form a noob's workout has opened once.
  Set<String> get formSeen => {
    for (final id in _get(_p, 'form_seen', '').split(','))
      if (id.isNotEmpty) id,
  };
  set formSeen(Set<String> v) => _set(_p, 'form_seen', v.join(','));

  /// Whether a number has shown once that a drag turns it.
  bool get wheelHinted => _get(_p, 'wheel_hinted', false);
  set wheelHinted(bool v) => _set(_p, 'wheel_hinted', v);

  /// The day the setup ended, which Home's "First 30 days" card counts
  /// from; null before it or once the card is put away.
  String? get firstMonth => switch (_get(_p, 'first_month', '')) {
    '' => null,
    final d => d,
  };
  set firstMonth(String? v) => _set(_p, 'first_month', v ?? '');

  /// Whether Your body, which left the setup, was asked.
  bool get profileBody => _get(_p, 'profile_body', false);
  set profileBody(bool v) => _set(_p, 'profile_body', v);

  /// Whether Reminders, which left the setup, was asked.
  bool get profileReminders => _get(_p, 'profile_reminders', false);
  set profileReminders(bool v) => _set(_p, 'profile_reminders', v);

  /// Whether this version's setup ended here, so what left it is still to
  /// ask; an install set up before it answered them there.
  bool get profileDue => _get(_p, 'profile_due', false);
  set profileDue(bool v) => _set(_p, 'profile_due', v);

  /// Whether Home's "Finish your profile" card was put away.
  bool get profileClosed => _get(_p, 'profile_closed', false);
  set profileClosed(bool v) => _set(_p, 'profile_closed', v);

  /// Whether Weigh-in and Meals start off, as on an install that began
  /// with no log and no reminder set; an older install keeps them on.
  bool get remindersStartOff => _get(_p, 'reminders_start_off', false);

  /// Marks a fresh install, whose reminders all start off, when no
  /// reminder was ever set.
  void startRemindersOff() {
    if (_p['weigh_in_reminder'] == null && _p['meal_reminder'] == null) {
      _set(_p, 'reminders_start_off', true);
    }
  }

  bool get weighInReminder => _get(_p, 'weigh_in_reminder', !remindersStartOff);
  set weighInReminder(bool v) => _set(_p, 'weigh_in_reminder', v);

  int get weighInMinutes => _get(_p, 'weigh_in_minutes', 7 * 60);
  set weighInMinutes(int v) => _set(_p, 'weigh_in_minutes', v);

  int get workoutMode => _get(_p, 'workout_mode', 0);
  set workoutMode(int v) => _set(_p, 'workout_mode', v);

  static const cardioGoalDefault = 150;

  int get cardioGoalMin => _get(_p, 'cardio_goal_min', cardioGoalDefault);
  set cardioGoalMin(int v) => _set(_p, 'cardio_goal_min', v);

  bool get autoAdaptWeights => _get(_p, 'auto_adapt_weights', false);
  set autoAdaptWeights(bool v) => _set(_p, 'auto_adapt_weights', v);

  int? get waterGoalOverrideMl =>
      switch (_get(_p, 'water_goal_override_ml', 0)) {
        final ml when ml > 0 => ml,
        _ => null,
      };
  set waterGoalOverrideMl(int? v) => _set(_p, 'water_goal_override_ml', v ?? 0);

  int get waterCupMl => _get(_p, 'water_cup_ml', 250);
  set waterCupMl(int v) => _set(_p, 'water_cup_ml', v);

  /// The cup size set by hand, null while the app learns it.
  int? get waterCupSetMl => _get<int?>(_p, 'water_cup_ml', null);

  /// When water starts and stops counting toward the pace, set by hand in
  /// minutes after midnight; null while the app learns it.
  int? get waterFromMinutes => _get<int?>(_p, 'water_from_minutes', null);
  set waterFromMinutes(int? v) => _set(_p, 'water_from_minutes', v);

  int? get waterUntilMinutes => _get<int?>(_p, 'water_until_minutes', null);
  set waterUntilMinutes(int? v) => _set(_p, 'water_until_minutes', v);

  /// A meal's reminder time set by hand, in minutes after midnight, by
  /// `MealGroup.name`; null while the app learns it.
  int? mealMinutes(String group) =>
      _get<int?>(_p, 'meal_${group}_minutes', null);
  void setMealMinutes(String group, int? v) =>
      _set(_p, 'meal_${group}_minutes', v);

  /// The newest meals as last read, only for the room Home keeps for them
  /// while it opens.
  List<Stamp> get lastMeals => [
    for (final t in _get(_p, 'last_meals', '').split(' ')) ?Stamp.tryParse(t),
  ];
  set lastMeals(List<Stamp> v) => _set(
    _p,
    'last_meals',
    [for (final t in v.skip(math.max(0, v.length - 100))) t.format()].join(' '),
  );

  bool get waterReminder => _get(_p, 'water_reminder', false);
  set waterReminder(bool v) => _set(_p, 'water_reminder', v);

  int get waterRemindedMillis => _get(_p, 'water_reminded_millis', 0);
  set waterRemindedMillis(int v) => _set(_p, 'water_reminded_millis', v);

  bool get mealReminder => _get(_p, 'meal_reminder', !remindersStartOff);
  set mealReminder(bool v) => _set(_p, 'meal_reminder', v);

  bool get scanNoticeSeen => _get(_p, 'scan_notice_seen', false);
  set scanNoticeSeen(bool v) => _set(_p, 'scan_notice_seen', v);

  bool get stretchReminder => _get(_p, 'stretch_reminder', false);
  set stretchReminder(bool v) => _set(_p, 'stretch_reminder', v);

  bool get workoutReminder => _get(_p, 'workout_reminder', false);
  set workoutReminder(bool v) => _set(_p, 'workout_reminder', v);

  int get workoutReminderMinutes =>
      _get(_p, 'workout_reminder_minutes', 17 * 60);
  set workoutReminderMinutes(int v) => _set(_p, 'workout_reminder_minutes', v);

  /// Whether a reminder's time was set by hand, which the learned time never
  /// moves: its key is only ever written by the time picker.
  bool get workoutReminderSetByHand => _p['workout_reminder_minutes'] != null;
  bool get weighInSetByHand => _p['weigh_in_minutes'] != null;
  bool get stretchReminderSetByHand => _p['stretch_reminder_minutes'] != null;

  int get stretchReminderMinutes =>
      _get(_p, 'stretch_reminder_minutes', 20 * 60);
  set stretchReminderMinutes(int v) => _set(_p, 'stretch_reminder_minutes', v);

  bool get stretchSound => _get(_p, 'stretch_sound', false);
  set stretchSound(bool v) => _set(_p, 'stretch_sound', v);

  bool get stretchHaptics => _get(_p, 'stretch_haptics', true);
  set stretchHaptics(bool v) => _set(_p, 'stretch_haptics', v);

  /// The stretch coach's voice. The Flutter app's own
  /// setting: the Kotlin app has none.
  CoachVoice get coachVoice =>
      CoachVoice.of(_get(_p, 'coach_voice', CoachVoice.brian.name));
  set coachVoice(CoachVoice v) => _set(_p, 'coach_voice', v.name);

  String get stretchRoutine => _get(_p, 'stretch_routine', 'after_workout');
  set stretchRoutine(String v) => _set(_p, 'stretch_routine', v);

  /// The routine chosen in Settings, null until one is.
  String? get stretchRoutineChosen =>
      _get<String?>(_p, 'stretch_routine', null);

  /// Whether the app plays haptics at all. The Flutter app's own setting:
  /// the Kotlin app has none.
  bool get haptics => _get(_p, 'haptics', true);
  set haptics(bool v) => _set(_p, 'haptics', v);

  /// Whether the Quick log notification shows. The Flutter app's own
  /// setting: the Kotlin app has none.
  bool get quickLog => _get(_p, 'quick_log', false);
  set quickLog(bool v) => _set(_p, 'quick_log', v);

  /// The Past year card's view, by its name; the Flutter app's own setting.
  String get yearView => _get(_p, 'year_view', 'lifting');
  set yearView(String v) => _set(_p, 'year_view', v);

  /// Whether the Exercises tab's muscle map was left open; the Flutter app's
  /// own setting.
  bool get muscleMapOpen => _get(_p, 'muscle_map_open', false);
  set muscleMapOpen(bool v) => _set(_p, 'muscle_map_open', v);

  /// Null until the first launch decides, a step's name while the first-run
  /// setup runs, and [onboarded] once it is over.
  String? get onboarding => _get<String?>(_p, 'onboarding', null);
  set onboarding(String? v) => _set(_p, 'onboarding', v);
}

/// Who is signed in and how far backup got, the Kotlin `account` file. The
/// session is the Supabase session's JSON, carried as it is.
final class AccountPrefs {
  AccountPrefs(this._p);

  final PrefStore _p;

  String? get session => _get<String?>(_p, 'session', null);
  bool get expired => _get(_p, 'expired', false);
  String? get backup => _get<String?>(_p, 'backup', null);
  int get backupSeq => _get(_p, 'backupSeq', 0);
  int get lastBackup => _get(_p, 'lastBackup', 0);
  bool get autoBackup => _get(_p, 'autoBackup', true);
  int get backupWaitUntil => _get(_p, 'backupWaitUntil', 0);
  bool get liftsFull => _get(_p, 'liftsFull', false);
  String? get liftsSent => _get<String?>(_p, 'liftsSent', null);
  String? get socialSentTo => _get<String?>(_p, 'socialSentTo', null);

  Future<void> clear() => _p.clear();
}

/// The last streak milestone played, as `DATE:DAYS`.
final class CelebrationPrefs {
  CelebrationPrefs(this._p);

  final PrefStore _p;

  String? get milestone => _get<String?>(_p, 'milestone', null);
  set milestone(String? v) => _set(_p, 'milestone', v);
}
