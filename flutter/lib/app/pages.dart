import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../account/account_model.dart';
import '../account/account_rows.dart';
import '../account/account_tab.dart';
import '../account/account_ui.dart';
import '../account/gym_pass.dart';
import '../account/gym_pass_ui.dart';
import '../account/landmarks.dart';
import '../account/lifts.dart';
import '../account/progress_camera.dart';
import '../account/progress_photos.dart';
import '../account/timelapse.dart';
import '../cardio/cardio_math.dart';
import '../cardio/cardio_screen.dart';
import '../account/social_model.dart';
import '../engine/norms.dart';
import '../exercises/body_weight_screen.dart';
import '../exercises/exercises_screen.dart';
import '../exercises/lift_screen.dart';
import '../exercises/row_zoom.dart';
import '../onboarding/profile.dart';
import '../strength_ui/strength_screen.dart';
import '../food/classifier.dart';
import '../food/food_log.dart';
import '../food/gallery.dart';
import '../food/open_food_facts.dart';
import '../food/scanner.dart';
import '../food_ui/food_screen.dart';
import '../food_ui/meal_sheet.dart';
import '../food_ui/photos.dart';
import '../history/history_screen.dart';
import '../log/app_state.dart';
import '../log/commands.dart';
import '../log/picks.dart';
import '../platform/share.dart';
import '../log/events.dart';
import '../log/time.dart';
import '../log/water.dart';
import '../platform/features.dart';
import '../remind/habit.dart';
import '../settings/prefs.dart';
import '../settings/store.dart';
import '../settings_ui/rows.dart';
import '../settings_ui/settings_nav.dart';
import '../settings_ui/settings_screen.dart' show SettingsPage;
import '../social/friend_screen.dart';
import '../social/social_screen.dart';
import '../social/social_sheets.dart';
import '../stretch/stretch_coach.dart';
import '../stretch/stretch_routine.dart';
import '../stretch/stretch_writes.dart';
import '../stretch_ui/device_coach.dart';
import '../stretch_ui/player_screen.dart';
import '../stretch_ui/routine_screen.dart';
import '../stretch_ui/stretch_screen.dart';
import '../ui/components.dart';
import '../ui/pick_time.dart';
import '../ui/ripple_route.dart';
import '../ui/theme.dart';
import '../water/water_screen.dart';
import '../workout/flow.dart';
import '../workout/upcoming.dart';
import 'app_model.dart';

/// The stretch player's voice and taps, from the Stretching settings.
typedef CoachOf = StretchCoach Function(Prefs prefs);

StretchCoach deviceCoach(Prefs prefs) => DeviceCoach(
  sound: prefs.stretchSound,
  haptics: prefs.stretchHaptics,
  voice: prefs.coachVoice,
);

/// What the food page needs beyond the log: the meal photos, the camera and
/// picker, the photo guesses, the barcode lookup, the in-app camera (null
/// where there is none), the food memory that [learn] teaches and [forget]
/// trims, and the gallery the photos live in (null where they live in the
/// app).
typedef FoodKit = ({
  FoodLog food,
  Gallery? gallery,
  PhotoSource photos,
  Guesses guesses,
  Future<Lookup> Function(String barcode) lookup,
  Lens? lens,
  void Function(File photo, FoodEstimate est)? learn,
  void Function(List<String> photos)? forget,
});

/// Meals in a folder under the system's temp folder, the system picker, no
/// guesses and every barcode offline: the food page of the demo, and of
/// tests that bring no kit.
FoodKit tempFoods() => (
  food: FoodLog(
    DirShelf(Directory('${Directory.systemTemp.path}/repsilon-food')),
    const CopyPhotoWriter(),
  ),
  gallery: null,
  photos: PickerPhotos(),
  guesses: (_) async => const <Prediction>[],
  lookup: (_) async => const Offline(),
  lens: null,
  learn: null,
  forget: null,
);

