import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../food/food_log.dart';
import '../food/gallery.dart' show Gallery, folderName;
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

/// The folder under the app's files that holds [categoriesFile], and on
/// a phone without a gallery the progress photos too.
const progressFolder = 'progress';

/// [d] as a progress photo is dated: Nov 8, with the year when it is not
/// [today]'s.
String photoDate(Day d, Day today) =>
    d.year == today.year ? Fmt.shortDate(d) : '${Fmt.shortDate(d)}, ${d.year}';

/// The file that names the progress photos' categories in their order
/// (ADR 71); a photo's category is the folder it is in (ADR 75).
const categoriesFile = 'categories.json';

/// The category every photo goes into until the user makes others.
const firstCategory = 'Body';

typedef PhotoCategory = ({int id, String name});

/// The most characters a category's name takes.
const categoryNameMax = 24;

/// Whether a category other than [id] is already named [name], case and
/// the spaces around [name] ignored.
bool categoryNameTaken(List<PhotoCategory> categories, int? id, String name) =>
    categories.any(
      (c) => c.id != id && c.name.toLowerCase() == name.trim().toLowerCase(),
    );

/// Whether [name] can be saved for the category [id], or a new one: not
/// blank and not [categoryNameTaken].
bool categoryNameOk(List<PhotoCategory> categories, int? id, String name) =>
    name.trim().isNotEmpty && !categoryNameTaken(categories, id, name);

