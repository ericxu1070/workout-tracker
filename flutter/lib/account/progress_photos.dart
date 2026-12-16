import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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

/// The file beside the progress photos that names their categories and
/// files each photo under one (ADR 71).
const categoriesFile = 'categories.json';

/// The category every photo goes into until the user makes others.
const firstCategory = 'Body';

typedef PhotoCategory = ({int id, String name});

/// The progress photos in [photos] sorted into categories the user names
/// and orders: [categoriesFile] holds the categories in order and, by file
/// name, each photo's. A photo it does not name (every photo from before
/// categories) goes into the first category, so none is lost; there is
/// always at least one.
final class PhotoAlbum {
  PhotoAlbum(this.photos) {
    try {
      final json = jsonDecode(_file.readAsStringSync()) as Map<String, Object?>;
      for (final c in json['categories']! as List<Object?>) {
        final m = c! as Map<String, Object?>;
        _categories.add((id: m['id']! as int, name: m['name']! as String));
      }
      for (final MapEntry(:key, :value)
          in (json['photos']! as Map<String, Object?>).entries) {
        _of[key] = value! as int;
      }
    } on Object {
      _categories.clear();
      _of.clear();
    }
    if (_categories.isEmpty) _categories.add((id: 1, name: firstCategory));
    final ids = {for (final c in _categories) c.id};
    var changed = !_file.existsSync();
    for (final shot in photos.meals()) {
      if (!ids.contains(_of[_key(shot)])) {
        _of[_key(shot)] = _categories.first.id;
        changed = true;
      }
    }
    if (changed) _save();
  }

  final FoodLog photos;
  final _categories = <PhotoCategory>[];
  final _of = <String, int>{};

  File get _file => File('${photos.dir.path}/$categoriesFile');

  static String _key(Meal shot) => shot.file.uri.pathSegments.last;

  List<PhotoCategory> get categories => List.unmodifiable(_categories);

  /// [category]'s photos, oldest first.
  List<Meal> of(int category) => [
    for (final shot in photos.meals())
      if ((_of[_key(shot)] ?? _categories.first.id) == category) shot,
  ];

  /// Saves [photo] at [at] into [category].
  Future<void> add(int category, File photo, Stamp at) async {
    final shot = await photos.add([photo], at);
    _of[_key(shot)] = category;
    _save();
  }

  /// A new category named [name], last in the order.
  PhotoCategory create(String name) {
    final c = (
      id: _categories.map((c) => c.id).reduce(math.max) + 1,
      name: name.trim(),
    );
    _categories.add(c);
    _save();
    return c;
  }

  void rename(int id, String name) {
    final i = _categories.indexWhere((c) => c.id == id);
    _categories[i] = (id: id, name: name.trim());
    _save();
  }

  void move(int from, int to) {
    _categories.insert(to, _categories.removeAt(from));
    _save();
  }

  /// Deletes [id] and its photos; the last category stays.
  Future<void> delete(int id) async {
    if (_categories.length < 2) return;
    for (final shot in of(id)) {
      await photos.delete(shot);
      _of.remove(_key(shot));
    }
    _categories.removeWhere((c) => c.id == id);
    _save();
  }

  void _save() {
    final names = {for (final s in photos.meals()) _key(s)};
    photos.dir.createSync(recursive: true);
    final tmp = File('${_file.path}.tmp')
      ..writeAsStringSync(
        jsonEncode({
          'categories': [
            for (final c in _categories) {'id': c.id, 'name': c.name},
          ],
          'photos': {
            for (final MapEntry(:key, :value) in _of.entries)
              if (names.contains(key) ||
                  File('${photos.dir.path}/$key.deleted').existsSync())
                key: value,
          },
        }),
        flush: true,
      );
    tmp.renameSync(_file.path);
  }
}

