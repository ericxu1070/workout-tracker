import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Tab, TabBar;

import 'account/account_model.dart';
import 'account/gym_pass.dart';
import 'account/landmarks.dart';
import 'account/linked_shelf.dart';
import 'account/pose.dart';
import 'account/progress_camera.dart';
import 'account/progress_photos.dart';
import 'account/supabase.dart';
import 'account/timelapse.dart';
import 'app/app_model.dart';
import 'app/mirror.dart';
import 'app/pages.dart';
import 'app/shell_nav.dart';
import 'app/startup.dart';
import 'app/track_menu.dart';
import 'app/workout_bar.dart';
import 'demo/play_data.dart';
import 'exercises/exercises_ahead.dart';
import 'exercises/weigh_in.dart';
import 'food/classifier.dart';
import 'food/food_log.dart';
import 'food/gallery.dart';
import 'food/food_memory.dart';
import 'food/open_food_facts.dart';
import 'food/photos_shelf.dart';
import 'food/scanner.dart';
import 'food_ui/food_screen.dart' show FoodShoot;
import 'food_ui/photos.dart';
import 'history/deletes.dart';
import 'home/first_month.dart';
import 'home/home_screen.dart';
import 'home/year_activity.dart' show YearView;
import 'log/commands.dart';
import 'log/events.dart';
import 'log/streak.dart';
import 'log/app_state.dart';
import 'log/time.dart';
import 'log/water.dart';
import 'onboarding/onboarding.dart';
import 'onboarding/onboarding_screen.dart';
import 'onboarding/profile.dart';
import 'platform/alarms.dart';
import 'platform/app_name.dart';
import 'platform/fake_alarms.dart';
import 'platform/home_widgets.dart';
import 'platform/screen.dart';
import 'settings/prefs.dart';
import 'settings/store.dart';
import 'settings_ui/appearance.dart';
import 'ui/celebration.dart';
import 'ui/components.dart';
import 'ui/icons.dart';
import 'ui/pick_time.dart';
import 'ui/sheets.dart';
import 'ui/theme.dart';
import 'water/water_screen.dart' show Apply;
import 'workout/top_sets.dart' show TopSetsSheet;
import 'workout/pickers.dart' show QuickLogSheet;

final _phone = Platform.isAndroid || Platform.isIOS;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  appName = appNameIn(await rootBundle.loadString('app.properties'));
  final android = Platform.isAndroid;
  final (stores, (dir, package, passes)) = await openStores(
    () => (
      filesDir(),
      _phone
          ? filesChannel.invokeMethod<String>('packageName')
          : Future<String?>.value(),
      openFile(passFile),
    ).wait,
  );
  final gallery = _phone ? Gallery(filesChannel, galleryRootOf(package)) : null;
  if (android && gallery != null) {
    await moveIntoGallery(
      gallery,
      food: Directory('${dir.path}/food'),
      progress: Directory('${dir.path}/$progressFolder'),
      firstCategory: firstCategory,
      scratch: _scratch,
    ).onError((_, _) => (moved: 0, kept: 0, folded: 0));
  }
  final foods = deviceFoods(dir, gallery, package);
  final pass = PassStore(passes);
  final kept = deviceAccountKit(dir, pass, gallery);
  if (_phone) {
    void widgets() => unawaited(showPassesOnWidgets(pass.passes));
    pass.addListener(widgets);
    widgets();
  }
  final model = await startApp(
    stores: stores,
    dir: dir,
    alarms: _phone ? const ChannelAlarms() : FakeAlarms(),
    folder: android ? const ChannelSyncFolder() : null,
    food: foods.food,
  );
  ExercisesAhead.install = await _install();
  ExercisesAhead.on = true;
  Onboarding.playData = playDataAllowed(package);
  listPhotos(
    model,
    shown: WidgetsBinding.instance.waitUntilFirstFrameRasterized,
    food: foods.food,
    album: kept.album.photos,
  );
  runApp(
    Repsilon(
      model: model,
      account: accountOf(model, stores.account, httpTransport),
      celebrations: Celebrations(CelebrationPrefs(stores.celebrations)),
      foods: foods,
      kept: kept,
      loadPlayData: Onboarding.playData
          ? () => loadPlayData(
              model,
              meals: foods.food,
              album: kept.album,
              pass: pass,
            )
          : null,
    ),
  );
}

