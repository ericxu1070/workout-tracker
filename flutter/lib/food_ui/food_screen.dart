import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../account/progress_camera.dart' show Lens;

import '../ui/pick_time.dart';
import '../food/food_log.dart';
import '../food/gallery.dart';
import '../food/photos_shelf.dart';
import '../food/open_food_facts.dart';
import '../food/scanner.dart';
import '../food/usual.dart';
import '../log/app_state.dart';
import '../log/events.dart';
import '../log/kotlin.dart';
import '../log/streak.dart';
import '../log/time.dart';
import '../log/water.dart';
import '../remind/habit.dart' show dayStartHour;
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../water/water_screen.dart';
import 'food_camera.dart';
import 'meal_sheet.dart';
import 'photos.dart';
import 'scan_sheet.dart';

sealed class _Sheet {
  const _Sheet();
}

final class _AddMeal extends _Sheet {
  const _AddMeal(
    this.shots,
    this.now, {
    this.camera = false,
    this.selected = 0,
  });

  final List<Shot> shots;
  final Stamp now;
  final bool camera;
  final int selected;

  Shot get shot => shots[selected];

  _AddMeal copyWith({List<Shot>? shots, int? selected, Stamp? now}) => _AddMeal(
    shots ?? this.shots,
    now ?? this.now,
    camera: camera,
    selected: selected ?? this.selected,
  );

  _AddMeal at(Stamp at) => copyWith(
    shots: [
      for (final (i, s) in shots.indexed)
        i == selected ? (file: s.file, at: at, note: s.note) : s,
    ],
  );
}

final class _MealOpen extends _Sheet {
  const _MealOpen(this.meal, this.today, {this.delete = false, this.remove});

  final Meal meal;
  final Day today;
  final bool delete;
  final File? remove;
}

final class _Scan extends _Sheet {
  const _Scan(this.day, this.stage);

  final Day day;
  final ScanStage stage;
}

final class _Scanned extends _Sheet {
  const _Scanned(this.est, {this.remove = false});

  final FoodEstimate est;
  final bool remove;
}

/// What the food page opens by itself: Take photo or Scan barcode.
enum FoodShoot { photo, barcode }

/// The Food tab: the day's water, packaged food and meals, the meal, scan and
/// scanned food sheets, and the water tracker in its place while open.
class FoodScreen extends StatefulWidget {
  const FoodScreen({
    super.key,
    required this.state,
    required this.now,
    required this.apply,
    required this.food,
    required this.photos,
    required this.guesses,
    required this.pickTime,
    required this.lookup,
    this.gallery,
    this.lens,
    this.shoot,
    this.learn,
    this.forget,
    this.photoTime = takenAt,
    this.scan = Scanner.scan,
    this.scanNoticeSeen = false,
    this.onScanNoticeSeen,
    this.waterGoalOverrideMl,
    this.cupMl = WaterLog.defaultCupMl,
    this.cupUsual = false,
    this.onCupSize,
    this.pace = false,
    this.wakeSec = WaterLog.defaultWakeSec,
    this.activeHours = WaterLog.activeHours,
    this.onBack,
  });

  final AppState state;
  final Stamp Function() now;
  final Apply apply;
  final FoodLog food;
  final PhotoSource photos;
  final Guesses guesses;
  final PickTime pickTime;
  final Future<Lookup> Function(String barcode) lookup;

  /// The gallery the meal photos live in, which asks for photos an earlier
  /// install saved when the shown day's log names some it cannot see; null
  /// where the photos live in the app.
  final Gallery? gallery;

  /// The in-app camera that takes several meal photos in a row; where there
  /// is none, Take photo opens the system camera for one.
  final Lens? lens;

  /// Starts Take photo or Scan barcode, once: the page sets it back to null.
  final ValueNotifier<FoodShoot?>? shoot;

  /// Teaches the food memory what a confirmed photo looks like.
  final void Function(File photo, FoodEstimate est)? learn;

  /// Drops deleted photos from the food memory.
  final void Function(List<String> photos)? forget;

  final Future<Stamp?> Function(File photo) photoTime;
  final Future<ScanResult> Function() scan;
  final bool scanNoticeSeen;
  final VoidCallback? onScanNoticeSeen;
  final int? waterGoalOverrideMl;
  final int cupMl;

  /// Whether [cupMl] is the amount the user logs most, not one set by hand.
  final bool cupUsual;
  final ValueChanged<int>? onCupSize;