/// The progress photos in [photos], a folder in the app's private storage
/// named for each photo's time (as meal photos are), so the folder is their
/// only record: never the log, the gallery, a backup or a sync. They sort
/// into the categories of a [PhotoAlbum], which Edit adds, renames,
/// reorders and deletes. The chosen category's photos show newest first,
/// each opens full screen to swipe between, save to the gallery or delete
/// with undo; Compare sets two side by side, and Play timelapse shows them
/// in order. Take photo opens [lens] with the category's last photo over it
/// as a guide, or the system camera where there is no [lens].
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
  late final _album = PhotoAlbum(widget.photos);
  late var _category = _album.categories.first.id;
  late List<Meal> _shots = _list();
  var _adding = false;
  var _editing = false;
  ({int? id, String name})? _naming;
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

  List<Meal> _list() => _album.of(_category).reversed.toList();

  String get _categoryName =>
      _album.categories.firstWhere((c) => c.id == _category).name;

  void _pickCategory(int id) => setState(() {
    _category = id;
    _shots = _list();
    _picked = null;
    _note = null;
  });

  bool _nameTaken(({int? id, String name}) n) => _album.categories.any(
    (c) => c.id != n.id && c.name.toLowerCase() == n.name.trim().toLowerCase(),
  );

  void _saveName(({int? id, String name}) n) => setState(() {
    if (n.id case final id?) {
      _album.rename(id, n.name);
    } else {
      _category = _album.create(n.name).id;
      _shots = _list();
    }
    _naming = null;
  });

  Future<void> _deleteCategory(int index) async {
    final id = _album.categories[index].id;
    _forget();
    await _album.delete(id);
    if (!mounted) return;
    setState(() {
      if (_category == id) _category = _album.categories.first.id;
      _shots = _list();
    });
  }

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
        await _album.add(
          _category,
          f,
          taken == null || taken.isAfter(now) ? now : taken,
        );
      }
    } on Object {
      if (mounted) _say('Photo not saved.', bad: true);
    }
    if (mounted) setState(() => _shots = _list());
  }

  Future<void> _shot(File shot) async {
    setState(() => _shooting = false);
    try {
      await _album.add(_category, shot, widget.now());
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
      _editing ||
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
      _note = null;
    } else if (_editing) {
      _editing = false;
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
      canPop: !_covered && !_adding && _naming == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_adding) return setState(() => _adding = false);
        if (_naming != null) return setState(() => _naming = null);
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
                  'Add to $_categoryName',
                  body: widget.lens == null || _shots.isEmpty
                      ? 'Stand in the same spot and light each time, so the '
                            'photos compare.'
                      : 'Stand in the same spot and light each time. The '
                            'camera shows your last $_categoryName photo '
                            'faintly, so the next one lines up.',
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
          Positioned.fill(
            child: Sheet(
              visible: _naming != null,
              onDismiss: () => setState(() => _naming = null),
              children: [
                if (_naming case final n?) ...[
                  SheetTitle(n.id == null ? 'Add category' : 'Rename category'),
                  NameField(
                    n.name,
                    (v) => setState(() => _naming = (id: n.id, name: v)),
                    placeholder: 'Name, e.g. Biceps',
                    max: 24,
                  ),
                  if (_nameTaken(n))
                    Txt(
                      'A category has that name.',
                      TextStyles.footnote,
                      color: RepsilonTheme.of(context).red,
                    ),
                  PillButton(
                    n.id == null ? 'Add category' : 'Save name',
                    () => _saveName(n),
                    primary: true,
                    enabled: n.name.trim().isNotEmpty && !_nameTaken(n),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _editor(BuildContext context) {
    final categories = _album.categories;
    return Group(
      children: [
        EditRows(
          names: [for (final c in categories) c.name],
          keys: [for (final c in categories) '${c.id}'],
          trailing: (i) => switch (_album.of(categories[i].id).length) {
            0 => null,
            1 => '1 photo',
            final n => '$n photos',
          },
          removable: categories.length > 1,
          onMove: (from, to) => setState(() => _album.move(from, to)),
          onRemove: _deleteCategory,
          onTap: (i) => setState(
            () => _naming = (id: categories[i].id, name: categories[i].name),
          ),
          tapLabel: (name) => 'Rename $name',
        ),
        AddRow(
          'Add category',
          () => setState(() => _naming = (id: null, name: '')),
          first: false,
        ),
      ],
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
          if (!_editing)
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
                        PillButton(
                          'Compare',
                          () => setState(() => _picked = []),
                        ),
                    ]
                  : [
                      PillButton(
                        'Cancel',
                        () => setState(() => _picked = null),
                      ),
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
        NavRow(
          onBack: picked == null && !_editing ? widget.onBack : _back,
          trailing: picked == null
              ? Pressable(
                  onTap: () => setState(() => _editing = !_editing),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                    child: Txt(
                      _editing ? 'Done' : 'Edit',
                      _editing ? TextStyles.headline : TextStyles.body,
                      color: p.accent,
                    ),
                  ),
                )
              : null,
        ),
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
        if (_editing)
          _editor(context)
        else ...[
          if (picked == null) ...[
            ChipRows(
              [for (final c in _album.categories) c.name],
              _album.categories.indexWhere((c) => c.id == _category),
              (i) => _pickCategory(_album.categories[i].id),
            ),
            const SizedBox(height: Space.lg),
          ],
          if (_shots.isEmpty)
            EmptyState(
              'No $_categoryName photos yet',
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