/// Account's own things on the phone: [pass], the progress photos
/// in [gallery]'s [Gallery.body], a folder per category, those picked from
/// the gallery linked or copied into [dir]'s `progress` folder,
/// or without a gallery in [dir]'s `progress` folder, with their
/// categories' order in
/// [dir]'s `progress` folder, the camera and picker, the in-app camera, the
/// scanner, the gallery, where a timelapse is encoded to an mp4
/// (`Timelapse.kt`, `Timelapse.swift`), and the screen's brightness.
AccountKit deviceAccountKit(Directory dir, PassStore pass, Gallery? gallery) =>
    (
      pass: pass,
      album: PhotoAlbum(
        FoodLog(
          gallery == null
              ? DirShelf(Directory('${dir.path}/$progressFolder'))
              : Platform.isIOS
              ? LinkedShelf(
                  PhotosShelf(
                    gallery,
                    gallery.body,
                    DirShelf(Directory('${dir.path}/$progressFolder')),
                    deep: true,
                  ),
                  gallery,
                  copies: DirShelf(Directory('${dir.path}/picked/copies')),
                  shown: Directory('${dir.path}/picked/linked'),
                  file: File('${dir.path}/picked/$linksFile'),
                )
              : LinkedShelf(
                  GalleryShelf(gallery, gallery.body, _scratch, deep: true),
                  gallery,
                  copies: DirShelf(
                    Directory('${dir.path}/$progressFolder/$copiesFolder'),
                  ),
                  shown: Directory('${dir.path}/$progressFolder/$linkedFolder'),
                  file: File('${dir.path}/$progressFolder/$linksFile'),
                ),
          _phone
              ? const ShrinkPhotoWriter(filesChannel)
              : const CopyPhotoWriter(),
        ),
        File('${dir.path}/$progressFolder/$categoriesFile'),
      ),
      gallery: gallery,
      photos: PickerPhotos(),
      scan: Scanner.scan,
      saveVideo: _phone
          ? (v) => filesChannel.invokeMethod<String>('saveTimelapse', {
              ..._timelapse(v),
              'folder': gallery!.videos,
            })
          : null,
      makeVideo: _phone
          ? (v) async => File(
              (await filesChannel.invokeMethod<String>(
                'makeTimelapse',
                _timelapse(v),
              ))!,
            )
          : null,
      lens: _phone ? PluginLens() : null,
      findLandmarks: Platform.isIOS ? visionLandmarks : findLandmarks,
      brighten: brighten,
    );

Map<String, Object?> _timelapse(TimelapseVideo v) => {
  'photos': [for (final f in v.photos) f.path],
  'dates': v.dates,
  'slotMs': v.slot.inMilliseconds,
  'fade': v.fade,
  'aligns': [
    for (final a in v.aligns)
      if (a == null) null else [a.a, a.b, a.dx, a.dy],
  ],
};

/// The app's version, as the Kotlin build's `VERSION_NAME`.
const appVersion = String.fromEnvironment('VERSION_NAME', defaultValue: '2.0');

/// Differs after every install or update of the app, which [appVersion] does
/// not: iOS gives each a new folder.
Future<String> _install() async {
  if (Platform.isAndroid) {
    return '${await filesChannel.invokeMethod<int>('updatedAt')}';
  }
  final app = File(Platform.resolvedExecutable).parent;
  final code = File('${app.path}/Frameworks/App.framework/App');
  final at = (await code.stat()).modified.millisecondsSinceEpoch;
  return '${app.parent.uri.pathSegments.reversed.skip(1).first}-$at';
}

/// Where a photo is written before it goes into the gallery.
Directory get _scratch => Directory('${Directory.systemTemp.path}/gallery');

/// The food page on the phone (`AppModel.kt`): meal photos in [gallery]'s
/// [Gallery.meals], or without one in [dir]'s `food` folder, the camera and
/// picker, the in-app camera, the model's guesses after the food
/// memory's, which a confirmed photo teaches, and Open Food Facts. The model
/// loads the first time a photo needs it.
FoodKit deviceFoods(Directory dir, Gallery? gallery, String? package) {
  final memory = FoodMemory(File('${dir.path}/food-memory.bin'));
  Future<Classifier?>? model;
  Future<Classifier?> loaded() => model ??= Classifier.load();
  return (
    food: FoodLog(
      gallery == null
          ? DirShelf(Directory('${dir.path}/food'))
          : Platform.isIOS
          ? PhotosShelf(
              gallery,
              gallery.meals,
              DirShelf(Directory('${dir.path}/food')),
            )
          : GalleryShelf(gallery, gallery.meals, _scratch),
      _phone ? const ShrinkPhotoWriter(filesChannel) : const CopyPhotoWriter(),
    ),
    gallery: gallery,
    photos: PickerPhotos(),
    guesses: (photo) async =>
        await (await loaded())?.guesses(photo, memory) ?? const [],
    lookup: (barcode) => OpenFoodFacts.lookup(barcode, '$package/$appVersion'),
    lens: _phone ? PluginLens() : null,
    learn: (photo, est) async {
      final look = await (await loaded())?.embed(photo);
      if (look == null) return;
      memory.remember(
        photo.uri.pathSegments.last,
        est.label,
        est.kcalLow,
        est.kcalHigh,
        look,
      );
    },
    forget: memory.forget,
  );
}