  /// Whether the water reminder is on, which shows today's pace.
  final bool pace;
  final int wakeSec;
  final int activeHours;

  /// Back on the page's top row, when it is pushed rather than a tab.
  final VoidCallback? onBack;

  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  late List<Meal> _meals = widget.food.meals();
  Day? _day;
  String? _error;
  var _water = false;
  var _shooting = false;
  _Sheet? _sheet;

  /// What the sheet shows, kept as it was while it closes.
  var _sheetShown = const <Widget>[];
  var _picking = false;

  /// Runs just after a pick closed its sheet, when a double tap's second tap
  /// would reach the page.
  Timer? _settling;
  var _saves = 0;
  late var _noticeSeen = widget.scanNoticeSeen;
  (String, VoidCallback)? _undo;
  Timer? _undoTimer;

  Day get _today => widget.now().date;
  Day get _shownDay => _day ?? _today;

  @override
  void initState() {
    super.initState();
    widget.food.addListener(_changed);
    unawaited(widget.food.load());
    widget.shoot?.addListener(_shootNow);
    _startShoot();
  }

  @override
  void dispose() {
    widget.food.removeListener(_changed);
    widget.shoot?.removeListener(_shootNow);
    _undoTimer?.cancel();
    _settling?.cancel();
    super.dispose();
  }

  void _changed() => _refresh(_error);

