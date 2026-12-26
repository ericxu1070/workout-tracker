import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../food/classifier.dart';
import '../food/food_log.dart';
import '../food/nutrition.dart';
import '../food/usual.dart';
import '../log/events.dart';
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';

/// How tall a meal's photo stands in its sheet at most, so a tall one leaves
/// its estimates in sight.
const mealPhotoMax = 320.0;

/// A typed or stepped [low] and [high] as a range: low at least 0, as black
/// coffee is, and high above it.
KcalRange editedRange(int low, int high) {
  final l = math.max(low, 0);
  return KcalRange(l, math.max(l + 1, high));
}

/// [low] to [high] kcal, or one number where they meet, as a scan's do.
String kcalText(int low, int high) =>
    low == high ? '$low kcal' : '$low–$high kcal';

/// The sum of the confirmed estimates of [meal]'s photos, or null when none
/// is confirmed.
(int, int)? mealKcal(Meal meal, Map<String, FoodEstimate> confirmed) {
  final ests = [for (final f in meal.photos) ?confirmed[photoName(f)]];
  if (ests.isEmpty) return null;
  return (
    ests.fold(0, (s, e) => s + e.kcalLow),
    ests.fold(0, (s, e) => s + e.kcalHigh),
  );
}

/// The sum of [meals]' confirmed calories and those of the foods logged
/// [again] with no photo, or null when none is confirmed.
(int, int)? groupKcal(
  Iterable<Meal> meals,
  Map<String, FoodEstimate> confirmed, [
  Iterable<FoodEstimate> again = const [],
]) {
  final all = [
    for (final m in meals) ?mealKcal(m, confirmed),
    for (final e in again) (e.kcalLow, e.kcalHigh),
  ];
  if (all.isEmpty) return null;
  return (all.fold(0, (s, k) => s + k.$1), all.fold(0, (s, k) => s + k.$2));
}

/// Unconfirmed guesses an earlier build logged are not the user's answer, so
/// they never show.
Map<String, FoodEstimate> confirmedEstimates(Map<String, FoodEstimate> all) => {
  for (final MapEntry(:key, :value) in all.entries)
    if (value.confirmed) key: value,
};

/// [e] taken back: the log keeps it unconfirmed.
FoodEstimate unconfirmed(FoodEstimate e) => FoodEstimate(
  meal: e.meal,
  label: e.label,
  kcalLow: e.kcalLow,
  kcalHigh: e.kcalHigh,
  barcode: e.barcode,
  brand: e.brand,
  servings: e.servings,
);

String photoName(File f) => f.uri.pathSegments.last;

/// The photo in [file], decoded no larger than fills [width] by [height]
/// pixels when cropped to them.
@immutable
class SmallPhoto extends FileImage {
  const SmallPhoto(super.file, this.width, this.height);

  final int width;
  final int height;

  /// Each photo's sizes shown so far, by its path.
  static final _shown = <String, Set<SmallPhoto>>{};

  /// Drops every size of [file] kept in memory, for a photo deleted.
  static void evictAll(File file) {
    FileImage(file).evict();
    for (final s in _shown.remove(file.path) ?? const <SmallPhoto>{}) {
      s.evict();
    }
  }

  /// A size of [file] ready in memory, if there is one.
  static SmallPhoto? ready(File file) => _shown[file.path]
      ?.where((s) => PaintingBinding.instance.imageCache.containsKey(s))
      .firstOrNull;

  @override
  Future<FileImage> obtainKey(ImageConfiguration configuration) {
    (_shown[file.path] ??= {}).add(this);
    return SynchronousFuture(this);
  }

  @override
  ImageStreamCompleter loadImage(FileImage key, ImageDecoderCallback decode) =>
      super.loadImage(
        key,
        (buffer, {getTargetSize}) => decode(
          buffer,
          getTargetSize: (w, h) {
            final k = math.max(width / w, height / h);
            return k >= 1
                ? ui.TargetImageSize(width: w, height: h)
                : ui.TargetImageSize(
                    width: (w * k).round(),
                    height: (h * k).round(),
                  );
          },
        ),
      );