/// The account over [model]'s log, as `AppModel.kt` makes it: its backup
/// reads the log, and a restore replaces it. A build without a server is
/// signed out over an empty store, so a session kept in [prefs] stays there
/// and nothing is sent.
AccountModel accountOf(AppModel model, PrefStore prefs, Transport send) {
  final project = Project.current;
  return AccountModel(
    prefs: project.exists ? prefs : MemoryStore(),
    api: Supabase(project.url, project.key, send),
    bytes: model.bytes,
    state: () => model.state,
    restoreLog: model.restoreText,
    now: model.now,
    offsetOf: model.offsetOf,
  );
}

/// `Network.kt`'s channel: `available` each time a default network does.
const networkChannel = MethodChannel('dev.gzclp.tracker/network');

/// The app: Home, Progress, Exercises and Account under the tab bar, each
/// kept as it was left once opened, and the Track button's menu between
/// them. Back on the shell closes the Track menu, then returns to Home from
/// another tab, then leaves. The first-run setup shows instead while it
/// runs. A tapped notification opens what it names: the Log weight sheet
/// over Home once the log has started, the stop sheet over a running cardio
/// session, or the workout in progress. Without a [model] it runs over
/// [lines], or the demo log, at [now]; without an [account], signed out
/// over settings held in memory; without [foods], over [tempFoods].
/// Celebrations play over every screen, and [coachOf] voices the stretch
/// player. [loadPlayData], in a debug or playtest build only, offers the
/// play history on the first setup step.
class Repsilon extends StatefulWidget {
  const Repsilon({
    super.key,
    this.model,
    this.account,
    this.now,
    this.lines,
    this.celebrations,
    this.coachOf = deviceCoach,
    this.foods,
    this.kept,
    this.loadPlayData,
  });

  final AppModel? model;
  final AccountModel? account;
  final Stamp? now;
  final List<String>? lines;
  final Celebrations? celebrations;
  final CoachOf coachOf;
  final FoodKit? foods;
  final AccountKit? kept;
  final Future<bool> Function()? loadPlayData;

  @override
  State<Repsilon> createState() => _RepsilonState();
}