/// What Account keeps on this phone beside the log: the gym pass,
/// the progress photos' album, the gallery they live in (null where they
/// live in the app), the camera and picker, the in-app camera that
/// lines a progress photo up with the last (null where there is none), the
/// scanner, the gallery a timelapse is saved to and what makes one to send
/// (null where there is none),
/// what places a timelapse photo's points (null where there is none),
/// and the screen held bright while the pass shows.
typedef AccountKit = ({
  PassStore pass,
  PhotoAlbum album,
  Gallery? gallery,
  PhotoSource photos,
  Future<ScanResult> Function(List<String> formats) scan,
  Future<void> Function(TimelapseVideo video)? saveVideo,
  Future<File> Function(TimelapseVideo video)? makeVideo,
  Lens? lens,
  FindLandmarks? findLandmarks,
  Future<void> Function(bool on) brighten,
});

/// A pass held in memory and photos under the system's temp folder, with
/// no gallery and no screen to brighten: the demo's, and tests' that bring
/// no kit.
AccountKit tempAccountKit() => (
  pass: PassStore(MemoryStore()),
  album: PhotoAlbum(
    FoodLog(
      DirShelf(Directory('${Directory.systemTemp.path}/repsilon-progress')),
      const CopyPhotoWriter(),
    ),
    File('${Directory.systemTemp.path}/repsilon-progress/$categoriesFile'),
  ),
  gallery: null,
  photos: PickerPhotos(),
  scan: Scanner.scan,
  saveVideo: null,
  makeVideo: null,
  lens: null,
  findLandmarks: null,
  brighten: (_) async {},
);

/// The tabs' screens, and the screens pushed over them:
/// each pushed one slides in from the trailing edge and back out, or grows
/// from a Track bubble and shrinks back into it, is rebuilt
/// whenever [model] or the [account] changes, and writes through
/// `AppModel.apply`.
final class Pages {
  Pages(
    this.model,
    this.coachOf, {
    this.account,
    this.showUndo,
    FoodKit? foods,
    AccountKit? kept,
  }) : foods = foods ?? tempFoods(),
       kept = kept ?? tempAccountKit();

  final AppModel model;
  final CoachOf coachOf;
  final AccountModel? account;

  /// Offers in the shell's undo bar what a page closes with.
  final ValueChanged<(String, List<Event> Function(AppState))>? showUndo;
  final FoodKit foods;
  final AccountKit kept;

  /// Settings and every page under it.
  late final settings = SettingsNav(
    model,
    _push,
    account: account == null ? null : _slot(account!),
  );

  late final Listenable _changes = Listenable.merge([
    model,
    kept.pass,
    kept.album.photos,
    kept.album,
    ?account,
    ?account?.social,
  ]);

  /// Settings' Account row and page, as `ui/Account.kt` fills them.
  AccountSlot _slot(AccountModel a) => (
    value: () => switch (a.ui) {
      AccountUi(signedIn: false) => null,
      AccountUi(backup: BackupState.expired) => 'Sign in again',
      AccountUi(backup: BackupState(problem: true)) => 'Check backup',
      final ui => ui.email ?? ui.name ?? '',
    },
    problem: () => a.ui.signedIn && a.ui.backup.problem,
    rows: (context, show) => [_accountRows(a, show)],
  );

  /// Who is signed in, the backup and its actions, asking in [show]'s sheet.
  Widget _accountRows(AccountModel a, ShowSheet show) => AccountRows(
    ui: a.ui,
    started: model.state.started,
    onSignIn: a.signIn,
    onSignOut: a.signOut,
    onBackUp: a.backUp,
    onAsk: (ask) => show(
      (_) => AccountSheet(
        ask,
        onCancel: () => show(null),
        onConfirm: () {
          show(null);
          switch (ask) {
            case AccountAsk.restore:
              a.restore();
            case AccountAsk.usePhone:
              a.keepPhone();
            case AccountAsk.deleteBackup:
              a.deleteBackup();
            case AccountAsk.deleteAccount:
              a.deleteAccount();
          }
        },
      ),
    ),
    onClose: () => scheduleMicrotask(a.clearNotice),
  );