  @override
  bool operator ==(Object other) =>
      other is SmallPhoto &&
      other.file.path == file.path &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(file.path, width, height);
}

/// A meal photo cropped to fill [width] by [height], the screen's width when
/// null; with [maxHeight] it spans the width at its own shape, cropped only
/// past [maxHeight].
class MealPhoto extends StatefulWidget {
  const MealPhoto(
    this.file,
    this.at, {
    super.key,
    this.width,
    this.height,
    this.maxHeight,
    this.radius = Radii.md,
    this.label,
    this.onShown,
  });

  /// Hears the photo decoded, which can change its height under a
  /// [maxHeight].
  final VoidCallback? onShown;
  final File file;
  final Stamp at;

  /// What a screen reader says for it; a meal's time by default.
  final String? label;
  final double? width;
  final double? height;
  final double? maxHeight;
  final double radius;

  @override
  State<MealPhoto> createState() => _MealPhotoState();
}

class _MealPhotoState extends State<MealPhoto> {
  ImageStream? _stream;
  ImageInfo? _info;
  late final _listener = ImageStreamListener((info, _) {
    if (!mounted) return info.dispose();
    if (_info == null) widget.onShown?.call();
    setState(() {
      _info?.dispose();
      _info = info;
    });
  }, onError: (_, _) {});

  /// The photo at the size it is drawn, or all of it with a
  /// [MealPhoto.maxHeight], over any size of it already in memory.
  void _resolve() {
    final file = widget.file;
    final config = createLocalImageConfiguration(context);
    if (widget.maxHeight == null) {
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final width = widget.width ?? MediaQuery.sizeOf(context).width;
      return _show(
        SmallPhoto(
          file,
          (width * dpr).ceil(),
          (widget.height! * dpr).ceil(),
        ).resolve(config),
      );
    }
    final whole = FileImage(file);
    if (_info == null &&
        !PaintingBinding.instance.imageCache.containsKey(whole)) {
      if (SmallPhoto.ready(file) case final small?) {
        _show(small.resolve(config));
      }
    }
    _show(whole.resolve(config));
  }

