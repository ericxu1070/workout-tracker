import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../ui/pick_time.dart';
import '../food/food_log.dart';
import '../food/open_food_facts.dart';
import '../food/scanner.dart';
import '../log/app_state.dart';
import '../log/events.dart';
import '../log/streak.dart';
import '../log/time.dart';
import '../log/water.dart';
import '../platform/features.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import '../water/water_screen.dart';
import 'meal_sheet.dart';
import 'photos.dart';
import 'scan_sheet.dart';

sealed class _Sheet {
  const _Sheet();
}

final class _AddMeal extends _Sheet {
  const _AddMeal(
    this.photos,
    this.at,
    this.now,
    this.note, {
    this.camera = false,
  });

  final List<File> photos;
  final Stamp at;
  final Stamp now;
  final String? note;
  final bool camera;

  _AddMeal copyWith({List<File>? photos, Stamp? at}) =>
      _AddMeal(photos ?? this.photos, at ?? this.at, now, note, camera: camera);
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
    this.learn,
    this.forget,
    this.onMeals,
    this.photoTime = takenAt,
    this.scan = Scanner.scan,
    this.scanNoticeSeen = false,
    this.onScanNoticeSeen,
    this.waterGoalOverrideMl,
    this.cupMl = WaterLog.defaultCupMl,
    this.onCupSize,
    this.pace = false,
    this.wakeSec = WaterLog.defaultWakeSec,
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

  /// Teaches the food memory what a confirmed photo looks like.
  final void Function(File photo, FoodEstimate est)? learn;

  /// Drops deleted photos from the food memory.
  final void Function(List<String> photos)? forget;

  /// The meals after a save or a delete, for the meal reminder.
  final ValueChanged<List<Meal>>? onMeals;
  final Future<Stamp?> Function(File photo) photoTime;
  final Future<ScanResult> Function() scan;
  final bool scanNoticeSeen;
  final VoidCallback? onScanNoticeSeen;
  final int? waterGoalOverrideMl;
  final int cupMl;
  final ValueChanged<int>? onCupSize;

  /// Whether the water reminder is on, which shows today's pace.
  final bool pace;
  final int wakeSec;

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
  _Sheet? _sheet;
  _Sheet? _last;
  late var _noticeSeen = widget.scanNoticeSeen;
  (String, VoidCallback)? _undo;
  Timer? _undoTimer;