class _RepsilonState extends State<Repsilon>
    with PendingUndo, Deletes<Repsilon>, WeighIns<Repsilon> {
  late final model = widget.model ?? AppModel.memory(widget.now!, widget.lines);
  late final account =
      widget.account ??
      accountOf(
        model,
        MemoryStore(),
        (_, _, _, _) async => const Reply(503, ''),
      );
  late final celebrations = widget.celebrations ?? Celebrations();
  late final pages = Pages(
    model,
    widget.coachOf,
    account: account,
    showUndo: showUndo,
    foods: widget.foods,
    kept: widget.kept,
  );
  late final onboarding = Onboarding(
    model.prefs,
    hasLog: model.state.started,
    log: StepLog(model.beside(StepLog.name)),
  );
  late final AppLifecycleListener _lifecycle;
  var _tab = Tab.home;
  final _opened = {Tab.home};
  Tab? _painting;
  final _track = ValueNotifier(false);
  final _undoBar = GlobalKey();
  var _undoRoom = 0.0;
  final _nav = GlobalKey<NavigatorState>();
  NoticeAction? _action;

  /// When each cup tapped outside the app and not logged yet was tapped.
  final _cups = <Stamp>[];

  /// Whether the undo bar stands over the page or sheet that covers the shell.
  var _undoOver = false;

  /// Whether Log weight opened over a page or a sheet.
  var _weighInOver = false;
  _Log? _log;
  _Log? _lastLog;
  var _logs = 0;
  var _changes = 0;

  ShellNav get _place => ShellNav(_tab, track: _track.value, opened: _opened);

  void _go(ShellNav next) {
    _track.value = next.track;
    if (next.tab == _tab) return;
    if (_tab == Tab.account) account.clearNotice();
    setState(() {
      _tab = next.tab;
      _opened.addAll(next.opened);
    });
  }

  void _select(Tab t) => _go(_place.select(t));

  /// Builds Exercises hidden once its steps are first done, then paints it
  /// for one frame nearly transparent, so its first open has nothing left
  /// to work out or draw for the first time.
  Future<void> _prepared() async {
    bool unbuilt() =>
        mounted &&
        ExercisesAhead.prepared.value != null &&
        !_opened.contains(Tab.exercises);
    if (!unbuilt()) return;
    await ExercisesAhead.quiet();
    if (!unbuilt()) return;
    setState(() => _opened.add(Tab.exercises));
    await WidgetsBinding.instance.endOfFrame;
    await ExercisesAhead.quiet();
    if (!mounted || _tab == Tab.exercises) return;
    setState(() => _painting = Tab.exercises);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) setState(() => _painting = null);
  }

  void _measureUndo() {
    final h = _undoBar.currentContext?.size?.height ?? 0;
    final room = h > 0 ? h + Space.sm : 0.0;
    if (mounted && room != _undoRoom) setState(() => _undoRoom = room);
  }

  void _back() => _go(_place.back());

  /// The workout page, which lands on Home as it closes.
  Future<void> _workout(
    BuildContext context, {
    Offset? from,
    bool start = false,
  }) => pages.workout(
    context,
    from: from,
    start: start,
    onLeave: () => _select(Tab.home),
  );

  /// The open workout, or the next one started, with a setup left before its
  /// end written first.
  Future<void> _startWorkout(BuildContext context) async {
    await SetupDraft.flush(model);
    if (context.mounted) await _workout(context, start: true);
  }

  /// The Track menu's bubbles, left to right: a swap is one line here.
  /// Workout blooms Quick log, Program and Top sets while no workout runs
  /// and the program has started; otherwise it opens the workout page,
  /// starting the next workout when none runs. Workouts start only here,
  /// from Home's Start workout and from the app icon's.
  /// Quick log and Top sets open their sheet over the tab shown.
  List<TrackOption> _trackOptions(BuildContext context) {
    final s = model.state;
    void workout(Offset at, {bool start = false}) =>
        _workout(context, from: at, start: start);
    final bloom = s.started && s.active == null;
    return [
      TrackOption(
        'Cardio',
        Glyph.cardio,
        (at) => pages.cardio(context, from: at),
      ),
      TrackOption(
        'Stretch',
        Glyph.stretch,
        (at) => pages.stretching(context, from: at),
      ),
      TrackOption(
        'Workout',
        Glyph.dumbbell,
        (at) => workout(at, start: s.active == null),
        more: bloom
            ? [
                TrackOption(
                  'Quick log',
                  Glyph.zap,
                  (_) => _openLog(_Log.quick),
                  grows: false,
                ),
                TrackOption(
                  'Program',
                  Glyph.dumbbell,
                  (at) => workout(at, start: true),
                ),
                TrackOption(
                  'Top sets',
                  Glyph.trophy,
                  (_) => _openLog(_Log.top),
                  grows: false,
                ),
              ]
            : const [],
      ),
      TrackOption(
        'Food',
        Glyph.utensils,
        (at) => pages.food(context, from: at),
        rest: (label: 'Log your usual cup of water', run: _logCup),
      ),
      TrackOption('Weight', Glyph.weight, (_) => _logWeight(), grows: false),
    ];
  }

  void _openLog(_Log l) => setState(() {
    _log = _lastLog = l;
    _logs++;
  });

  /// Closes the Quick log or Top sets sheet; a top-sets session it left
  /// with no line logged is discarded, as Cancel discards it.
  void _closeLog() {
    final a = model.state.active;
    if (_log == _Log.top && a != null && !a.clock && a.sets.isEmpty) {
      model.apply(Commands.endTop(model.state, model.now(), 0));
    }
    setState(() => _log = null);
  }

  @override
  void showUndo(
    (String, List<Event> Function(AppState)) undo, {
    VoidCallback? again,
  }) {
    _undoOver = _weighInOver && weighInOnTop;
    super.showUndo(undo, again: again);
  }

  /// Whether a page or a sheet covers the shell.
  bool get _covered =>
      _nav.currentState!.canPop() || Sheet.anyOpen || deleting != null;

  void _logWeight() {
    if (!weighInOnTop) _weighInOver = _covered;
    openWeighInOver(_nav.currentState!);
  }

  Future<void> _logCup([Stamp? tapped]) async {
    final ml = pages.cup().ml;
    final at = tapped ?? model.now();
    final written = await model.applyNext(
      (state) => WaterLog.logWater(state, ml, at),
      at,
    );
    if (!mounted) return;
    for (final e in written) {
      if (e.event case WaterLogged(:final id)) {
        showUndo((
          'Logged ${WaterLog.formatVolume(ml)}',
          (_) => WaterLog.clearWater(id),
        ));
        _undoOver = _covered;
      }
    }
  }

  Future<void> _quickLog(
    String name,
    int sets,
    int reps,
    int? weight,
    int? right,
  ) => quickLog(
    (state) => Commands.quickLog(
      state,
      name,
      sets,
      reps,
      weight,
      model.now(),
      right: right,
    ),
  );

  Widget _logLayer() => Positioned.fill(
    child: Sheet(
      visible: _log != null,
      onDismiss: _closeLog,
      children: [
        switch (_log ?? _lastLog) {
          _Log.quick => QuickLogSheet(
            key: ValueKey(_logs),
            state: model.state,
            now: model.now(),
            onClose: _closeLog,
            onLog: (name, sets, reps, weight, right) {
              _closeLog();
              _quickLog(name, sets, reps, weight, right);
            },
          ),
          _Log.top => TopSetsSheet(
            key: ValueKey(_logs),
            state: model.state,
            plates: model.prefs.plates,
            now: model.now,
            apply: model.apply,
            onClose: _closeLog,
          ),
          null => const SizedBox.shrink(),
        },
      ],
    ),
  );

  @override
  AppState get deleteState => model.state;

  @override
  Apply get deleteApply => model.apply;

  @override
  Stamp Function() get weighInNow => model.now;

  Future<void> _takeAction() async {
    while (true) {
      final taken = await model.alarms.takeAction();
      if (taken == null) break;
      if (taken == NoticeAction.logWater) {
        _cups.add(model.now());
      } else if (taken != NoticeAction.startWorkout ||
          onboarding.step == null) {
        _action = taken;
      }
    }
    if (mounted) _act();
  }

  void _act() {
    final action = _action;
    final nav = _nav.currentState;
    if (nav == null || onboarding.step != null) return;
    final cups = [..._cups];
    _cups.clear();
    if (cups.isNotEmpty) _track.value = false;
    for (final at in cups) {
      unawaited(_logCup(at));
    }
    if (action == null) return;
    if (action == NoticeAction.logWeight && !model.state.started) return;
    _action = null;
    final page = switch (action) {
      NoticeAction.openWorkout ||
      NoticeAction.startWorkout => Pages.workoutName,
      NoticeAction.logFood || NoticeAction.scanFood => Pages.foodName,
      NoticeAction.stopCardio => Pages.cardioName,
      _ => null,
    };
    var there = false;
    // A page or sheet that Back would not simply close may hold something not
    // saved, so it stays and the tap opens over it.
    nav.popUntil((r) {
      there = page != null && r.settings.name == page;
      return there ||
          r.isFirst ||
          r.settings.name != pickTimeName &&
              r.popDisposition == RoutePopDisposition.doNotPop;
    });
    if (noticeTab(action) case final t?) _select(t);
    switch (action) {
      case NoticeAction.logWeight:
        _logWeight();
      case NoticeAction.logFood || NoticeAction.scanFood:
        pages.shootFood.value = action == NoticeAction.logFood
            ? FoodShoot.photo
            : FoodShoot.barcode;
        if (!there) unawaited(pages.food(nav.context));
      case NoticeAction.openPass:
        unawaited(
          pages.kept.pass.passes.isEmpty
              ? pages.editPass(nav.context)
              : pages.pass(nav.context),
        );
      case NoticeAction.stopCardio when model.state.cardioActive != null:
        pages.stopCardio.value = true;
        if (!there) unawaited(pages.cardio(nav.context));
      case NoticeAction.openWorkout when !there && model.state.active != null:
        unawaited(_workout(nav.context));
      case NoticeAction.startWorkout when !there:
        unawaited(_startWorkout(nav.context));
      case _:
    }
  }

  @override
  void initState() {
    super.initState();
    ExercisesAhead.prepared.addListener(_prepared);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        model.resumed();
        account.refresh();
        unawaited(pages.foods.food.load());
        unawaited(pages.kept.album.photos.load());
        unawaited(pages.kept.pass.reload());
        pages.settings.refreshAllowed();
        setState(() {});
        _milestone();
        unawaited(_takeAction());
      },
    );
    model
      ..addListener(_changed)
      ..addListener(_milestone)
      ..addListener(_act);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeAction());
    model.appended = account.backupLater;
    networkChannel.setMethodCallHandler((call) async {
      if (call.method == 'available') account.networkReturned();
    });
    alarmsChannel.setMethodCallHandler((call) async {
      if (call.method == 'action') await _takeAction();
      if (call.method == 'tap') await model.noticeTap(call.arguments as String);
    });
    account.refresh();
    _milestone();
  }

  /// Queues the streak's milestone if it just reached one: after every
  /// write and meal, and as the app opens.
  void _milestone() {
    if (model.meals case final meals?) {
      celebrations.streak(streak(model.state, meals, model.now().date));
    }
  }

  @override
  void dispose() {
    networkChannel.setMethodCallHandler(null);
    alarmsChannel.setMethodCallHandler(null);
    ExercisesAhead.prepared.removeListener(_prepared);
    model.appended = null;
    model
      ..removeListener(_changed)
      ..removeListener(_milestone)
      ..removeListener(_act);
    _lifecycle.dispose();
    _track.dispose();
    if (widget.account == null) account.dispose();
    super.dispose();
  }

  /// The room the workout bar takes over the tab bar: while a workout
  /// is open and the keyboard is down.
  double _barRoom(BuildContext context) =>
      model.state.active != null && MediaQuery.viewInsetsOf(context).bottom == 0
      ? Sizes.tabBar + Space.sm
      : 0;

  /// The workout bar's room and the fade over it, which the screens leave
  /// clear so nothing ends under the fade.
  double _fadedRoom(BuildContext context) => switch (_barRoom(context)) {
    0 => 0,
    final room => room + Glass.scrollEdge,
  };

  /// [page], which a screen reader does not reach while the Track menu shows a
  /// still picture of it.
  Widget _behindTrack(Widget page) => ValueListenableBuilder(
    valueListenable: _track,
    builder: (context, open, child) =>
        ExcludeSemantics(excluding: open, child: child),
    child: page,
  );

  /// [screen] with the workout bar's and the undo bar's room added under it
  /// while they show.
  Widget _aboveUndo(BuildContext context, Widget screen) {
    final m = MediaQuery.of(context);
    return MediaQuery(
      data: m.copyWith(
        padding: m.padding.copyWith(
          bottom: m.padding.bottom + _fadedRoom(context) + _undoRoom,
        ),
      ),
      child: screen,
    );
  }

  /// [screen] made for a pushed page, padded to clear the floating tab bar.
  Widget _underBar(BuildContext context, Widget screen) {
    final m = MediaQuery.of(context);
    return MediaQuery(
      data: m.copyWith(
        padding: m.padding.copyWith(bottom: TabFrame.space(context)),
      ),
      child: screen,
    );
  }

  /// Home's "Finish your profile" card while any of it is open.
  Widget? _profile(BuildContext context) {
    final items = ProfileItem.open(model);
    if (items.isEmpty || model.prefs.profileClosed) return null;
    return ProfileCard(
      items: items,
      onOpen: (item) => openProfile(context, pages.settings, item, _logWeight),
      onClose: () => model.changeSettings((p) => p.profileClosed = true),
    );
  }

  Widget? _firstMonth(Stamp now) {
    final from = model.prefs.firstMonth;
    if (from == null) return null;
    final at = firstMonth(model.state, Day.parse(from), now.date);
    if (at == null) return null;
    return FirstMonthCard(
      at,
      perWeek: model.state.workoutsAWeek,
      onClose: () => model.changeSettings((p) => p.firstMonth = null),
    );
  }

  void _changed() => _changes++;

  /// What [t]'s screen shows beyond what it listens to itself. Home counts
  /// time as it passes: by the minute while something runs, else by the hour.
  /// Exercises keeps its own screen while hidden ([ExercisesTab]).
  Object _inputs(Tab t) {
    final now = model.now();
    final s = model.state;
    final running = s.active != null || s.cardioActive != null;
    return (
      _changes,
      now.date,
      onboarding.paused,
      switch (t) {
        Tab.home => now.epochSecond ~/ (running ? 60 : 3600),
        Tab.exercises => t == _tab,
        _ => null,
      },
    );
  }

  Widget _screen(BuildContext context, Tab t, Stamp now) => switch (t) {
    Tab.home => HomeScreen(
      state: model.state,
      now: now,
      meals: model.meals,
      lastMeals: model.meals ?? model.prefs.lastMeals,
      waterGoalMl: WaterLog.goalMl(
        model.state,
        now.date,
        model.prefs.waterGoalOverrideMl,
      ),
      female: model.prefs.bodyFemale,
      yearView:
          YearView.values.asNameMap()[model.prefs.yearView] ?? YearView.lifting,
      onYearView: (v) => model.prefs.yearView = v.name,
      onStart: (start) async {
        if (!start && model.state.active == null) {
          return _go(_place.toggleTrack());
        }
        await _startWorkout(context);
      },
      onWeighIn: _logWeight,
      setup: onboarding.paused == null
          ? null
          : FinishSetupCard(
              onOpen: () => setState(onboarding.reopen),
              onClose: () async {
                onboarding.dismiss();
                await SetupDraft.flush(model);
                if (mounted) setState(() {});
              },
            ),
      firstMonth: _firstMonth(now),
      profile: _profile(context),
      onWater: () => pages.water(context),
      onMeals: () => pages.food(context),
      onStretching: () => pages.stretching(context),
      onCardio: () => pages.cardio(context),
      onSettings: () => pages.settings.open(context),
      onQuickLog: _quickLog,
      onUpcoming: () => pages.upcoming(context),
      onExercise: (id) => pages.lift(context, id),
      coach: () => widget.coachOf(model.prefs),
    ),
    Tab.progress => _underBar(
      context,
      pages.history(context, (at) => pickTime(context, at)),
    ),
    Tab.exercises => _underBar(
      context,
      ExercisesTab(
        shown: t == _tab,
        state: model.state,
        inputs: (model.prefs.bodyFemale, model.prefs.birthYear, now.date),
        build: (state) => pages.exercises(context, state),
      ),
    ),
    Tab.account => pages.accountTab(),
  };

  Widget _shell(BuildContext context) => ValueListenableBuilder(
    valueListenable: _track,
    builder: (context, _, child) =>
        _ShellBack(claim: _place.claimsBack, onBack: _back, child: child!),
    child: Stack(
      children: [
        Positioned.fill(
          child: TrackMenu(
            open: _track,
            lift: _barRoom(context) + _undoRoom,
            options: _trackOptions(context),
            tab: _tab,
            builder: (context, hold) => TabFrame(
              tab: _tab,
              onSelect: _select,
              onTrack: () => _go(_place.toggleTrack()),
              hold: hold,
              onSettings: () => pages.settings.open(context),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  for (final t in Tab.values)
                    if (_opened.contains(t))
                      Offstage(
                        key: ValueKey(t),
                        offstage: t != _tab && t != _painting,
                        child: Opacity(
                          opacity: t == _painting ? 1 / 255 : 1,
                          child: IgnorePointer(
                            ignoring: t == _painting,
                            child: ExcludeSemantics(
                              excluding: t == _painting,
                              child: TickerMode(
                                enabled: t == _tab,
                                child: ExcludeFocus(
                                  excluding: t != _tab,
                                  child: _behindTrack(
                                    _aboveUndo(
                                      context,
                                      _Kept(
                                        awake: t == _tab || t == Tab.exercises,
                                        inputs: () => _inputs(t),
                                        build: (context) =>
                                            _screen(context, t, model.now()),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _behindTrack(
                      SwapFade(
                        child: _barRoom(context) == 0
                            ? const SizedBox.shrink(key: ValueKey('no bar'))
                            : Column(
                                key: const ValueKey('bar'),
                                children: [
                                  SizedBox(
                                    height: Glass.scrollEdge,
                                    width: double.infinity,
                                    child: ScrollEdge.fade(
                                      RepsilonTheme.of(context),
                                      up: true,
                                    ),
                                  ),
                                  ColoredBox(
                                    color: RepsilonTheme.of(context).bg,
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        bottom:
                                            Space.sm + TabFrame.space(context),
                                      ),
                                      child: WorkoutBar(
                                        state: model.state,
                                        prefs: model.prefs,
                                        now: model.now,
                                        onOpen: () => _workout(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom:
                        Space.sm + TabFrame.space(context) + _barRoom(context),
                    child: NotificationListener<SizeChangedLayoutNotification>(
                      onNotification: (_) {
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _measureUndo(),
                        );
                        return true;
                      },
                      child: SizeChangedLayoutNotifier(
                        child: KeyedSubtree(
                          key: _undoBar,
                          child: _undoOver ? const SizedBox() : undoBar(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _logLayer(),
        ...deleteLayers(context, undo: false),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        return MaterialApp(
          title: appName,
          debugShowCheckedModeBanner: false,
          navigatorKey: _nav,
          builder: (context, child) => RepsilonTheme(
            palette: Palettes.resolve(
              appearanceOf(model.prefs),
              systemDark:
                  MediaQuery.platformBrightnessOf(context) == Brightness.dark,
            ),
            child: Builder(
              builder: (context) => AnnotatedRegion(
                value: SystemUiOverlayStyle(
                  statusBarColor: const Color(0x00000000),
                  statusBarIconBrightness: RepsilonTheme.of(context).dark
                      ? Brightness.light
                      : Brightness.dark,
                  statusBarBrightness: RepsilonTheme.of(context).dark
                      ? Brightness.dark
                      : Brightness.light,
                ),
                child: DefaultTextStyle(
                  style: TextStyles.body.copyWith(
                    color: RepsilonTheme.of(context).fg,
                  ),
                  child: CelebrationScope(
                    celebrations: celebrations,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const ColoredBox(color: Shades.window),
                        child!,
                        if (_undoOver)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom:
                                Space.sm +
                                TabFrame.space(context) +
                                _barRoom(context),
                            child: Semantics(container: true, child: undoBar()),
                          ),
                        Positioned.fill(
                          child: CelebrationOverlay(
                            celebrations: celebrations,
                            still: !Motion.on(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          onGenerateRoute: (settings) =>
              settings.name == Navigator.defaultRouteName
              ? PushRoute<void>(
                  forward: Duration.zero,
                  reverse: Duration.zero,
                  settings: settings,
                  pageBuilder: (context, _, _) => _first(context),
                )
              : null,
        );
      },
    );
  }

  /// The page under every other: the first-run setup, or the shell.
  Widget _first(BuildContext context) {
    final now = model.now();
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: ColoredBox(
        color: RepsilonTheme.of(context).bg,
        child: onboarding.step != null
            ? OnboardingScreen(
                flow: onboarding,
                nav: pages.settings,
                account: account,
                loadPlayData: widget.loadPlayData,
                onDone: () {
                  setState(() => _tab = Tab.home);
                  _act();
                },
                onStart: () {
                  _action = null;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (_nav.currentContext case final c?) {
                      unawaited(_workout(c, start: true));
                    }
                  });
                },
              )
            : ExercisesAhead(
                state: model.state,
                female: model.prefs.bodyFemale,
                birthYear: model.prefs.birthYear,
                today: now.date,
                child: _shell(context),
              ),
      ),
    );
  }
}

/// The sheets the Track menu opens over the shell.
enum _Log { quick, top }

/// A tab's screen, kept until its [inputs] change. While it is not [awake] or
/// a page covers it, it stays as it was, and catches up in the first frame it
/// shows again, a drag back included.
class _Kept extends StatefulWidget {
  const _Kept({required this.awake, required this.inputs, required this.build});

  final bool awake;
  final Object Function() inputs;
  final WidgetBuilder build;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> {
  Animation<double>? _over;
  Object? _inputs;
  Widget? _child;

  void _moved(AnimationStatus _) => setState(() {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final over = ModalRoute.of(context)?.secondaryAnimation;
    if (over == _over) return;
    _over?.removeStatusListener(_moved);
    _over = over?..addStatusListener(_moved);
  }

  @override
  void dispose() {
    _over?.removeStatusListener(_moved);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final covered = _over?.isCompleted ?? false;
    if (_child case final child? when !widget.awake || covered) return child;
    final inputs = widget.inputs();
    if (_child == null || inputs != _inputs) {
      _inputs = inputs;
      _child = Builder(builder: widget.build);
    }
    return _child!;
  }
}

/// Back on the shell's own route (`AppActivity.kt` `back`): while [claim],
/// it runs [onBack], unless a sheet or another hold on the route takes this
/// Back, as each closes itself.
class _ShellBack extends StatefulWidget {
  const _ShellBack({
    required this.claim,
    required this.onBack,
    required this.child,
  });

  final bool claim;
  final VoidCallback onBack;
  final Widget child;

  @override
  State<_ShellBack> createState() => _ShellBackState();
}

class _ShellBackState extends State<_ShellBack> {
  late final _entry = _Back(this);
  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    _route?.unregisterPopEntry(_entry);
    _route = route?..registerPopEntry(_entry);
  }

  @override
  void didUpdateWidget(_ShellBack old) {
    super.didUpdateWidget(old);
    _entry.canPopNotifier.value = !widget.claim;
  }

  @override
  void dispose() {
    _route?.unregisterPopEntry(_entry);
    _entry.canPopNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

final class _Back extends PopEntry<Object?> {
  _Back(this._state) : canPopNotifier = ValueNotifier(!_state.widget.claim);

  final _ShellBackState _state;

  @override
  final ValueNotifier<bool> canPopNotifier;

  @override
  void onPopInvokedWithResult(bool didPop, Object? result) {
    final route = _state._route;
    if (didPop || canPopNotifier.value || route == null) return;
    canPopNotifier.value = true;
    final taken = route.popDisposition == RoutePopDisposition.doNotPop;
    canPopNotifier.value = false;
    if (!taken) _state.widget.onBack();
  }
}