  void _show(ImageStream s) {
    if (s.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = s..addListener(_listener);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(MealPhoto old) {
    super.didUpdateWidget(old);
    if (old.file.path != widget.file.path ||
        old.width != widget.width ||
        old.height != widget.height) {
      _resolve();
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _info?.image;
    Widget box(double? w, double? h) => SizedBox(
      width: w,
      height: h,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: image == null
            ? ColoredBox(color: RepsilonTheme.of(context).fill)
            : RawImage(image: image, fit: BoxFit.cover),
      ),
    );
    return Semantics(
      image: true,
      label: widget.label ?? 'Meal at ${Fmt.time(widget.at)}',
      child: switch (widget.maxHeight) {
        final max? => LayoutBuilder(
          builder: (context, c) => box(
            c.maxWidth,
            math.min(
              image == null
                  ? c.maxWidth * 4 / 3
                  : c.maxWidth * image.height / image.width,
              max,
            ),
          ),
        ),
        null => box(widget.width, widget.height),
      },
    );
  }
}

/// A photo taken or picked for a new meal, at its own time; [note] says why
/// that time is not the photo's own.
typedef Shot = ({File file, Stamp at, String? note});

/// New meals before they are saved, one per photo: one photo large, or a
/// sideways row with each photo's time where a tap selects one; the selected
/// photo's day and time, which the user can change, Add another photo, and
/// Save, which waits for every time to be not in the future.
class AddMealSheet extends StatelessWidget {
  const AddMealSheet({
    super.key,
    required this.shots,
    required this.selected,
    required this.now,
    required this.onSelect,
    required this.onAt,
    required this.onTime,
    required this.onMore,
    required this.onSave,
  });

  final List<Shot> shots;
  final int selected;
  final Stamp now;
  final ValueChanged<int> onSelect;
  final ValueChanged<Stamp> onAt;
  final VoidCallback onTime;
  final VoidCallback onMore;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final at = shots[selected].at;
    final future = shots.any((s) => s.at.isAfter(now));
    final next = Stamp(at.date.plusDays(1), at.secondOfDay, at.offset);
    final n = shots.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        if (n == 1)
          MealPhoto(shots.single.file, at, height: 180, radius: Radii.lg)
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.sm,
              children: [
                for (final (i, s) in shots.indexed)
                  _InView(
                    shown: i == selected,
                    child: Pressable(
                      onTap: () => onSelect(i),
                      selected: i == selected,
                      label: 'Meal ${i + 1} of $n, ${Fmt.time(s.at)}',
                      scale: 1,
                      child: Column(
                        spacing: Space.xs,
                        children: [
                          DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              border: i == selected
                                  ? Border.all(color: p.accent, width: 3)
                                  : null,
                              borderRadius: BorderRadius.circular(Radii.lg),
                            ),
                            child: MealPhoto(
                              s.file,
                              s.at,
                              width: 135,
                              height: 180,
                              radius: Radii.lg,
                            ),
                          ),
                          Txt(
                            Fmt.time(s.at),
                            TextStyles.tabularOf(TextStyles.footnote),
                            color: s.at.isAfter(now)
                                ? p.red
                                : i == selected
                                ? p.accent
                                : p.fg2,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Row(
          children: [
            MiniStep(
              Glyph.chevronLeft,
              'Day before',
              () =>
                  onAt(Stamp(at.date.minusDays(1), at.secondOfDay, at.offset)),
            ),
            Expanded(
              child: Txt(
                Fmt.day(at.date, now.date),
                TextStyles.body,
                align: TextAlign.center,
              ),
            ),
            MiniStep(
              Glyph.chevronRight,
              'Day after',
              () => onAt(next),
              enabled: !next.isAfter(now),
            ),
          ],
        ),
        PillButton(Fmt.time(at), onTime, onSurface: true),
        PillButton('Add another photo', onMore, onSurface: true),
        PillButton(
          future
              ? 'Choose an earlier time'
              : n == 1
              ? 'Save meal'
              : 'Save $n meals',
          onSave,
          primary: true,
          enabled: !future,
          writes: true,
        ),
      ],
    );
  }
}

/// Scrolls the row [child] sits in to it whenever it becomes [shown].
class _InView extends StatefulWidget {
  const _InView({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  State<_InView> createState() => _InViewState();
}

class _InViewState extends State<_InView> {
  void _show() {
    if (!widget.shown) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final on = Motion.on(context);
      Scrollable.of(context).position.ensureVisible(
        context.findRenderObject()!,
        alignment: 0.5,
        duration: on ? Motion.sheetIn : Duration.zero,
        curve: Motion.sheetEase,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(_InView old) {
    super.didUpdateWidget(old);
    if (!old.shown) _show();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Guesses for a photo: the food memory's first, then the model's.
typedef Guesses = Future<List<Prediction>> Function(File photo);

/// How long a food in the meal sheet ignores taps after it appears or moves:
/// the sheet's rise and a little more.
const pickHold = Duration(milliseconds: 400);

/// The meal sheet, as tall as the screen allows so that nothing in it moves
/// as guesses arrive: each photo large with its own estimates to confirm or
/// edit, paged when an older meal has several; Delete
/// meal and Save meal stay pinned under the scroll and give way to an open
/// estimate editor's own Cancel and Save. A changed edit still open when its
/// photo leaves is saved.
class MealSheet extends StatefulWidget {
  const MealSheet({
    super.key,
    required this.meal,
    required this.today,
    required this.estimates,
    required this.guesses,
    required this.onConfirm,
    required this.onPick,
    required this.onRemovePhoto,
    required this.onDelete,
    required this.onDone,
    this.usual = const [],
    this.startKcal,
  });

  final Meal meal;
  final Day today;

  /// The foods the user logs most at this meal's time of day.
  final List<Usual> usual;

  /// Where an unknown food's calories start, learned from the user's meals.
  final KcalRange? startKcal;

  /// The confirmed estimates by photo name.
  final Map<String, FoodEstimate> estimates;
  final Guesses guesses;
  final void Function(File photo, FoodEstimate est) onConfirm;

  /// Hears a usual food or a guess tapped; [onConfirm] hears a typed estimate.
  final void Function(File photo, FoodEstimate est) onPick;
  final ValueChanged<File> onRemovePhoto;
  final VoidCallback onDelete;
  final VoidCallback onDone;

  @override
  State<MealSheet> createState() => _MealSheetState();
}

class _MealSheetState extends State<MealSheet>
    with SingleTickerProviderStateMixin {
  final _editing = <String>{};
  final _scroll = ScrollController();
  late final _shift = AnimationController.unbounded(vsync: this);
  var _page = 0;
  var _more = false;

  int get _last => widget.meal.photos.length - 1;
  double get _at => math.min(_page, _last) + _shift.value;

  void _land() {
    final to = _at.round().clamp(0, _last);
    _shift.value = 0;
    if (to == _page) return;
    setState(() {
      _page = to;
      _editing.clear();
    });
  }

  void _go(int page, [double velocity = 0]) {
    final to = (page.clamp(0, _last) - math.min(_page, _last)).toDouble();
    if (!Motion.on(context)) {
      _shift.value = to;
      return _land();
    }
    _shift
        .animateWith(SpringSimulation(Motion.pages, _shift.value, to, velocity))
        .then((_) => _land());
  }

  void _drag(double dx, double step) {
    _shift.stop();
    _shift.value =
        (_at - dx / step).clamp(0.0, _last.toDouble()) - math.min(_page, _last);
  }

  void _fling(double v, double step) {
    final pages = -v / step;
    final lean = v.abs() < kMinFlingVelocity ? 0.0 : pages.sign * 0.5;
    _go((_at + lean).round(), pages);
  }

  @override
  void didUpdateWidget(MealSheet old) {
    super.didUpdateWidget(old);
    final photos = old.meal.photos;
    final name = photoName(photos[math.min(_page, photos.length - 1)]);
    if (photoName(widget.meal.photos[math.min(_page, _last)]) == name) return;
    final at = widget.meal.photos.indexWhere((f) => photoName(f) == name);
    if (at >= 0) _page = at;
  }

  void _onEditing(File photo, bool on) {
    final name = photoName(photo);
    if (_editing.contains(name) == on) return;
    setState(() => on ? _editing.add(name) : _editing.remove(name));
  }

  bool _measure(Notification n) {
    final metrics = switch (n) {
      ScrollMetricsNotification(:final metrics) => metrics,
      ScrollUpdateNotification(:final metrics) => metrics,
      _ => null,
    };
    if (metrics == null) return false;
    final more = metrics.extentAfter > 0;
    if (more != _more) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _more = more);
      });
    }
    return false;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _shift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final meal = widget.meal;
    final n = meal.photos.length;
    final kcal = mealKcal(meal, widget.estimates);
    final pages = [
      for (final photo in meal.photos)
        PhotoEstimates(
          meal: meal,
          photo: photo,
          removable: n > 1,
          estimate: widget.estimates[photoName(photo)],
          guesses: widget.guesses,
          onConfirm: widget.onConfirm,
          onPick: widget.onPick,
          onRemove: () => widget.onRemovePhoto(photo),
          onEditing: _onEditing,
          usual: widget.usual,
          startKcal: widget.startKcal,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        Txt(Fmt.weighInTime(meal.at, widget.today), TextStyles.title2),
        if (n > 1)
          Txt(
            '$n photos${kcal == null ? '' : ' · ${kcalText(kcal.$1, kcal.$2)}'}',
            TextStyles.tabularOf(TextStyles.subhead),
            color: p.fg2,
          ),
        Expanded(
          child: NotificationListener<Notification>(
            onNotification: _measure,
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.lg,
                children: [
                  if (n > 1)
                    AnimatedBuilder(
                      animation: _shift,
                      builder: (context, _) {
                        final page = _at.round().clamp(0, _last);
                        return Row(
                          children: [
                            MiniStep(
                              Glyph.chevronLeft,
                              'Previous photo',
                              () => _go(page - 1),
                              enabled: page > 0,
                            ),
                            Expanded(
                              child: Txt(
                                'Photo ${page + 1} of $n',
                                TextStyles.tabularOf(TextStyles.body),
                                align: TextAlign.center,
                              ),
                            ),
                            MiniStep(
                              Glyph.chevronRight,
                              'Next photo',
                              () => _go(page + 1),
                              enabled: page < n - 1,
                            ),
                          ],
                        );
                      },
                    ),
                  LayoutBuilder(
                    builder: (context, c) {
                      final step = c.maxWidth + Space.lg;
                      return GestureDetector(
                        onHorizontalDragStart: n < 2
                            ? null
                            : (_) => _shift.stop(),
                        onHorizontalDragUpdate: n < 2
                            ? null
                            : (d) => _drag(d.primaryDelta ?? 0, step),
                        onHorizontalDragEnd: n < 2
                            ? null
                            : (d) => _fling(d.primaryVelocity ?? 0, step),
                        child: ClipRect(
                          child: AnimatedBuilder(
                            animation: _shift,
                            builder: (context, _) {
                              final at = _at;
                              return Stack(
                                fit: StackFit.passthrough,
                                children: [
                                  for (final i in {at.floor(), at.ceil()})
                                    if (i >= 0 && i < n)
                                      Transform.translate(
                                        key: ValueKey(
                                          photoName(meal.photos[i]),
                                        ),
                                        offset: Offset((i - at) * step, 0),
                                        child: pages[i],
                                      ),
                                ],
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_editing.isEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.lg,
            children: [
              Opacity(opacity: _more ? 1 : 0, child: const Hairline()),
              PillWithRound(
                PillButton('Save meal', widget.onDone, primary: true),
                glyph: Glyph.trash,
                label: 'Delete meal',
                onTap: widget.onDelete,
                danger: true,
              ),
            ],
          ),
      ],
    );
  }
}

/// One photo of [meal] with its own estimates; [removable] offers to remove
/// it from the meal. [onEditing] hears when its estimate editor opens and
/// closes.
class PhotoEstimates extends StatefulWidget {
  const PhotoEstimates({
    super.key,
    required this.meal,
    required this.photo,
    required this.removable,
    required this.estimate,
    required this.guesses,
    required this.onConfirm,
    required this.onPick,
    required this.onRemove,
    required this.onEditing,
    this.usual = const [],
    this.startKcal,
  });

  final Meal meal;
  final File photo;
  final bool removable;
  final List<Usual> usual;
  final KcalRange? startKcal;
  final FoodEstimate? estimate;
  final Guesses guesses;
  final void Function(File photo, FoodEstimate est) onConfirm;
  final void Function(File photo, FoodEstimate est) onPick;
  final VoidCallback onRemove;
  final void Function(File photo, bool on) onEditing;

  @override
  State<PhotoEstimates> createState() => _PhotoEstimatesState();
}

class _PhotoEstimatesState extends State<PhotoEstimates> {
  /// Null while the guesses are on their way, which keeps their room.
  List<Prediction>? _suggestions;
  Timer? _moved;
  Timer? _guessed;
  var _editing = false;
  var _label = '';
  var _low = 500;
  var _high = 700;
  (String, int, int) _opened = ('', 0, 0);

  @override
  void initState() {
    super.initState();
    _hold();
    widget.guesses(widget.photo).then(_guess, onError: (_) => _guess(const []));
  }

  @override
  void didUpdateWidget(PhotoEstimates old) {
    super.didUpdateWidget(old);
    if ((old.estimate == null) != (widget.estimate == null)) _hold();
  }

  void _hold() {
    _moved?.cancel();
    _moved = Timer(pickHold, () {});
  }

  void _guess(List<Prediction> found) {
    if (!mounted) return;
    _guessed = Timer(pickHold, () {});
    setState(() => _suggestions = found);
  }

  void _pick(FoodEstimate est, {bool guess = false}) {
    if (_moved!.isActive || guess && _guessed!.isActive) return;
    widget.onPick(widget.photo, est);
  }

  @override
  void dispose() {
    _moved?.cancel();
    _guessed?.cancel();
    if (_editing && (_label, _low, _high) != _opened) {
      final (confirm, photo, est) = (widget.onConfirm, widget.photo, _edited);
      scheduleMicrotask(() => confirm(photo, est));
    }
    super.dispose();
  }

  String get _name => photoName(widget.photo);

  void _edit(String label, int low, int high) {
    setState(() {
      _label = label;
      _low = low;
      _high = high;
      _opened = (label, low, high);
      _editing = true;
    });
    widget.onEditing(widget.photo, true);
  }

  void _close() {
    setState(() => _editing = false);
    widget.onEditing(widget.photo, false);
  }

  void _keepRange() => setState(() {
    final r = editedRange(_low, _high);
    _low = r.low;
    _high = r.high;
  });

  FoodEstimate get _edited {
    final r = editedRange(_low, _high);
    final label = _label.trim();
    return FoodEstimate(
      meal: _name,
      label: label.isEmpty ? 'Meal' : label,
      kcalLow: r.low,
      kcalHigh: r.high,
      confirmed: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final est = widget.estimate;
    final photo = MealPhoto(
      widget.photo,
      widget.meal.at,
      maxHeight: mealPhotoMax,
      radius: Radii.lg,
      onShown: _hold,
    );
    if (_editing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.lg,
        children: [
          photo,
          Txt('Edit estimate', TextStyles.headline),
          const SizedBox(height: Space.sm),
          NameField(
            _label,
            (v) => setState(() => _label = v),
            placeholder: 'Food name',
            max: 100,
          ),
          const SizedBox(height: Space.sm),
          Group(
            children: [
              KcalRow(
                'Low',
                _low,
                first: true,
                onSet: (v) => setState(() => _low = v),
                onDone: _keepRange,
              ),
              KcalRow(
                'High',
                _high,
                first: false,
                onSet: (v) => setState(() => _high = v),
                onDone: _keepRange,
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          PillWithRound(
            PillButton('Save', () {
              widget.onConfirm(widget.photo, _edited);
              _close();
            }, primary: true),
            glyph: Glyph.x,
            label: 'Cancel',
            onTap: _close,
          ),
        ],
      );
    }
    final usual = {
      for (final u in widget.usual) u.last.label.trim().toLowerCase(),
    };
    final suggestions = [
      for (final g in _suggestions ?? const <Prediction>[])
        if (!usual.contains(g.label.trim().toLowerCase())) g,
    ];
    final waiting = _suggestions == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.lg,
      children: [
        photo,
        if (est != null) ...[
          const GroupHeader('Confirmed estimate'),
          Group(
            children: [
              GroupRow(
                first: true,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Txt(est.label, TextStyles.headline),
                        Txt(
                          kcalText(est.kcalLow, est.kcalHigh),
                          TextStyles.subhead,
                          color: p.fg2,
                        ),
                      ],
                    ),
                  ),
                  SmallPill(
                    'Edit',
                    () => _edit(est.label, est.kcalLow, est.kcalHigh),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
        ],
        if (widget.usual.isNotEmpty) ...[
          const GroupHeader('Your usual'),
          Group(
            children: [
              for (final (i, u) in widget.usual.indexed)
                GroupRow(
                  first: i == 0,
                  onTap: () => _pick(again(u, _name)),
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Txt(u.last.label, TextStyles.body),
                          Txt(
                            kcalText(u.last.kcalLow, u.last.kcalHigh),
                            TextStyles.caption,
                            color: p.fg2,
                          ),
                        ],
                      ),
                    ),
                    if (est?.label == u.last.label)
                      GlyphIcon(Glyph.check, color: p.accent, size: 18)
                    else
                      GlyphIcon(Glyph.chevronRight, color: p.fg3, size: 16),
                  ],
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
        ],
        if (waiting || suggestions.isNotEmpty)
          GroupHeader(est != null ? 'Other suggestions' : 'Top estimates'),
        if (waiting || suggestions.isNotEmpty || est == null)
          Group(
            children: [
              if (waiting)
                for (var i = 0; i < 3; i++)
                  GroupRow(
                    first: i == 0,
                    children: [
                      ExcludeSemantics(
                        child: Column(
                          children: [
                            Txt(' ', TextStyles.body),
                            Txt(' ', TextStyles.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
              for (final (i, g) in suggestions.indexed)
                GroupRow(
                  first: i == 0,
                  onTap: () => _pick(g.toEstimate(_name), guess: true),
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Txt(g.label, TextStyles.body),
                          Txt(
                            [?g.why, g.kcalRange.formatted].join(' · '),
                            TextStyles.caption,
                            color: p.fg2,
                          ),
                        ],
                      ),
                    ),
                    if (est?.label == g.label)
                      GlyphIcon(Glyph.check, color: p.accent, size: 18)
                    else
                      GlyphIcon(Glyph.chevronRight, color: p.fg3, size: 16),
                  ],
                ),
              if (est == null)
                GroupRow(
                  first: !waiting && suggestions.isEmpty,
                  onTap: () {
                    final kcal =
                        widget.startKcal ?? suggestions.firstOrNull?.kcalRange;
                    _edit('', kcal?.low ?? 500, kcal?.high ?? 700);
                  },
                  children: [
                    Expanded(
                      child: Txt(
                        'Custom estimate',
                        TextStyles.body,
                        color: p.accent,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        if (widget.removable) ...[
          const SizedBox(height: Space.lg),
          Group(
            children: [
              GroupRow(
                first: true,
                onTap: widget.onRemove,
                children: [Txt('Remove photo', TextStyles.body, color: p.red)],
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// A calorie bound in a [Group], turned in steps of 25; [onDone] runs as it
/// stops turning or is typed.
class KcalRow extends StatelessWidget {
  const KcalRow(
    this.label,
    this.kcal, {
    super.key,
    required this.first,
    required this.onSet,
    required this.onDone,
  });

  final String label;
  final int kcal;
  final bool first;
  final ValueChanged<int> onSet;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => GroupRow(
    first: first,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Txt(label, TextStyles.body, maxLines: 1),
            Txt(
              'kcal',
              TextStyles.footnote,
              color: RepsilonTheme.of(context).fg2,
              maxLines: 1,
            ),
          ],
        ),
      ),
      NumberField(
        kcal == 0 ? '' : '$kcal',
        (v) {
          final digits = v.replaceAll(RegExp('[^0-9]'), '');
          onSet(
            int.tryParse(digits.substring(0, math.min(4, digits.length))) ?? 0,
          );
        },
        width: 80,
        label: '$label kcal',
        wheel: const WheelRange(0, 3000, step: 25, start: 0),
        onCommit: onDone,
      ),
    ],
  );
}