  void _shootNow() {
    if (widget.shoot!.value == null) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) _startShoot();
  }

  void _startShoot() {
    final wanted = widget.shoot?.value;
    if (wanted == null) return;
    widget.shoot!.value = null;
    if (_sheet is _AddMeal) return;
    switch (wanted) {
      case FoodShoot.photo when !_shooting:
        _water = false;
        unawaited(_addPhoto(true));
      case FoodShoot.photo:
      case FoodShoot.barcode:
        unawaited(_scanNow());
    }
  }

  /// Scans for today. An open camera closes first, as with Back: with photos
  /// in it, it asks about them instead.
  Future<void> _scanNow() async {
    if (_shooting) {
      await Navigator.of(context).maybePop();
      if (!mounted || _shooting) return;
    }
    _water = false;
    _day = null;
    await _scanBarcode(_today);
  }

  void _open(_Sheet s) => setState(() => _sheet = s);

  void _close() {
    if (_sheet case _AddMeal(:final shots)) {
      _drop([for (final s in shots) s.file]);
    }
    setState(() => _sheet = null);
  }

  void _drop(List<File> photos) {
    for (final f in photos) {
      if (f.existsSync()) f.deleteSync();
    }
  }

  void _showUndo(String label, VoidCallback run) {
    _undoTimer?.cancel();
    _undoTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _undo = null);
    });
    setState(() => _undo = (label, run));
  }

  Stamp _nowOn(Day day) {
    final n = widget.now();
    return Stamp(day, n.secondOfDay, n.offset);
  }

  Stamp _nowOnFoodDay(Day day) {
    final n = widget.now();
    if (!day.isBefore(foodDay(n))) return n;
    return Stamp(
      n.hour < dayStartHour ? day.plusDays(1) : day,
      n.secondOfDay,
      n.offset,
    );
  }

  void _land(Day day) => _day = day.isBefore(_today) ? day : null;

  Future<void> _logCup() async {
    final ml = widget.cupMl;
    final events = WaterLog.logWater(widget.state, ml, _nowOn(_shownDay));
    if ((await widget.apply(events)).isEmpty || !mounted) return;
    for (final e in events) {
      if (e is WaterLogged) {
        _showUndo(
          'Logged ${WaterLog.formatVolume(ml)}',
          () => widget.apply(WaterLog.clearWater(e.id)),
        );
      }
    }
  }

  Future<void> _logAgain(Usual usual) async {
    final e = againAt(widget.state, usual, widget.now());
    if ((await widget.apply([e])).isEmpty || !mounted) return;
    _showUndo('Logged ${e.label}', () => widget.apply([unconfirmed(e)]));
  }

  void _refresh(String? error) {
    setState(() {
      _meals = widget.food.meals();
      _error = error;
    });
  }

  Future<void> _save(Future<void> Function() run) async {
    String? error;
    try {
      await run();
    } on Object catch (e) {
      error = 'Meal not saved: ${_reason(e)}';
    }
    if (mounted) _refresh(error);
  }

  Future<void> _addPhoto(bool camera) async {
    if (_sheet is! _AddMeal) _day = null;
    if (camera && widget.lens != null) {
      return setState(() {
        _error = null;
        _sheet = null;
        _shooting = true;
      });
    }
    setState(() => _error = null);
    final List<File> picked;
    try {
      picked = camera
          ? [?await widget.photos.camera()]
          : await widget.photos.gallery();
    } on Object catch (e) {
      if (mounted) {
        setState(
          () => _error = camera
              ? 'No camera app found.'
              : 'Photo not added: ${_reason(e)}',
        );
      }
      return;
    }
    if (picked.isEmpty || !mounted) return;
    final now = widget.now();
    final shots = <Shot>[
      for (final f in picked)
        if (shotTime(await widget.photoTime(f), now) case (final at, final n))
          (file: f, at: at, note: camera ? null : n),
    ];
    if (!mounted) return;
    final first = math.max(0, shots.indexWhere((s) => s.note != null));
    _open(switch (_sheet) {
      final _AddMeal c => c.copyWith(
        shots: [...c.shots, ...shots],
        selected: c.shots.length + first,
        now: now,
      ),
      _ => _AddMeal(shots, now, camera: camera, selected: first),
    });
  }

  Future<void> _pickMealTime(_AddMeal s) async {
    final at = s.shot.at;
    final t = await widget.pickTime((hour: at.hour, minute: at.minute));
    if (t == null || !mounted) return;
    if (_sheet case final _AddMeal c when c.selected == s.selected) {
      final was = c.shot.at;
      _open(c.at(Stamp(was.date, t.hour * 3600 + t.minute * 60, was.offset)));
    }
  }

  void _saveMeals(_AddMeal s) {
    if (!identical(_sheet, s)) return;
    setState(() => _sheet = null);
    _saveShots(s.shots);
  }

  /// Saves each of [shots] as its own meal. One alone then opens to name its
  /// food, unless the user went on to something else or a newer photo while it
  /// saved.
  void _saveShots(List<Shot> shots) {
    final left = sortedBy<Shot, Stamp>(shots, (x) => x.at);
    final day = foodDay(left.last.at);
    final turn = ++_saves;
    setState(() => _land(day));
    _save(() async {
      late Meal meal;
      try {
        while (left.isNotEmpty) {
          meal = await widget.food.add([left.first.file], left.first.at);
          left.removeAt(0);
        }
      } finally {
        _drop([for (final x in left) x.file]);
      }
      if (shots.length > 1 || turn != _saves || !mounted) return;
      if (_sheet == null && !_shooting && !_water && _shownDay == day) {
        _open(_MealOpen(meal, _today));
      }
    });
  }

  /// Logs [est], picked from the lists of [photo]. A meal of one photo needs
  /// nothing more, so its sheet closes once the pick is in the log, and the
  /// undo bar takes a wrong one back.
  Future<void> _pick(_MealOpen s, File photo, FoodEstimate est) async {
    if (!identical(_sheet, s) || _picking) return;
    if (_fresh(s.meal).photos.length > 1) return _confirm(photo, est);
    final was = widget.state.foodEstimates[est.meal];
    if (listEquals(was?.fields, est.fields)) return _closePicked();
    _picking = true;
    try {
      if ((await widget.apply([est])).isEmpty) return;
    } finally {
      _picking = false;
    }
    widget.learn?.call(photo, est);
    if (!mounted) return;
    if (identical(_sheet, s)) _closePicked();
    _showUndo('Logged ${est.label}', () {
      final now = widget.state.foodEstimates[est.meal];
      if (!listEquals(now?.fields, est.fields)) return;
      if (was != null && was.confirmed) return _confirm(photo, was);
      widget.apply([unconfirmed(est)]);
      widget.forget?.call([est.meal]);
    });
  }

  void _closePicked() {
    _settling?.cancel();
    setState(() {
      _sheet = null;
      _settling = Timer(const Duration(milliseconds: 500), () {
        if (mounted) setState(() => _settling = null);
      });
    });
  }

  void _confirm(File photo, FoodEstimate est) {
    widget.apply([est]);
    if (est.confirmed) widget.learn?.call(photo, est);
  }

  void _forget(FoodScreen widget, List<File> photos) {
    final names = [for (final f in photos) photoName(f)];
    final undo = [
      for (final n in names)
        if (widget.state.foodEstimates[n] case final e? when e.confirmed)
          unconfirmed(e),
    ];
    if (undo.isNotEmpty) widget.apply(undo);
    widget.forget?.call(names);
    for (final f in photos) {
      SmallPhoto.evictAll(f);
    }
  }

  Future<void> _deleteMeal(_MealOpen s) async {
    if (!identical(_sheet, s)) return;
    setState(() => _sheet = null);
    final page = widget;
    if (await page.food.delete(s.meal)) _forget(page, s.meal.photos);
    if (mounted) _refresh(_error);
  }

  Future<void> _removePhoto(_MealOpen s, File photo) async {
    if (!identical(_sheet, s)) return;
    _open(_MealOpen(s.meal, s.today));
    final page = widget;
    if (await page.food.removePhoto(s.meal, photo)) _forget(page, [photo]);
    if (mounted) _refresh(_error);
  }

  /// Whether [photos] are all in Photos, which keeps deleted ones a while.
  bool _inPhotos(List<File> photos) => switch (widget.food.shelf) {
    final PhotosShelf s => photos.every(s.holds),
    _ => false,
  };

  bool get _waiting => switch (widget.food.shelf) {
    final PhotosShelf s => s.waiting,
    _ => false,
  };

  bool get _refused => switch (widget.food.shelf) {
    final PhotosShelf s => s.inPhotos == false && !s.unasked,
    _ => false,
  };

  int _hidden(Day day) => {
    if (widget.food.shelf case final PhotosShelf s)
      for (final h in s.hidden)
        if (FoodLog.parse(h.name) case final at? when foodDay(at) == day) at,
  }.length;

  /// Whether the log names a meal photo of [day] that is not listed.
  bool _missing(Day day) {
    final listed = {
      for (final m in _meals)
        for (final f in m.photos) photoName(f),
    };
    return [
      ...widget.state.foodEstimates.keys,
      for (final u in widget.food.shelf.unseen) u.name,
    ].any(
      (n) => switch (FoodLog.parse(n)) {
        final at? => foodDay(at) == day && !listed.contains(n),
        null => false,
      },
    );
  }

  Meal _fresh(Meal meal) =>
      _meals.where((m) => m.at == meal.at).firstOrNull ?? meal;

  Future<void> _scanBarcode(Day day) async {
    setState(() => _error = null);
    if (!_noticeSeen) return _open(_Scan(day, const ScanNotice()));
    final r = await widget.scan();
    if (!mounted) return;
    switch (r) {
      case ScanCancelled():
        setState(() => _sheet = null);
      case ScanCannotStart():
        _open(_Scan(day, ScanStage.cannotStart));
      case ScanCode(:final digits):
        final before = scansOf(widget.state.foodEstimates.values, digits);
        final looking = _Scan(day, switch (before.lastOrNull) {
          final last? => ScanFound(
            productOf(last),
            last.servings ?? 1,
            before.length >= usualAfter,
          ),
          null => ScanLooking(digits),
        });
        _open(looking);
        Lookup found;
        try {
          found = await widget.lookup(digits);
        } on Object {
          found = const Failed();
        }
        if (!mounted) return;
        switch ((_sheet, found)) {
          case (final _Scan s, _) when identical(s, looking) && before.isEmpty:
            _open(_Scan(day, ScanStage.of(found)));
          case (
                _Scan(stage: ScanFound(:final product, :final servings)) &&
                    final s,
                Found(product: final fresh),
              )
              when before.isNotEmpty && product.barcode == fresh.barcode:
            _open(
              _Scan(
                s.day,
                ScanFound(fresh, servings, before.length >= usualAfter),
              ),
            );
          case _:
        }
    }
  }

  void _addScanned(_Scan s) {
    if (!identical(_sheet, s)) return;
    if (s.stage case ScanFound(:final product, :final servings)) {
      final at = _nowOnFoodDay(s.day);
      widget.apply([scannedEstimate(widget.state, product, servings, at)]);
      setState(() {
        _sheet = null;
        _land(foodDay(at));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final day = _shownDay;
    if (_water) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _water = false);
        },
        child: WaterScreen(
          state: widget.state,
          day: day,
          today: _today,
          now: widget.now,
          apply: widget.apply,
          goalMl: WaterLog.goalMl(
            widget.state,
            day,
            widget.waterGoalOverrideMl,
          ),
          cupMl: widget.cupMl,
          cupUsual: widget.cupUsual,
          onBack: () => setState(() => _water = false),
          onCupSize: widget.onCupSize,
          pace: widget.pace,
          wakeSec: widget.wakeSec,
          activeHours: widget.activeHours,
        ),
      );
    }
    if (widget.lens case final lens? when _shooting) {
      return FoodCamera(
        lens: lens,
        now: widget.now,
        onDone: (shots) {
          setState(() => _shooting = false);
          _saveShots(shots);
        },
        onCancel: () => setState(() => _shooting = false),
      );
    }
    if (_sheet case final s?) _sheetShown = _sheetBody(s);
    return Stack(
      children: [
        Positioned.fill(
          child: ExcludeSemantics(
            excluding: _sheet != null,
            child: AbsorbPointer(
              absorbing: _settling != null,
              child: FoodPage(
                state: widget.state,
                meals: _meals,
                day: day,
                today: _today,
                error: _error,
                hidden: _hidden(day),
                access: switch (widget.gallery) {
                  final g? when _waiting || _missing(day) => GalleryAccessNote(
                    g,
                    hidden: widget.food.shelf.unseen.length,
                    waiting: _waiting,
                    onChanged: widget.food.load,
                  ),
                  _? when _refused => Txt(
                    allowInSettings,
                    TextStyles.footnote,
                    color: RepsilonTheme.of(context).fg2,
                  ),
                  _ => null,
                },
                goalMl: WaterLog.goalMl(
                  widget.state,
                  day,
                  widget.waterGoalOverrideMl,
                ),
                cupMl: widget.cupMl,
                onDay: (d) =>
                    setState(() => _day = d.isBefore(_today) ? d : null),
                onWater: () => setState(() => _water = true),
                onCup: _logCup,
                usual: day == foodDay(widget.now())
                    ? usualNow(widget.state.foodEstimates.values, widget.now())
                    : const [],
                part: MealGroup.of(widget.now()),
                onAgain: _logAgain,
                onScan: () => _scanBarcode(day),
                onOpenScan: (e) => _open(_Scanned(e)),
                onOpen: (m) => _open(_MealOpen(m, _today)),
                onSnap: () => _addPhoto(true),
                onUpload: () => _addPhoto(false),
                onBack: widget.onBack,
                undo: UndoBar(
                  _undo?.$1,
                  () {
                    _undo?.$2();
                    _undoTimer?.cancel();
                    setState(() => _undo = null);
                  },
                  onDismiss: () {
                    _undoTimer?.cancel();
                    setState(() => _undo = null);
                  },
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Sheet(
            visible: _sheet != null,
            onDismiss: _close,
            children: _sheetShown,
          ),
        ),
      ],
    );
  }

  List<Widget> _sheetBody(_Sheet s) => switch (s) {
    _AddMeal() => [
      SheetTitle(
        s.shots.length == 1 ? 'Add meal' : 'Add ${s.shots.length} meals',
        body: s.shot.note,
      ),
      Flexible(
        child: SingleChildScrollView(
          child: AddMealSheet(
            shots: s.shots,
            selected: s.selected,
            now: s.now,
            onSelect: (i) => _open(s.copyWith(selected: i)),
            onAt: (at) => _open(s.at(at)),
            onTime: () => _pickMealTime(s),
            onMore: () => _addPhoto(s.camera),
            onSave: () => _saveMeals(s),
          ),
        ),
      ),
    ],
    _MealOpen(delete: true) => [
      SheetTitle(
        'Delete this meal?',
        body: _inPhotos(s.meal.photos)
            ? s.meal.photos.length == 1
                  ? 'Its photo is deleted from Photos, where Recently Deleted '
                        'keeps it for 30 days.'
                  : 'Its ${s.meal.photos.length} photos are deleted from '
                        'Photos, where Recently Deleted keeps them for 30 days.'
            : s.meal.photos.length == 1
            ? 'Its photo is deleted from this phone and cannot be recovered.'
            : 'Its ${s.meal.photos.length} photos are deleted from this phone '
                  'and cannot be recovered.',
      ),
      CancelOr(
        'Delete meal',
        () => _open(_MealOpen(s.meal, s.today)),
        () => _deleteMeal(s),
        destructive: true,
        afterCircle: true,
      ),
    ],
    _MealOpen(remove: final photo?) => [
      SheetTitle(
        'Remove this photo?',
        body: _inPhotos([photo])
            ? 'It is deleted from Photos, where Recently Deleted keeps it for '
                  '30 days. The meal keeps its other photos.'
            : 'It is deleted from this phone and cannot be recovered. The meal '
                  'keeps its other photos.',
      ),
      CancelOr(
        'Remove photo',
        () => _open(_MealOpen(s.meal, s.today)),
        () => _removePhoto(s, photo),
        destructive: true,
      ),
    ],
    _MealOpen() => [
      Flexible(
        child: MealSheet(
          key: ValueKey(s.meal.at.epochSecond),
          meal: _fresh(s.meal),
          today: s.today,
          estimates: confirmedEstimates(widget.state.foodEstimates),
          usual: usualFoods(
            widget.state.foodEstimates.values,
            MealGroup.of(s.meal.at),
          ),
          startKcal: usualKcal(
            widget.state.foodEstimates.values,
            MealGroup.of(s.meal.at),
          ),
          guesses: widget.guesses,
          onConfirm: _confirm,
          onPick: (photo, est) => _pick(s, photo, est),
          onRemovePhoto: (photo) =>
              _open(_MealOpen(_fresh(s.meal), s.today, remove: photo)),
          onDelete: () =>
              _open(_MealOpen(_fresh(s.meal), s.today, delete: true)),
          onDone: () => setState(() => _sheet = null),
        ),
      ),
    ],
    _Scan(:final stage) => [
      ScanSheet(
        stage: stage,
        onServings: (n) => switch (stage) {
          ScanFound(:final product, :final usual) => _open(
            _Scan(s.day, ScanFound(product, n, usual)),
          ),
          _ => null,
        },
        onCancel: () => setState(() => _sheet = null),
        onAdd: () => _addScanned(s),
        onScan: () {
          _noticeSeen = true;
          widget.onScanNoticeSeen?.call();
          _scanBarcode(s.day);
        },
        onPhoto: () => _addPhoto(true),
      ),
    ],
    _Scanned(:final est, :final remove) => [
      ScannedSheet(
        est: est,
        removing: remove,
        onRemoving: (r) => _open(_Scanned(est, remove: r)),
        onRemove: () {
          if (!identical(_sheet, s)) return;
          widget.apply([unconfirmed(est)]);
          setState(() => _sheet = null);
        },
        onDone: () => setState(() => _sheet = null),
      ),
    ],
  };
}

String _reason(Object e) => switch (e) {
  FileSystemException(:final message) => message,
  FormatException(:final message) => message,
  _ => '$e',
};

/// What was eaten on [day]: the water row, the packaged foods scanned that
/// day, its meals under Breakfast, Lunch and Dinner with each part's
/// confirmed calories, oldest first, and Take photo and Choose photo.
class FoodPage extends StatelessWidget {
  const FoodPage({
    super.key,
    required this.state,
    required this.meals,
    required this.day,
    required this.today,
    required this.goalMl,
    required this.cupMl,
    required this.onDay,
    required this.onWater,
    required this.onCup,
    required this.usual,
    required this.part,
    required this.onAgain,
    required this.onScan,
    required this.onOpenScan,
    required this.onOpen,
    required this.onSnap,
    required this.onUpload,
    this.onBack,
    this.undo,
    this.error,
    this.access,
    this.hidden = 0,
  });

  final AppState state;
  final List<Meal> meals;
  final Day day;
  final Day today;
  final String? error;
  final int goalMl;
  final int cupMl;
  final ValueChanged<Day> onDay;
  final VoidCallback onWater;
  final VoidCallback onCup;

  /// The foods to log again, usual at the [part] of the day it is now.
  final List<({Usual usual, bool eaten})> usual;
  final MealGroup part;
  final ValueChanged<Usual> onAgain;
  final VoidCallback onScan;
  final ValueChanged<FoodEstimate> onOpenScan;
  final ValueChanged<Meal> onOpen;
  final VoidCallback onSnap;
  final VoidCallback onUpload;
  final VoidCallback? onBack;

  /// The undo bar, laid above the photo buttons so it never covers them.
  final Widget? undo;

  /// Under the meals: how to show the day's photos the app cannot see.
  final Widget? access;

  /// How many more of the day's meals need access to Photos to show.
  final int hidden;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final confirmed = confirmedEstimates(state.foodEstimates);
    final shown = [
      for (final m in meals)
        if (foodDay(m.at) == day) m,
    ];
    final eaten = [
      for (final s in scans(state.foodEstimates.values))
        if (foodDay(s.$1) == day) s,
    ];
    final scanned = [
      for (final s in eaten)
        if (s.$2.barcode != null) s,
    ];
    final groups = [
      for (final g in MealGroup.values)
        (
          g,
          [
            for (final m in shown)
              if (MealGroup.of(m.at) == g) m,
          ],
          [
            for (final s in eaten)
              if (s.$2.barcode == null && MealGroup.of(s.$1) == g) s,
          ],
        ),
    ].where((g) => g.$2.isNotEmpty || g.$3.isNotEmpty);
    final intake = WaterLog.totalMlForDay(state, day);
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    final pill = SmallPill(
      '+${WaterLog.formatVolume(cupMl)}',
      onCup,
      label: 'Log ${WaterLog.formatVolume(cupMl)} of water',
      writes: true,
    );
    final footnote = TextStyles.tabularOf(TextStyles.footnote);
    Widget foodRow(bool first, Stamp t, FoodEstimate e) => GroupRow(
      first: first,
      onTap: () => onOpenScan(e),
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(e.label, TextStyles.body),
              Txt(
                [
                  Fmt.time(t),
                  ?e.brand,
                  kcalText(e.kcalLow, e.kcalHigh),
                ].join(' · '),
                footnote,
                color: p.fg2,
              ),
            ],
          ),
        ),
        GlyphIcon(Glyph.chevronRight, color: p.fg3, size: 20),
      ],
    );
    return PageFrame(
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?undo,
          BottomBar(
            children: [
              PillWithRound(
                PillButton(
                  'Take photo',
                  onSnap,
                  primary: true,
                  glyph: Glyph.camera,
                ),
                glyph: Glyph.image,
                label: 'Choose photo',
                onTap: onUpload,
                onSurface: false,
              ),
            ],
          ),
        ],
      ),
      children: [
        if (onBack case final back?)
          NavRow(onBack: back)
        else
          const SizedBox(height: Sizes.row),
        PageTitle('Food'),
        const SizedBox(height: Space.lg),
        Row(
          children: [
            MiniStep(
              Glyph.chevronLeft,
              'Day before',
              () => onDay(day.minusDays(1)),
            ),
            Expanded(
              child: Txt(
                Fmt.day(day, today),
                TextStyles.headline,
                align: TextAlign.center,
              ),
            ),
            MiniStep(
              Glyph.chevronRight,
              'Day after',
              () => onDay(day.plusDays(1)),
              enabled: day.isBefore(today),
            ),
          ],
        ),
        if (error case final e?) GroupFooter(e, color: p.red),
        const SizedBox(height: Space.md),
        const GroupHeader('Water'),
        Group(
          children: [
            Stack(
              children: [
                Positioned.fill(
                  child: Pressable(
                    onTap: onWater,
                    label: 'Water intake\n${ringAmount(intake, goalMl)}',
                    shape: const RoundedRectangleBorder(),
                    scale: 1,
                    child: const SizedBox.expand(),
                  ),
                ),
                GroupRow(
                  first: true,
                  children: [
                    _Inert(
                      SizedBox.square(
                        dimension: 24,
                        child: CustomPaint(
                          painter: RingPainter(
                            goalMl > 0 ? (intake / goalMl).clamp(0.0, 1.0) : 0,
                            3,
                            withAlpha(p.accent, 0.25),
                            p.accent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Inert(Txt('Water intake', TextStyles.body)),
                          _Inert(
                            Txt(
                              ringAmount(intake, goalMl),
                              TextStyles.footnote,
                              color: p.fg2,
                            ),
                          ),
                          if (stacked) ...[
                            const SizedBox(height: Space.sm),
                            pill,
                          ],
                        ],
                      ),
                    ),
                    if (!stacked) ...[pill, const SizedBox(width: Space.sm)],
                    _Inert(
                      GlyphIcon(Glyph.chevronRight, color: p.fg3, size: 20),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        if (usual.isNotEmpty) ...[
          GroupHeader('Your usual ${part.label.toLowerCase()}'),
          Group(
            children: [
              for (final (i, u) in usual.indexed)
                _UsualRow(
                  u.usual.last,
                  u.eaten,
                  () => onAgain(u.usual),
                  i == 0,
                ),
            ],
          ),
        ],
        const GroupHeader('Packaged food'),
        Group(
          children: [
            for (final (i, (t, e)) in scanned.indexed) foodRow(i == 0, t, e),
            AddRow(
              'Scan barcode',
              onScan,
              first: scanned.isEmpty,
              glyph: Glyph.barcode,
            ),
          ],
        ),
        if (hidden > 0)
          GroupHeader(
            hidden == 1 ? '1 meal needs access' : '$hidden meals need access',
          )
        else if (groups.isEmpty)
          GroupHeader(day == today ? 'No meals yet today' : 'No meals logged'),
        if (access case final a?)
          Padding(
            padding: const EdgeInsets.only(top: Space.lg),
            child: a,
          ),
        for (final (g, ms, again) in groups) ...[
          GroupHeader(
            [
              g.label,
              if (groupKcal(ms, confirmed, [for (final (_, e) in again) e])
                  case (final low, final high))
                kcalText(low, high),
            ].join(' · '),
          ),
          for (final (i, m) in ms.indexed)
            GroupSlice(
              i,
              ms.length + again.length,
              child: GroupRow(
                first: i == 0,
                onTap: () => onOpen(m),
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MealPhoto(
                          key: ValueKey(m.at),
                          m.file,
                          m.at,
                          width: 72,
                          height: 72,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: Space.lg,
                            ),
                            child: _MealText(m, confirmed),
                          ),
                        ),
                      ],
                    ),
                  ),
                  GlyphIcon(Glyph.chevronRight, color: p.fg3, size: 20),
                ],
              ),
            ),
          for (final (i, (t, e)) in again.indexed)
            GroupSlice(
              ms.length + i,
              ms.length + again.length,
              child: foodRow(ms.isEmpty && i == 0, t, e),
            ),
        ],
      ],
    );
  }
}

