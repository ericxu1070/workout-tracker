import 'package:flutter/widgets.dart';

import '../account/progress_camera.dart' show Lens;
import '../log/time.dart';
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'meal_sheet.dart';

/// Taking meal photos one after another: the back camera's view,
/// a row of the photos taken so far where each can be removed, Take photo,
/// and Done, which hands every shot over at once, each timed when it was
/// taken. Back with photos taken asks whether to keep them; Discard deletes
/// them.
class FoodCamera extends StatefulWidget {
  const FoodCamera({
    super.key,
    required this.lens,
    required this.now,
    required this.onDone,
    required this.onCancel,
  });

  final Lens lens;
  final Stamp Function() now;
  final ValueChanged<List<Shot>> onDone;
  final VoidCallback onCancel;

  @override
  State<FoodCamera> createState() => _FoodCameraState();
}

class _FoodCameraState extends State<FoodCamera> {
  final _shots = <Shot>[];
  var _ready = false;
  var _failed = false;
  var _busy = false;
  var _asking = false;
  var _left = false;
  var _covered = false;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _open();
    _life = AppLifecycleListener(
      onHide: () {
        setState(() => _ready = false);
        widget.lens.close();
      },
      onShow: () {
        if (!_covered) _open();
      },
    );
  }

  /// A page over this one may have taken the camera, so it opens again.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = !(ModalRoute.isCurrentOf(context) ?? true);
    if (_covered && !covered) _open();
    _covered = covered;
  }

  @override
  void dispose() {
    _life.dispose();
    widget.lens.close();
    if (!_left) _drop(_shots);
    super.dispose();
  }

  Future<void> _open() async {
    setState(() {
      _ready = false;
      _failed = false;
    });
    try {
      final open = await widget.lens.open(front: false);
      if (mounted && open) setState(() => _ready = true);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _shoot() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await widget.lens.shoot();
      if (!mounted) {
        if (file.existsSync()) file.deleteSync();
        return;
      }
      setState(() => _shots.add((file: file, at: widget.now(), note: null)));
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _remove(int i) {
    SmallPhoto.evictAll(_shots[i].file);
    _drop([_shots[i]]);
    setState(() => _shots.removeAt(i));
  }

  void _drop(List<Shot> shots) {
    for (final s in shots) {
      if (s.file.existsSync()) s.file.deleteSync();
    }
  }

  void _back() {
    if (_shots.isEmpty) return _leave(widget.onCancel);
    setState(() => _asking = true);
  }

  void _done() => _leave(() => widget.onDone(List.of(_shots)));

  void _discard() {
    _drop(_shots);
    _shots.clear();
    _leave(widget.onCancel);
  }

  void _leave(VoidCallback then) {
    if (_left) return;
    _left = true;
    then();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final pad = MediaQuery.paddingOf(context);
    final n = _shots.length;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_asking) return setState(() => _asking = false);
        _back();
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(
              color: p.bg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      Space.lg,
                      pad.top,
                      Space.lg,
                      Space.md,
                    ),
                    child: NavRow(onBack: _back),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: widget.lens.aspect,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(Radii.lg),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                const ColoredBox(color: Shades.black),
                                if (_ready)
                                  FittedBox(
                                    fit: BoxFit.cover,
                                    clipBehavior: Clip.hardEdge,
                                    child: SizedBox(
                                      width: 300,
                                      height: 300 / widget.lens.aspect,
                                      child: widget.lens.preview(),
                                    ),
                                  ),
                                if (_failed)
                                  Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(Space.lg),
                                      child: Txt(
                                        'The camera could not start. Allow '
                                        "it in the phone's settings, or "
                                        'choose a photo instead.',
                                        TextStyles.body,
                                        color: Shades.white,
                                        align: TextAlign.center,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (n > 0) _Strip(_shots, _remove),
                  BottomBar(
                    children: [
                      PillButton(
                        'Take photo',
                        _shoot,
                        primary: true,
                        enabled: _ready && !_busy,
                        glyph: Glyph.camera,
                      ),
                      PillButton('Done', _done, enabled: n > 0, writes: true),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: Sheet(
              visible: _asking,
              onDismiss: () => setState(() => _asking = false),
              children: [
                SheetTitle(
                  n == 1 ? 'Keep this photo?' : 'Keep these $n photos?',
                  body: n == 1
                      ? 'Discard deletes it.'
                      : 'Discard deletes them.',
                ),
                PillPair(
                  'Discard',
                  _discard,
                  n == 1 ? 'Keep photo' : 'Keep $n photos',
                  _done,
                  danger: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The photos taken so far, newest last, each with its own Remove.
class _Strip extends StatelessWidget {
  const _Strip(this.shots, this.onRemove);

  final List<Shot> shots;
  final ValueChanged<int> onRemove;

  static const _photo = 56.0;
  static const _badge = 24.0;

  @override
  Widget build(BuildContext context) {
    final n = shots.length;
    return Semantics(
      container: true,
      label: n == 1 ? '1 photo taken' : '$n photos taken',
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.sm,
            Space.lg,
            Space.md,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth - Space.lg * 2),
            child: Row(
              spacing: Space.sm,
              children: [
                for (final (i, s) in shots.indexed)
                  SizedBox(
                    width: _photo + _badge / 2,
                    height: _photo + _badge / 2,
                    child: Stack(
                      children: [
                        PositionedDirectional(
                          start: 0,
                          bottom: 0,
                          child: MealPhoto(
                            s.file,
                            s.at,
                            width: _photo,
                            height: _photo,
                            label: 'Photo ${i + 1} of $n',
                          ),
                        ),
                        PositionedDirectional(
                          end: 0,
                          top: 0,
                          child: Pressable(
                            onTap: () => onRemove(i),
                            label: 'Remove photo ${i + 1}',
                            shape: const CircleBorder(),
                            fill: withAlpha(Shades.black, 0.6),
                            scale: Motion.smallPressScale,
                            child: const SizedBox.square(
                              dimension: _badge,
                              child: Center(
                                child: GlyphIcon(
                                  Glyph.x,
                                  color: Shades.white,
                                  size: Sizes.chevron,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