  /// The Account tab, rebuilt as the log, the account or Social changes;
  /// the first time it shows signed in it reads each friend's lifts
  /// ([SocialModel.compare]).
  Widget accountTab() => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final a = account;
      if (a != null) scheduleMicrotask(a.social.compare);
      return SheetHost(
        builder: (context, show) => AccountTab(
          ui: a?.ui,
          signIn: [if (a != null && !a.ui.signedIn) _accountRows(a, show)],
          onAccount: () => settings.page(context, SettingsPage.account),
          state: model.state,
          female: model.prefs.bodyFemale,
          birthYear: model.prefs.birthYear,
          today: model.now().date,
          onLift: (id) => lift(context, id, fromStrength: true),
          onStrength: () => strength(context),
          friends: a == null || !hasGoogleSignIn
              ? null
              : [
                  if (a.ui.signedIn)
                    for (final f in [
                      ...?a.social.ui.circle?.friends.take(
                        SocialModel.compareCap,
                      ),
                    ])
                      (
                        id: f.id,
                        name: f.name,
                        lifts: a.social.ui.compared[f.id],
                      ),
                ],
          onFriend: (id) => friend(context, id),
          onCompare: () async {
            if (!a!.ui.signedIn) await a.signIn();
            if (a.ui.signedIn && context.mounted) await social(context);
          },
          passes: kept.pass.passes,
          lastPass: kept.pass.lastId,
          onPassShown: kept.pass.shown,
          onPass: (p) => pass(context, start: p.id),
          onPasses: () => passes(context),
          onAddPass: () => editPass(context),
          photos: kept.album.shots
              .where((m) => !kept.album.missing(m.file))
              .length,
          hiddenPhotos: kept.album.hidden(),
          onPhotos: () => progress(context),
        ),
      );
    },
  );

  /// Every gym pass, from the Account tab.
  Future<void> passes(BuildContext context) => _push(
    context,
    (context) => PassListScreen(
      passes: kept.pass.passes,
      onShow: (p) => pass(context, start: p.id),
      onAdd: () => editPass(context),
      onMove: kept.pass.move,
      onRemove: (p) => kept.pass.remove(p.id),
      onBack: () => Navigator.of(context).maybePop(),
    ),
  );

  /// The gym passes full screen, on [start] or else the pass shown last,
  /// which may have been on the lock screen; bright and kept on until it
  /// closes.
  Future<void> pass(BuildContext context, {String? start}) async {
    final store = kept.pass;
    if (start != null) await store.shown(start);
    await store.reload();
    if (!context.mounted) return;
    final first = store.last?.id;
    return _push(context, (context) {
      final all = store.passes;
      if (all.isEmpty) return null;
      return PassScreen(
        all,
        start: first,
        brighten: kept.brighten,
        onShown: store.shown,
        onBack: () => Navigator.of(context).maybePop(),
        onEdit: (p) => editPass(context, p.id),
      );
    });
  }

  /// Adding a gym pass, or changing or removing the one with [id].
  Future<void> editPass(BuildContext context, [String? id]) =>
      _push(context, (context) {
        void back() => Navigator.of(context).maybePop();
        final editing = kept.pass.passes.where((p) => p.id == id).firstOrNull;
        return PassEditScreen(
          pass: editing,
          scan: () => kept.scan([for (final f in PassFormat.values) f.name]),
          onSave: (p) {
            kept.pass.save(p);
            back();
          },
          onRemove: () {
            if (editing != null) kept.pass.remove(editing.id);
            back();
          },
          onBack: back,
        );
      });

  /// Progress photos, from the Account tab.
  Future<void> progress(BuildContext context) => _pushPhotos(
    context,
    (context) => ProgressScreen(
      album: kept.album,
      gallery: kept.gallery,
      source: kept.photos,
      now: model.now,
      saveVideo: kept.saveVideo,
      makeVideo: kept.makeVideo,
      send: shareFile,
      lens: kept.lens,
      findLandmarks: kept.findLandmarks,
      onBack: () => Navigator.of(context).maybePop(),
    ),
  );

  /// Social, pushed from the Account tab with a Back over its title row.
  Future<void> social(BuildContext context) => _push(context, (context) {
    final a = account!;
    final s = a.social;
    return SheetHost(
      builder: (context, show) => Stack(
        children: [
          SocialScreen(
            account: a.ui,
            ui: s.ui,
            shown: true,
            onShow: s.load,
            onSignIn: a.signIn,
            onSetName: s.setName,
            onAsk: (ask) {
              s.clearNotice();
              show((_) => _socialSheet(s, ask, show));
            },
            onCancel: s.remove,
            onOpen: (id) => friend(context, id),
            onShare: (code) => share(shareText(code)),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top,
            left: Space.lg,
            right: Space.lg,
            child: NavRow(onBack: () => Navigator.of(context).maybePop()),
          ),
        ],
      ),
    );
  });

  /// A friend's page, from a row on Social.
  Future<void> friend(BuildContext context, String id) =>
      _push(context, (context) {
        final a = account!;
        final s = a.social;
        void back() => Navigator.of(context).maybePop();
        return SheetHost(
          builder: (context, show) => FriendScreen(
            account: a.ui,
            ui: s.ui,
            id: id,
            mine: Lifts.rows(model.state, model.now()),
            offsetOf: model.offsetOf,
            onBack: back,
            onLoad: () => s.openFriend(id),
            onAsk: (ask) {
              s.clearNotice();
              show((_) => _socialSheet(s, ask, show, onRemoved: back));
            },
            onSignIn: a.signIn,
          ),
        );
      });

  /// Social's sheets on the account's model: Add and Rename stay open on a
  /// failure, showing why, and close once they succeed.
  Widget _socialSheet(
    SocialModel s,
    SocialAsk ask,
    ShowSheet show, {
    VoidCallback? onRemoved,
  }) {
    void close() {
      show(null);
      s.clearNotice();
    }

    return SocialSheetContent(
      ask: ask,
      ui: s.ui,
      onClose: close,
      onSend: (code) async {
        if (await s.request(code)) close();
      },
      onRename: (name) async {
        if (await s.setName(name)) close();
      },
      onAccept: (x) {
        close();
        s.accept(x);
      },
      onRemove: (x) {
        close();
        onRemoved?.call();
        s.remove(x.id);
      },
      onDecline: (x) {
        close();
        s.remove(x.id);
      },
    );
  }

  var _waiting = false;

  /// [_push] for a page of photos, once they are first listed; taps while it
  /// waits open it once, and the food widget's tap opens Food instead.
  Future<void> _pushPhotos(
    BuildContext context,
    WidgetBuilder page, {
    String? name,
    Offset? from,
  }) async {
    if (_waiting) return;
    if (model.photosRead case final reading?) {
      _waiting = true;
      await reading;
      _waiting = false;
      if (!context.mounted) {
        shootFood.value = null;
        return;
      }
      if (shootFood.value != null && name != foodName) return food(context);
    }
    return _push(context, page, name: name, from: from);
  }

  Future<void> _push(
    BuildContext context,
    Widget? Function(BuildContext context) page, {
    bool replace = false,
    String? name,
    GlobalKey? row,
    Offset? from,
  }) {
    Widget built(BuildContext context, _, _) => ColoredBox(
      color: RepsilonTheme.of(context).bg,
      child: ListenableBuilder(
        listenable: _changes,
        builder: (context, _) {
          final shown = page(context);
          if (shown == null) _gone(context);
          return LastLook(child: shown);
        },
      ),
    );
    final settings = RouteSettings(name: name);
    final route = row != null
        ? RowZoomRoute(
            context: context,
            row: row,
            settings: settings,
            pageBuilder: built,
          )
        : from == null
        ? PushRoute<void>(
            forward: Motion.of(context, Motion.sheetIn),
            reverse: Motion.of(context, Motion.sheetOut),
            cut: replace,
            settings: settings,
            pageBuilder: built,
          )
        : RippleRoute<void>(
            center: from,
            forward: Motion.of(context, Motion.rippleIn),
            reverse: Motion.of(context, Motion.rippleOut),
            settings: settings,
            pageBuilder: built,
          );
    final nav = Navigator.of(context);
    return replace ? nav.pushReplacement(route) : nav.push(route);
  }

  /// The workout page's route name.
  static const workoutName = 'workout';

  /// The workout in progress. With [start] it starts the next workout as it
  /// opens, light where a weight is missing; from the Track menu it
  /// grows [from] that bubble. [onLeave] runs as it closes.
  Future<void> workout(
    BuildContext context, {
    Offset? from,
    bool start = false,
    VoidCallback? onLeave,
  }) => _push(
    context,
    name: workoutName,
    from: from,
    (context) => WorkoutFlow(
      state: model.state,
      prefs: model.prefs,
      alarms: model.alarms,
      now: model.now,
      onEvents: model.apply,
      stillLifting: () => model.stillLifting,
      onKeepGoing: model.keepGoing,
      start: start,
      onBack: () => Navigator.of(context).maybePop(),
      onLeave: onLeave,
    ),
  );

  /// Home's Upcoming: the next workout in full, then the ones after it.
  Future<void> upcoming(BuildContext context) => _push(
    context,
    (context) => UpcomingScreen(
      state: model.state,
      today: model.now().date,
      plates: model.prefs.plates,
      onBack: () => Navigator.of(context).maybePop(),
      onUseSuggestion: (ex, w) =>
          model.apply(Commands.editWeight(model.state, ex, w)),
    ),
  );

  /// The cardio page's route name.
  static const cardioName = 'cardio';

  /// True asks the cardio page for its stop sheet, once, as [shootFood] asks
  /// the food page for its camera.
  final stopCardio = ValueNotifier(false);

  /// What the cardio page's sheet holds, not saved yet.
  CardioDraft? _cardioDraft;

  /// The Workout tab's Cardio part.
  Future<void> cardio(BuildContext context, {Offset? from}) => _push(
    context,
    name: cardioName,
    from: from,
    (context) => CardioScreen(
      state: model.state,
      now: model.now,
      apply: model.apply,
      alarms: model.alarms,
      pickTime: (at) => pickTime(context, at),
      goalMin: model.prefs.cardioGoalMin,
      lifting: model.state.active != null,
      onLifting: () => workout(context),
      stop: stopCardio,
      draft: _cardioDraft,
      onDraft: (d) => _cardioDraft = d,
      onBack: () => Navigator.of(context).maybePop(),
      onLeaveUndo: showUndo,
    ),
  );

  /// Home's Stretching: every routine, each with its own page.
  Future<void> stretching(BuildContext context, {Offset? from}) => _push(
    context,
    from: from,
    (context) => StretchScreen(
      state: model.state,
      today: model.now().date,
      defaultId: defaultRoutine(model.prefs.stretchRoutineChosen, model.state),
      usual:
          model.prefs.stretchRoutineChosen == null &&
          usualRoutine(model.state) != null,
      onBack: () => Navigator.of(context).maybePop(),
      onStart: (r) => _player(context, r),
      onOpen: (r) => _routine(context, r.key),
      onNewRoutine: (name) => _define(
        context,
        Commands.newStretchRoutine(model.state, name, const []),
      ),
    ),
  );

  /// The water pace's start and hours on [day].
  ({int wakeSec, int hours}) _pace(Day day) {
    final wake = rebuildHabits(
      model.state,
      const [],
      model.offsetOf,
    ).predictedWakeTime(day);
    return WaterLog.paceHours(
      model.state,
      day,
      wakeSec: wake.hour * 3600 + wake.minute * 60,
      fromMin: model.prefs.waterFromMinutes,
      untilMin: model.prefs.waterUntilMinutes,
    );
  }

  /// The cup set by hand, else the one the user logs most, and whether it
  /// is that learned one.
  ({int ml, bool usual}) cup() {
    final usual = WaterLog.usualCupMl(model.state, model.now().date);
    return switch (model.prefs.waterCupSetMl) {
      final ml? => (ml: ml, usual: false),
      null => (ml: usual ?? WaterLog.defaultCupMl, usual: usual != null),
    };
  }

  /// Home's Water: today's cup and log.
  Future<void> water(BuildContext context) => _push(context, (context) {
    final today = model.now().date;
    final prefs = model.prefs;
    final cup = this.cup();
    final pace = _pace(today);
    return WaterScreen(
      state: model.state,
      day: today,
      today: today,
      now: model.now,
      apply: model.apply,
      goalMl: WaterLog.goalMl(model.state, today, prefs.waterGoalOverrideMl),
      cupMl: cup.ml,
      cupUsual: cup.usual,
      onBack: () => Navigator.of(context).maybePop(),
      onCupSize: (ml) => model.changeSettings((p) => p.waterCupMl = ml),
      pace: prefs.waterReminder,
      wakeSec: pace.wakeSec,
      activeHours: pace.hours,
    );
  });

  /// The food page's route name.
  static const foodName = 'food';

  /// Asks the food page for its camera or its scanner, once: the page open
  /// now or the next to open sets it back to null.
  final shootFood = ValueNotifier<FoodShoot?>(null);

  /// Home's Meals and Track's Food: the day's water, packaged food and
  /// meals.
  Future<void> food(BuildContext context, {Offset? from}) =>
      _pushPhotos(context, name: foodName, from: from, (context) {
        final prefs = model.prefs;
        final kit = foods;
        final cup = this.cup();
        final pace = _pace(model.now().date);
        return FoodScreen(
          state: model.state,
          now: model.now,
          apply: model.apply,
          food: kit.food,
          gallery: kit.gallery,
          photos: kit.photos,
          guesses: kit.guesses,
          pickTime: (at) => pickTime(context, at),
          lookup: kit.lookup,
          lens: kit.lens,
          shoot: shootFood,
          learn: kit.learn,
          forget: kit.forget,
          scanNoticeSeen: prefs.scanNoticeSeen,
          onScanNoticeSeen: () =>
              model.changeSettings((p) => p.scanNoticeSeen = true),
          waterGoalOverrideMl: prefs.waterGoalOverrideMl,
          cupMl: cup.ml,
          cupUsual: cup.usual,
          onCupSize: (ml) => model.changeSettings((p) => p.waterCupMl = ml),
          pace: prefs.waterReminder,
          wakeSec: pace.wakeSec,
          activeHours: pace.hours,
          onBack: () => Navigator.of(context).maybePop(),
        );
      });

  /// The Progress tab: History's Week, Month and All; a workout opens its
  /// page and a lift its own. [pickTime] asks for a clock time.
  Widget history(BuildContext context, PickTime pickTime) => HistoryScreen(
    state: model.state,
    now: model.now,
    apply: model.apply,
    pickTime: pickTime,
    meals: model.meals ?? const [],
    onOpen: (id) => session(context, id, pickTime),
    onExercise: (id) => lift(context, id),
  );

  /// One finished workout, until it is gone.
  Future<void> session(BuildContext context, String id, PickTime pickTime) =>
      _push(context, (context) {
        final s =
            model.state.sessions.where((s) => s.id == id).firstOrNull ??
            model.state.oneOffs[id];
        if (s == null) return null;
        return SessionScreen(
          state: model.state,
          session: s,
          apply: model.apply,
          pickTime: pickTime,
          onBack: () => Navigator.of(context).maybePop(),
          onExercise: (ex) => lift(context, ex),
          today: model.now().date,
        );
      });

  final _rows = <String, GlobalKey>{};

  /// The Exercises tab over [state], or the log's: the library, body
  /// weight and each lift's page.
  Widget exercises(BuildContext context, [AppState? state]) => ExercisesScreen(
    state: state ?? model.state,
    now: model.now,
    female: model.prefs.bodyFemale,
    birthYear: model.prefs.birthYear,
    rowKey: (id) => _rows.putIfAbsent(id, GlobalKey.new),
    onOpen: (id) => lift(context, id, row: _rows[id]),
    onBodyWeight: () => bodyWeight(context),
    onStrength: () => strength(context),
    mapOpen: model.prefs.muscleMapOpen,
    onMapOpen: (v) => model.prefs.muscleMapOpen = v,
  );

  /// One exercise's page; from Strength, a rated lift opens on Percentile.
  Future<void> lift(
    BuildContext context,
    String id, {
    GlobalKey? row,
    bool fromStrength = false,
  }) => _push(
    context,
    row: row,
    (context) => LiftScreen(
      state: model.state,
      id: id,
      now: model.now,
      apply: model.apply,
      female: model.prefs.bodyFemale,
      birthYear: model.prefs.birthYear,
      initialView: fromStrength && NormLift.of(id) != null ? 2 : 0,
      onBack: () => Navigator.of(context).maybePop(),
      onStrength: () => strength(context),
      onBody: model.prefs.profileBody || !model.prefs.profileDue
          ? null
          : () => settings.push(context, (_) => ProfileBodyPage(model: model)),
      onNewSplit: () => settings.buildProgram(context),
    ),
  );

  /// Strength: the total's percentile among lifters like you, and each
  /// rated lift's.
  Future<void> strength(BuildContext context) => _push(
    context,
    (context) => StrengthScreen(
      state: model.state,
      female: model.prefs.bodyFemale,
      birthYear: model.prefs.birthYear,
      today: model.now().date,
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

  void _gone(BuildContext context) {
    final route = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted && (route?.isCurrent ?? false)) {
        Navigator.of(context).maybePop();
      }
    });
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
    if (routine == null) return null;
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
        onLeave: (logged) => model.apply([logged]),
      ),
    );
  }
}