/// The progress photos in [photos] sorted into categories the user names
/// and orders: [file] holds the categories in order. A photo's category is
/// the folder it is in, named for it ([folderName], ADR 75), and a folder
/// no category names becomes a category at the end, so a reinstall finds
/// every one. A photo in no folder, as every one was before, keeps the
/// category [file] gives it by file name (ADR 71), or the first one, so
/// none is lost. There is always at least one category. Nothing is written
/// until [sync], which the page runs as it opens.
final class PhotoAlbum {
  PhotoAlbum(this.photos, this.file) {
    try {
      final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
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
  }

  final FoodLog photos;
  final File file;
  final _categories = <PhotoCategory>[];
  final _of = <String, int>{};
  var _renaming = false;

  static String _name(Meal shot) => shot.file.uri.pathSegments.last;

  static String _key(String folder) => folder.toLowerCase();

  String _folderOf(Meal shot) => photos.folderOf(shot.file);

  /// Files each photo in no folder under the first category when [file]
  /// names none for it, adds a category for each folder no category names,
  /// and saves the list when it changed or was never saved. It waits while
  /// [rename] moves photos, whose new folder no category names yet.
  void sync() {
    if (_renaming) return;
    final ids = {for (final c in _categories) c.id};
    final named = {for (final c in _categories) _key(folderName(c.name))};
    var changed = !file.existsSync();
    for (final shot in photos.meals()) {
      final f = _folderOf(shot);
      if (f.isEmpty) {
        if (!ids.contains(_of[_name(shot)])) {
          _of[_name(shot)] = _categories.first.id;
          changed = true;
        }
      } else if (!named.contains(_key(f))) {
        _categories.add((id: _next, name: f));
        named.add(_key(f));
        changed = true;
      }
    }
    if (changed) _save();
  }

  int get _next => _categories.map((c) => c.id).reduce(math.max) + 1;

  List<PhotoCategory> get categories => List.unmodifiable(_categories);

  PhotoCategory _category(int id) => _categories.firstWhere((c) => c.id == id);

  /// [category]'s photos, oldest first.
  List<Meal> of(int category) {
    final key = _key(folderName(_category(category).name));
    return [
      for (final shot in photos.meals())
        if (_folderOf(shot) case final f
            when f.isEmpty ? _of[_name(shot)] == category : _key(f) == key)
          shot,
    ];
  }

  /// Saves [photo] at [at] into [category].
  Future<void> add(int category, File photo, Stamp at) =>
      photos.add([photo], at, folderName(_category(category).name));

  /// A new category named [name], last in the order.
  PhotoCategory create(String name) {
    final c = (id: _next, name: name.trim());
    _categories.add(c);
    _save();
    return c;
  }

  /// Renames [id] and moves its photos into the new name's folder; false,
  /// with the old name kept, when they could not all move.
  Future<bool> rename(int id, String name) async {
    final shots = of(id);
    final to = folderName(name);
    final moving = [
      for (final s in shots)
        if (_folderOf(s) != to) s,
    ];
    _renaming = true;
    final bool moved;
    try {
      moved = moving.isEmpty || await photos.move(moving, to);
    } finally {
      _renaming = false;
    }
    if (moved) {
      final i = _categories.indexWhere((c) => c.id == id);
      _categories[i] = (id: id, name: name.trim());
      _save();
    }
    sync();
    return moved;
  }

  void move(int from, int to) {
    _categories.insert(to, _categories.removeAt(from));
    _save();
  }

  /// Deletes [id] and its photos; the last category stays, and so does one
  /// whose photos could not all be deleted.
  Future<bool> delete(int id) async {
    if (_categories.length < 2) return false;
    if (!await photos.deleteAll(of(id))) return false;
    _categories.removeWhere((c) => c.id == id);
    _save();
    return true;
  }

  void _save() {
    final loose = {
      for (final s in photos.meals())
        if (_folderOf(s).isEmpty) _name(s),
    };
    file.parent.createSync(recursive: true);
    final tmp = File('${file.path}.tmp')
      ..writeAsStringSync(
        jsonEncode({
          'categories': [
            for (final c in _categories) {'id': c.id, 'name': c.name},
          ],
          'photos': {
            for (final MapEntry(:key, :value) in _of.entries)
              if (loose.contains(key)) key: value,
          },
        }),
        flush: true,
      );
    tmp.renameSync(file.path);
  }
}

/// The progress photos of [album], each named for its time (as meal photos
/// are) in its category's folder of the phone's gallery (ADR 75), never in
/// the log or a sync. Edit adds, renames, reorders and deletes the
/// categories. The chosen category's photos show newest first, each opens
/// full screen to swipe between or delete with undo; Compare sets two side
/// by side, and Play timelapse shows them in order. Take photo opens [lens]
/// with the category's last photo over it as a guide, or the system camera
/// where there is no [lens]. With a [gallery], an empty album says how to
/// show photos an earlier install saved.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({
    super.key,
    required this.album,
    required this.source,
    required this.now,
    required this.onBack,
    this.gallery,
    this.saveVideo,
    this.lens,
    this.takenAt = picker.takenAt,
  });

  final PhotoAlbum album;
  final picker.PhotoSource source;
  final Stamp Function() now;
  final VoidCallback onBack;
  final Gallery? gallery;

  /// Null where the phone has no gallery to save to.
  final Future<void> Function(TimelapseVideo video)? saveVideo;
  final Lens? lens;
  final Future<Stamp?> Function(File photo) takenAt;

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  PhotoAlbum get _album => widget.album;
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
    _album.sync();
    _album.photos.addListener(_changed);
    unawaited(_album.photos.load());
  }

  @override
  void dispose() {
    _album.photos.removeListener(_changed);
    _forget();
    _pages.dispose();
    super.dispose();
  }

  void _changed() {
    _album.sync();
    if (!_album.categories.any((c) => c.id == _category)) {
      _category = _album.categories.first.id;
    }
    setState(() {
      _shots = _list();
      if (_shots.isEmpty) {
        _viewing = null;
      } else if (_viewing case final v?) {
        _viewing = v.clamp(0, _shots.length - 1);
      }
    });
  }

  List<Meal> _list() => [
    for (final s in _album.of(_category).reversed)
      if (s != _deleted) s,
  ];

  String get _categoryName =>
      _album.categories.firstWhere((c) => c.id == _category).name;

  void _pickCategory(int id) => setState(() {
    _category = id;
    _shots = _list();
    _picked = null;
    _note = null;
  });

  Future<void> _saveName(({int? id, String name}) n) async {
    setState(() => _naming = null);
    if (n.id case final id?) {
      if (!await _album.rename(id, n.name) && mounted) {
        _say('Category not renamed: its photos could not move.', bad: true);
      }
    } else {
      _category = _album.create(n.name).id;
    }
    if (mounted) setState(() => _shots = _list());
  }

  Future<void> _deleteCategory(int index) async {
    final id = _album.categories[index].id;
    _forget();
    final done = await _album.delete(id);
    if (!mounted) return;
    if (!done) _say('Category not deleted: its photos are still there.');
    setState(() {
      if (!_album.categories.any((c) => c.id == _category)) {
        _category = _album.categories.first.id;
      }
      _shots = _list();
    });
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
    _undoTimer?.cancel();
    if (_deleted == null) return;
    setState(() {
      _deleted = null;
      _shots = _list();
    });
  }

  /// Deletes the photo the undo bar holds back.
  void _forget() {
    _undoTimer?.cancel();
    final shot = _deleted;
    if (shot == null) return;
    _deleted = null;
    unawaited(_album.photos.delete(shot));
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
                    max: categoryNameMax,
                  ),
                  if (categoryNameTaken(_album.categories, n.id, n.name))
                    Txt(
                      'A category has that name.',
                      TextStyles.footnote,
                      color: RepsilonTheme.of(context).red,
                    ),
                  PillButton(
                    n.id == null ? 'Add category' : 'Save name',
                    () => _saveName(n),
                    primary: true,
                    enabled: categoryNameOk(_album.categories, n.id, n.name),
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
          'They are in your gallery under Pictures/Repsilon/Body, a folder '
          'for each category, and back up wherever your gallery does.',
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
          if (_shots.isEmpty) ...[
            EmptyState(
              'No $_categoryName photos yet',
              'Add one every few weeks and compare them side by side.',
            ),
            if (widget.gallery case final g? when _album.photos.meals().isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Space.xxl),
                child: picker.GalleryAccessNote(
                  g,
                  onChanged: _album.photos.load,
                ),
              ),
          ] else ...[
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
