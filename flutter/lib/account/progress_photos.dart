import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../food_ui/meal_sheet.dart' show MealPhoto;
import '../food_ui/photos.dart' as picker;
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'progress_camera.dart';
import 'timelapse.dart';

/// The progress photos' folder under the app's files, which
/// `data_extraction_rules.xml` keeps out of every backup and transfer.
const progressFolder = 'progress';

/// [d] as a progress photo is dated: Nov 8, with the year when it is not
/// [today]'s.
String photoDate(Day d, Day today) =>
    d.year == today.year ? Fmt.shortDate(d) : '${Fmt.shortDate(d)}, ${d.year}';

/// The progress photos in [photos], a folder in the app's private storage
/// named for each photo's time (as meal photos are), so the folder is their
/// only record: never the log, the gallery, a backup or a sync. Newest
/// first, each opens full screen to swipe between, save to the gallery or
/// delete with undo; Compare sets two side by side, and Play timelapse
/// shows them all in order. Take photo opens [lens] with the last photo
/// over it as a guide, or the system camera where there is no [lens].
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({
    super.key,
    required this.photos,
    required this.source,
    required this.now,
    required this.onBack,
    this.saveToGallery,
    this.saveVideo,
    this.lens,
    this.takenAt = picker.takenAt,
  });

  final FoodLog photos;
  final picker.PhotoSource source;
  final Stamp Function() now;
  final VoidCallback onBack;

  /// Null where the phone has no gallery to save to.
  final Future<void> Function(File photo)? saveToGallery;

  /// Null where the phone has no gallery to save to.
  final Future<void> Function(TimelapseVideo video)? saveVideo;
  final Lens? lens;
  final Future<Stamp?> Function(File photo) takenAt;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  late List<Meal> _shots = _list();
  var _adding = false;
  int? _viewing;
  List<Meal>? _picked;
  var _comparing = false;
  var _shooting = false;
  var _playing = false;
  String? _note;
  var _noteBad = false;
  Meal? _deleted;
  Timer? _undoTimer;
  var _pages = PageController();

  @override
  void initState() {
    super.initState();
    _purge();
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    _purge();
    _pages.dispose();
    super.dispose();
  }

  List<Meal> _list() => widget.photos.meals().reversed.toList();

  static File _bin(File f) => File('${f.path}.deleted');

  void _purge() {
    final dir = widget.photos.dir;
    if (!dir.existsSync()) return;
    for (final f in dir.listSync().whereType<File>()) {
      if (f.path.endsWith('.deleted')) f.deleteSync();
    }
  }

  void _say(String? note, {bool bad = false}) => setState(() {
    _note = note;
    _noteBad = bad;
  });

  Future<void> _add(bool camera) async {
    setState(() {
      _adding = false;
      _shooting = camera && widget.lens != null;
    });
    _say(null);
    if (_shooting) return;
    final List<File> picked;
    try {
      picked = camera
          ? [?await widget.source.camera()]
          : await widget.source.gallery();
    } on Object {
      if (mounted) {
        _say(camera ? 'No camera app found.' : 'Photo not added.', bad: true);
      }
      return;
    }
    final now = widget.now();
    try {
      for (final f in picked) {
        final taken = camera ? null : await widget.takenAt(f);
        await widget.photos.add([
          f,
        ], taken == null || taken.isAfter(now) ? now : taken);
      }
    } on Object {
      if (mounted) _say('Photo not saved.', bad: true);
    }
    if (mounted) setState(() => _shots = _list());
  }

  Future<void> _shot(File shot) async {
    setState(() => _shooting = false);
    try {
      await widget.photos.add([shot], widget.now());
    } on Object {
      if (mounted) _say('Photo not saved.', bad: true);
    }
    if (mounted) setState(() => _shots = _list());
  }

  void _delete(Meal shot) {
    _forget();
    shot.file.renameSync(_bin(shot.file).path);
    _undoTimer = Timer(const Duration(seconds: 8), _forget);
    setState(() {
      _deleted = shot;
      _shots = _list();
      if (_shots.isEmpty) {
        _viewing = null;
      } else if (_viewing case final v?) {
        _viewing = v.clamp(0, _shots.length - 1);
      }
    });
  }

  void _undo() {
    final shot = _deleted;
    _undoTimer?.cancel();
    if (shot == null) return;
    final bin = _bin(shot.file);
    if (bin.existsSync()) bin.renameSync(shot.file.path);
    setState(() {
      _deleted = null;
      _shots = _list();
    });
  }

  void _forget() {
    _undoTimer?.cancel();
    final shot = _deleted;
    if (shot == null) return;
    final bin = _bin(shot.file);
    if (bin.existsSync()) bin.deleteSync();
    if (mounted) setState(() => _deleted = null);
  }

  Future<void> _save(Meal shot) async {
    try {
      await widget.saveToGallery!(shot.file);
      if (mounted) _say('Saved to the gallery.');
    } on Object {
      if (mounted) _say('Photo not saved to the gallery.', bad: true);
    }
  }

  void _open(int i) {
    _say(null);
    _pages.dispose();
    setState(() {
      _pages = PageController(initialPage: i);
      _viewing = i;
    });
  }

  void _pick(Meal shot) => setState(() {
    final picked = _picked ?? [];
    _picked = picked.contains(shot)
        ? [
            for (final s in picked)
              if (s != shot) s,
          ]
        : picked.length < 2
        ? [...picked, shot]
        : [picked.last, shot];
  });

  bool get _covered =>
      _viewing != null ||
      _comparing ||
      _picked != null ||
      _shooting ||
      _playing;

  void _back() => setState(() {
    if (_shooting) {
      _shooting = false;
    } else if (_playing) {
      _playing = false;
    } else if (_comparing) {
      _comparing = false;
    } else if (_viewing != null) {
      _viewing = null;
      _say(null);
    } else {
      _picked = null;
    }
  });

  Widget _undoBar({required bool viewer}) => UndoBar(
    _deleted == null || viewer != (_viewing != null) ? null : 'Photo deleted',
    _undo,
    onDismiss: _forget,
  );

  @override
  Widget build(BuildContext context) {
    final today = widget.now().date;
    return PopScope(
      canPop: !_covered && !_adding,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_adding) return setState(() => _adding = false);
        _back();
      },
      child: Stack(
        children: [
          Positioned.fill(child: _grid(context, today)),
          if (_viewing case final v?)
            Positioned.fill(child: _viewer(context, v, today)),
          if (_comparing)
            if (_picked case [final a, final b])
              Positioned.fill(child: _compare(context, a, b, today)),
          if (_playing)
            Positioned.fill(
              child: TimelapseView(
                shots: _shots.reversed.toList(),
                dateOf: (s) => photoDate(s.at.date, today),
                save: widget.saveVideo,
                onBack: _back,
              ),
            ),
          if (_shooting)
            if (widget.lens case final lens?)
              Positioned.fill(
                child: CameraView(
                  lens: lens,
                  ghost: _shots.firstOrNull?.file,
                  onShot: _shot,
                  onBack: _back,
                ),
              ),
          Positioned.fill(
            child: Sheet(
              visible: _adding,
              onDismiss: () => setState(() => _adding = false),
              children: [
                SheetTitle(
                  'Add a progress photo',
                  body: widget.lens == null
                      ? 'Stand in the same spot and light each time, so the '
                            'photos compare.'
                      : 'Stand in the same spot and light each time. The '
                            'camera shows your last photo faintly, so the '
                            'next one lines up.',
                ),
                PillPair(
                  'Choose photo',
                  () => _add(false),
                  'Take photo',
                  () => _add(true),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _grid(BuildContext context, Day today) {
    final p = RepsilonTheme.of(context);
    final picked = _picked;
    return PageFrame(
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _undoBar(viewer: false),
          BottomBar(
            children: picked == null
                ? [
                    PillButton(
                      'Add photo',
                      () => setState(() => _adding = true),
                      primary: true,
                      glyph: Glyph.plus,
                    ),
                    if (_shots.length >= 2)
                      PillButton('Compare', () => setState(() => _picked = [])),
                  ]
                : [
                    PillButton('Cancel', () => setState(() => _picked = null)),
                    PillButton(
                      'Compare',
                      () => setState(() => _comparing = true),
                      primary: true,
                      enabled: picked.length == 2,
                    ),
                  ],
          ),
        ],
      ),
      children: [
        NavRow(onBack: picked == null ? widget.onBack : _back),
        Txt('Progress photos', TextStyles.largeTitle),
        const SizedBox(height: Space.sm),
        Txt(
          'They stay in the app, out of the gallery and every backup, and '
          'go when the app is uninstalled. Save one to the gallery to keep '
          'it.',
          TextStyles.footnote,
          color: p.fg2,
        ),
        if (_note case final n? when _viewing == null) ...[
          const SizedBox(height: Space.sm),
          Txt(n, TextStyles.footnote, color: _noteBad ? p.red : p.fg2),
        ],
        const SizedBox(height: Space.xxl),
        if (_shots.isEmpty)
          const EmptyState(
            'No progress photos yet',
            'Add one every few weeks and compare them side by side.',
          )
        else ...[
          if (picked == null && _shots.length >= 2) ...[
            PillButton(
              'Play timelapse',
              () => setState(() => _playing = true),
              glyph: Glyph.play,
            ),
            const SizedBox(height: Space.lg),
          ],
          if (picked != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Txt(switch (picked.length) {
                0 => 'Pick two photos to compare.',
                1 => 'Pick one more.',
                _ => 'Ready to compare.',
              }, TextStyles.headline),
            ),
          LayoutBuilder(
            builder: (context, c) {
              final columns = MediaQuery.textScalerOf(context).scale(10) > 13
                  ? 2
                  : 3;
              final w = (c.maxWidth - Space.sm * (columns - 1)) / columns;
              return Wrap(
                spacing: Space.sm,
                runSpacing: Space.md,
                children: [
                  for (final (i, shot) in _shots.indexed)
                    SizedBox(
                      width: w,
                      child: _Tile(
                        shot,
                        photoDate(shot.at.date, today),
                        picked: picked?.contains(shot),
                        onTap: () => picked == null ? _open(i) : _pick(shot),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _viewer(BuildContext context, int at, Day today) {
    final p = RepsilonTheme.of(context);
    final shot = _shots[at];
    final save = widget.saveToGallery;
    return ColoredBox(
      color: p.bg,
      child: Padding(
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              child: NavRow(
                onBack: _back,
                trailing: Txt(
                  '${at + 1} of ${_shots.length}',
                  TextStyles.tabularOf(TextStyles.footnote),
                  color: p.fg2,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.md,
              ),
              child: Txt(photoDate(shot.at.date, today), TextStyles.title2),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => PageView.builder(
                  controller: _pages,
                  itemCount: _shots.length,
                  onPageChanged: (i) => setState(() {
                    _viewing = i;
                    _note = null;
                  }),
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                    child: Center(
                      child: MealPhoto(
                        _shots[i].file,
                        _shots[i].at,
                        maxHeight: c.maxHeight,
                        radius: Radii.lg,
                        label:
                            'Progress photo, '
                            '${photoDate(_shots[i].at.date, today)}',
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_note case final n?)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.md,
                  Space.lg,
                  0,
                ),
                child: Txt(
                  n,
                  TextStyles.footnote,
                  color: _noteBad ? p.red : p.fg2,
                ),
              ),
            _undoBar(viewer: true),
            BottomBar(
              children: [
                if (save != null)
                  PillButton(
                    'Save to gallery',
                    () => _save(shot),
                    glyph: Glyph.image,
                  ),
                PillButton(
                  'Delete',
                  () => _delete(shot),
                  danger: true,
                  glyph: Glyph.trash,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _compare(BuildContext context, Meal a, Meal b, Day today) {
    final p = RepsilonTheme.of(context);
    final pair = a.at.isBefore(b.at) ? [a, b] : [b, a];
    return ColoredBox(
      color: p.bg,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          MediaQuery.paddingOf(context).top,
          Space.lg,
          Space.lg + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NavRow(onBack: _back),
            Txt('Compare', TextStyles.largeTitle),
            const SizedBox(height: Space.lg),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.sm,
                children: [
                  for (final shot in pair)
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, c) => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: Space.sm,
                          children: [
                            MealPhoto(
                              shot.file,
                              shot.at,
                              maxHeight: c.maxHeight * 0.75,
                              radius: Radii.lg,
                              label:
                                  'Progress photo, '
                                  '${photoDate(shot.at.date, today)}',
                            ),
                            Txt(
                              photoDate(shot.at.date, today),
                              TextStyles.headline,
                              align: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(
    this.shot,
    this.date, {
    required this.picked,
    required this.onTap,
  });

  final Meal shot;
  final String date;

  /// Null outside Compare's picking.
  final bool? picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Pressable(
      onTap: onTap,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(Radii.lg)),
      ),
      selected: picked,
      label: 'Progress photo, $date',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.xs,
        children: [
          AspectRatio(
            aspectRatio: 3 / 4,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MealPhoto(shot.file, shot.at, radius: Radii.lg, label: date),
                if (picked case final on?)
                  Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.all(Space.sm),
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          shape: CircleBorder(
                            side: BorderSide(
                              color: Shades.white,
                              width: Sizes.focusRing,
                            ),
                          ),
                          color: on ? p.accent : p.scrim,
                        ),
                        child: SizedBox.square(
                          dimension: Sizes.icon + Space.xs,
                          child: on
                              ? Center(
                                  child: GlyphIcon(
                                    Glyph.check,
                                    color: p.onAccent,
                                    size: Sizes.smallGlyph - Space.xs,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.xs),
            child: Txt(date, TextStyles.footnote, color: p.fg2),
          ),
        ],
      ),
    );
  }
}