/// A usual food with Again, which logs it now, or a check once it is eaten, in
/// the same space so that no row moves under the finger.
class _UsualRow extends StatelessWidget {
  const _UsualRow(this.est, this.eaten, this.onAgain, this.first);

  final FoodEstimate est;
  final bool eaten;
  final VoidCallback onAgain;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    final mark = Stack(
      alignment: stacked ? Alignment.centerLeft : Alignment.centerRight,
      children: [
        Visibility(
          visible: !eaten,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: SmallPill(
            key: ValueKey(eaten),
            'Again',
            onAgain,
            label: 'Log ${est.label} again',
            writes: true,
          ),
        ),
        if (eaten)
          Semantics(
            label: 'Logged',
            child: GlyphIcon(Glyph.check, color: p.accent, size: 20),
          ),
      ],
    );
    return Semantics(
      container: true,
      child: GroupRow(
        first: first,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(est.label, TextStyles.body),
                Txt(
                  kcalText(est.kcalLow, est.kcalHigh),
                  TextStyles.tabularOf(TextStyles.footnote),
                  color: p.fg2,
                ),
                if (stacked) ...[const SizedBox(height: Space.sm), mark],
              ],
            ),
          ),
          if (!stacked) mark,
        ],
      ),
    );
  }
}

/// Drawn over a row's [Pressable] without taking its taps or its words.
class _Inert extends StatelessWidget {
  const _Inert(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: ExcludeSemantics(child: child));
}

class _MealText extends StatelessWidget {
  const _MealText(this.meal, this.confirmed);

  final Meal meal;
  final Map<String, FoodEstimate> confirmed;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final labels = [
      for (final f in meal.photos) ?confirmed[photoName(f)]?.label,
    ];
    final n = meal.photos.length;
    final count = n > 1 ? '$n photos' : null;
    final kcal = mealKcal(meal, confirmed);
    final footnote = TextStyles.tabularOf(TextStyles.footnote);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: labels.isEmpty
          ? [
              Txt('Meal', TextStyles.body),
              Txt(
                [Fmt.time(meal.at), ?count].join(' · '),
                footnote,
                color: p.fg2,
              ),
            ]
          : [
              Txt(labels.join(', '), TextStyles.body),
              Txt(
                [
                  Fmt.time(meal.at),
                  ?count,
                  if (kcal != null) kcalText(kcal.$1, kcal.$2),
                ].join(' · '),
                footnote,
                color: p.fg2,
              ),
            ],
    );
  }
}