  Day get _today => widget.now().date;
  Day get _shownDay => _day ?? _today;

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }

  void _open(_Sheet s) => setState(() {
    _sheet = s;
    _last = s;
  });

  void _close() {
    if (_sheet case _AddMeal(:final photos)) _drop(photos);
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

  void _refresh(String? error) {
    final meals = widget.food.meals();
    setState(() {
      _meals = meals;
      _error = error;
    });
    widget.onMeals?.call(meals);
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

  Future<void> _addPhoto(bool camera, [Meal? meal]) async {
    final adding = _sheet is _AddMeal;
    if (meal == null && !adding) _day = null;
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
    final join = meal == null
        ? null
        : _meals
              .where((m) => m.at.epochSecond == meal.at.epochSecond)
              .firstOrNull;
    if (join != null) {
      return _save(() async {
        for (final p in picked) {
          await widget.food.addPhoto(join, p);
        }
      });
    }
    final now = widget.now();
    final times = camera
        ? const <Stamp?>[]
        : [for (final f in picked) await widget.photoTime(f)];
    if (!mounted) return;
    if (_sheet case final _AddMeal c) {
      return _open(c.copyWith(photos: [...c.photos, ...picked]));
    }
    if (camera) return _open(_AddMeal(picked, now, now, null, camera: true));
    final (at, note) = pickedTime(times, now);
    _open(_AddMeal(picked, at, now, note));
  }

  Future<void> _pickMealTime(_AddMeal s) async {
    final t = await widget.pickTime((hour: s.at.hour, minute: s.at.minute));
    if (t == null || !mounted) return;
    if (_sheet case final _AddMeal c) {
      _open(
        c.copyWith(
          at: Stamp(c.at.date, t.hour * 3600 + t.minute * 60, c.at.offset),
        ),
      );
    }
  }

  void _saveMeal(_AddMeal s) {
    if (!identical(_sheet, s)) return;
    setState(() {
      _sheet = null;
      _day = s.at.date.isBefore(_today) ? s.at.date : null;
    });
    _save(() => widget.food.add(s.photos, s.at));
  }

  void _confirm(File photo, FoodEstimate est) {
    widget.apply([est]);
    if (est.confirmed) widget.learn?.call(photo, est);
  }

  void _forget(List<File> photos) {
    final names = [for (final f in photos) photoName(f)];
    final undo = [
      for (final n in names)
        if (widget.state.foodEstimates[n] case final e? when e.confirmed)
          unconfirmed(e),
    ];
    if (undo.isNotEmpty) widget.apply(undo);
    widget.forget?.call(names);
    for (final f in photos) {
      FileImage(f).evict();
    }
  }

  Future<void> _deleteMeal(_MealOpen s) async {
    if (!identical(_sheet, s)) return;
    setState(() => _sheet = null);
    final meal = _fresh(s.meal);
    _forget(meal.photos);
    await widget.food.delete(meal);
    if (mounted) _refresh(_error);
  }

  Future<void> _removePhoto(_MealOpen s, File photo) async {
    if (!identical(_sheet, s)) return;
    _open(_MealOpen(s.meal, s.today));
    _forget([photo]);
    await widget.food.removePhoto(s.meal, photo);
    if (mounted) _refresh(_error);
  }

  Meal _fresh(Meal meal) =>
      _meals
          .where((m) => m.at.epochSecond == meal.at.epochSecond)
          .firstOrNull ??
      meal;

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
        final looking = _Scan(day, ScanLooking(digits));
        _open(looking);
        final Lookup found;
        try {
          found = await widget.lookup(digits);
        } on Object {
          if (mounted && identical(_sheet, looking)) {
            _open(_Scan(day, ScanStage.of(const Failed())));
          }
          return;
        }
        if (mounted && identical(_sheet, looking)) {
          _open(_Scan(day, ScanStage.of(found)));
        }
    }
  }

  void _addScanned(_Scan s) {
    if (!identical(_sheet, s)) return;
    if (s.stage case ScanFound(:final product, :final servings)) {
      widget.apply([
        scannedEstimate(widget.state, product, servings, _nowOn(s.day)),
      ]);
      setState(() => _sheet = null);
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
          onBack: () => setState(() => _water = false),
          onCupSize: widget.onCupSize,
          pace: widget.pace,
          wakeSec: widget.wakeSec,
        ),
      );
    }
    final shown = _sheet ?? _last;
    return Stack(
      children: [
        Positioned.fill(
          child: FoodPage(
            state: widget.state,
            meals: _meals,
            day: day,
            today: _today,
            error: _error,
            goalMl: WaterLog.goalMl(
              widget.state,
              day,
              widget.waterGoalOverrideMl,
            ),
            cupMl: widget.cupMl,
            onDay: (d) => setState(() => _day = d.isBefore(_today) ? d : null),
            onWater: () => setState(() => _water = true),
            onCup: _logCup,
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
        Positioned.fill(
          child: Sheet(
            visible: _sheet != null,
            onDismiss: _close,
            children: [if (shown != null) ..._sheetBody(shown)],
          ),
        ),
      ],
    );
  }

  List<Widget> _sheetBody(_Sheet s) => switch (s) {
    _AddMeal() => [
      SheetTitle('Add meal', body: s.note),
      Flexible(
        child: SingleChildScrollView(
          child: AddMealSheet(
            photos: s.photos,
            at: s.at,
            now: s.now,
            onAt: (at) => _open(s.copyWith(at: at)),
            onTime: () => _pickMealTime(s),
            onMore: () => _addPhoto(s.camera),
            onSave: () => _saveMeal(s),
          ),
        ),
      ),
    ],
    _MealOpen(delete: true) => [
      SheetTitle(
        'Delete this meal?',
        body: s.meal.photos.length == 1
            ? 'Its photo is deleted from this phone and cannot be recovered.'
            : 'Its ${s.meal.photos.length} photos are deleted from this phone '
                  'and cannot be recovered.',
      ),
      CancelOr(
        'Delete meal',
        () => _open(_MealOpen(s.meal, s.today)),
        () => _deleteMeal(s),
        destructive: true,
      ),
    ],
    _MealOpen(remove: final photo?) => [
      const SheetTitle(
        'Remove this photo?',
        body:
            'It is deleted from this phone and cannot be recovered. The meal '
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
          guesses: widget.guesses,
          onConfirm: _confirm,
          onAddPhoto: (camera) => _addPhoto(camera, _fresh(s.meal)),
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
          ScanFound(:final product) => _open(
            _Scan(s.day, ScanFound(product, n)),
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
/// day, one row per meal oldest first, and Take photo and Choose photo.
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
    required this.onScan,
    required this.onOpenScan,
    required this.onOpen,
    required this.onSnap,
    required this.onUpload,
    this.onBack,
    this.undo,
    this.error,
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
  final VoidCallback onScan;
  final ValueChanged<FoodEstimate> onOpenScan;
  final ValueChanged<Meal> onOpen;
  final VoidCallback onSnap;
  final VoidCallback onUpload;
  final VoidCallback? onBack;

  /// The undo bar, laid above the photo buttons so it never covers them.
  final Widget? undo;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final confirmed = confirmedEstimates(state.foodEstimates);
    final shown = [
      for (final m in meals)
        if (m.at.date == day) m,
    ];
    final scanned = [
      for (final s in scans(state.foodEstimates.values))
        if (s.$1.date == day) s,
    ];
    final intake = WaterLog.totalMlForDay(state, day);
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13;
    final pill = SmallPill(
      '+${WaterLog.formatVolume(cupMl)}',
      onCup,
      label: 'Log ${WaterLog.formatVolume(cupMl)} of water',
      writes: true,
    );
    final footnote = TextStyles.tabularOf(TextStyles.footnote);
    return PageFrame(
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?undo,
          BottomBar(
            children: [
              PillButton(
                'Take photo',
                onSnap,
                primary: true,
                glyph: Glyph.camera,
              ),
              PillButton('Choose photo', onUpload, glyph: Glyph.image),
            ],
          ),
        ],
      ),
      children: [
        if (onBack case final back?)
          NavRow(onBack: back)
        else
          const SizedBox(height: Sizes.row),
        Txt('Food', TextStyles.largeTitle),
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
                            p.separator,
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
        if (hasBarcodeScanner || scanned.isNotEmpty) ...[
          const GroupHeader('Packaged food'),
          Group(
            children: [
              for (final (i, (t, e)) in scanned.indexed)
                GroupRow(
                  first: i == 0,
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
                              '${e.kcalLow} kcal',
                            ].join(' · '),
                            footnote,
                            color: p.fg2,
                          ),
                        ],
                      ),
                    ),
                    GlyphIcon(Glyph.chevronRight, color: p.fg3, size: 20),
                  ],
                ),
              if (hasBarcodeScanner)
                GroupRow(
                  first: scanned.isEmpty,
                  onTap: onScan,
                  children: [
                    Txt('Scan barcode', TextStyles.body, color: p.accent),
                  ],
                ),
            ],
          ),
        ],
        if (shown.isEmpty) ...[
          const SizedBox(height: Space.xxl),
          Txt(
            day == today ? 'No meals yet today' : 'No meals logged',
            TextStyles.headline,
          ),
        ] else
          GroupHeader(
            '${shown.length} ${shown.length == 1 ? 'meal' : 'meals'}',
          ),
        for (final (i, m) in shown.indexed)
          GroupSlice(
            i,
            shown.length,
            child: GroupRow(
              first: i == 0,
              onTap: () => onOpen(m),
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MealPhoto(m.file, m.at, width: 72, height: 72),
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
      ],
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
              Txt(Fmt.time(meal.at), TextStyles.tabularOf(TextStyles.body)),
              if (count != null) Txt(count, TextStyles.footnote, color: p.fg2),
            ]
          : [
              Txt(labels.join(', '), TextStyles.body),
              Txt(
                [
                  Fmt.time(meal.at),
                  ?count,
                  if (kcal != null) '${kcal.$1}–${kcal.$2} kcal',
                ].join(' · '),
                footnote,
                color: p.fg2,
              ),
            ],
    );
  }
}
