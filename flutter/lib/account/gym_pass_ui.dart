import 'dart:math' as math;

import 'package:barcode/barcode.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import '../food/scanner.dart';
import '../settings_ui/rows.dart' show EditButton, PageRow;
import '../ui/components.dart';
import '../ui/icons.dart';
import '../ui/sheets.dart';
import '../ui/theme.dart';
import 'gym_pass.dart';

/// [pass]'s barcode, black on a white plate with a quiet zone in every
/// palette, each bar snapped to whole pixels so a scanner reads it, and its
/// number under it. A QR code is at most [maxSquare] wide.
class BarcodeView extends StatelessWidget {
  const BarcodeView(this.pass, {super.key, this.maxSquare = double.infinity});

  final GymPass pass;
  final double maxSquare;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: '${pass.format.label} barcode, ${pass.number}',
    child: ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Shades.white,
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.lg,
            vertical: Space.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.sm,
            children: [
              LayoutBuilder(
                builder: (context, c) {
                  final w = switch (pass.format) {
                    PassFormat.qr => c.maxWidth.clamp(0.0, maxSquare),
                    _ => c.maxWidth,
                  };
                  return SizedBox(
                    width: w,
                    height: switch (pass.format) {
                      PassFormat.qr => w,
                      PassFormat.pdf417 => w / 3,
                      _ => w * 0.4,
                    },
                    child: CustomPaint(
                      painter: _Bars(
                        pass.format,
                        pass.number,
                        MediaQuery.devicePixelRatioOf(context),
                      ),
                    ),
                  );
                },
              ),
              Txt(
                pass.number,
                TextStyles.tabularOf(TextStyles.footnote),
                color: Shades.black,
                maxLines: 2,
                align: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Bars extends CustomPainter {
  _Bars(this.format, this.data, this.ratio);

  final PassFormat format;
  final String data;
  final double ratio;

  double _snap(double v) => (v * ratio).roundToDouble() / ratio;

  List<BarcodeBar> _bars(double width, double height) => [
    for (final e in format.barcode.make(data, width: width, height: height))
      if (e is BarcodeBar) e,
  ];

  /// Drawn at the largest whole number of device pixels per module that
  /// fits [size] (at least one), centered, so every bar keeps its width.
  @override
  void paint(Canvas canvas, Size size) {
    final fit = _bars(size.width, size.height);
    if (fit.isEmpty) return;
    final unit = fit.map((e) => e.width).reduce(math.min);
    final scale = math.max(1, (unit * ratio).floor()) / ratio / unit;
    final left = fit.map((e) => e.left).reduce(math.min);
    final top = fit.map((e) => e.top).reduce(math.min);
    final w = (fit.map((e) => e.right).reduce(math.max) - left) * scale;
    final h = format.twoD
        ? (fit.map((e) => e.bottom).reduce(math.max) - top) * scale
        : size.height;
    final dx = _snap((size.width - w) / 2);
    final dy = _snap((size.height - h) / 2);
    final ink = Paint()
      ..color = Shades.black
      ..isAntiAlias = false;
    for (final e in _bars(w, h)) {
      if (!e.black) continue;
      canvas.drawRect(
        Rect.fromLTRB(
          dx + _snap(e.left),
          dy + _snap(e.top),
          dx + _snap(e.right),
          dy + _snap(e.bottom),
        ),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(_Bars old) =>
      old.data != data || old.format != format || old.ratio != ratio;
}

/// The passes held up to the desk's scanner, one page each, opening on
/// [start] (an id) and swiped between: the screen at full brightness and
/// kept on while it shows ([brighten] true), both given back when it
/// closes. Each page turned to is told to [onShown]; Edit opens the pass
/// showing.
class PassScreen extends StatefulWidget {
  const PassScreen(
    this.passes, {
    super.key,
    required this.start,
    required this.brighten,
    required this.onShown,
    required this.onBack,
    required this.onEdit,
  });

  final List<GymPass> passes;
  final String? start;
  final Future<void> Function(bool on) brighten;
  final ValueChanged<String> onShown;
  final VoidCallback onBack;
  final ValueChanged<GymPass> onEdit;

  @override
  State<PassScreen> createState() => _PassScreenState();
}

int passPage(List<GymPass> passes, String? start) =>
    math.max(0, passes.indexWhere((p) => p.id == start));

class _PassScreenState extends State<PassScreen> {
  late var _at = passPage(widget.passes, widget.start);
  late final _pages = PageController(initialPage: _at);

  @override
  void initState() {
    super.initState();
    widget.brighten(true);
  }

  @override
  void dispose() {
    _pages.dispose();
    widget.brighten(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final passes = widget.passes;
    final at = math.min(_at, passes.length - 1);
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
                onBack: widget.onBack,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (passes.length > 1)
                      Txt(
                        '${at + 1} of ${passes.length}',
                        TextStyles.tabularOf(TextStyles.footnote),
                        color: p.fg2,
                      ),
                    EditButton(false, () => widget.onEdit(passes[at])),
                  ],
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                pageSnapping: false,
                physics: const SpringPages(),
                itemCount: passes.length,
                onPageChanged: (i) {
                  setState(() => _at = i);
                  widget.onShown(passes[i].id);
                },
                itemBuilder: (context, i) => ListView(
                  padding: EdgeInsets.fromLTRB(
                    Space.lg,
                    0,
                    Space.lg,
                    Space.x3 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    Txt(passes[i].gym, TextStyles.title1),
                    const SizedBox(height: Space.xxl),
                    BarcodeView(passes[i]),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The passes ready to scan on the page itself, swiped between, on the pass
/// shown last ([lastId]) and following it. Each one turned to is told to
/// [onShown]; a tap opens it full screen ([onOpen]).
class PassPager extends StatefulWidget {
  const PassPager(
    this.passes, {
    super.key,
    required this.lastId,
    required this.onShown,
    required this.onOpen,
  });

  final List<GymPass> passes;
  final ValueListenable<String?> lastId;
  final ValueChanged<String> onShown;
  final ValueChanged<GymPass> onOpen;

  @override
  State<PassPager> createState() => _PassPagerState();
}

class _PassPagerState extends State<PassPager> {
  late var _at = passPage(widget.passes, widget.lastId.value);
  late final _pages = PageController(initialPage: _at);

  @override
  void initState() {
    super.initState();
    widget.lastId.addListener(_follow);
  }

  @override
  void didUpdateWidget(PassPager old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  @override
  void dispose() {
    widget.lastId.removeListener(_follow);
    _pages.dispose();
    super.dispose();
  }

  void _follow() {
    if (!mounted) return;
    final to = passPage(widget.passes, widget.lastId.value);
    if (to == _at) return;
    _at = to;
    if (_pages.hasClients) _pages.jumpToPage(to);
  }

  @override
  Widget build(BuildContext context) {
    Widget plate(GymPass p) => BarcodeView(p, maxSquare: Sizes.passSquare);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Visibility(
          visible: false,
          maintainState: true,
          maintainAnimation: true,
          maintainSize: true,
          child: IndexedStack(
            sizing: StackFit.passthrough,
            children: [for (final p in widget.passes) plate(p)],
          ),
        ),
        Positioned(
          top: 0,
          bottom: 0,
          left: -Space.lg,
          right: -Space.lg,
          child: PageView.builder(
            controller: _pages,
            pageSnapping: false,
            physics: const SpringPages(),
            itemCount: widget.passes.length,
            onPageChanged: (i) {
              if (i == _at) return;
              _at = i;
              widget.onShown(widget.passes[i].id);
            },
            itemBuilder: (context, i) {
              final pass = widget.passes[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: Pressable(
                  onTap: () => widget.onOpen(pass),
                  scale: 1,
                  fill: Shades.white,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(Radii.lg)),
                  ),
                  label: 'Show ${pass.gym} full screen',
                  child: Center(child: plate(pass)),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Every gym pass, in the user's order: a tap shows one full screen
/// ([onShow]), Add gym pass adds one, and Edit lets them be moved and
/// deleted.
class PassListScreen extends StatefulWidget {
  const PassListScreen({
    super.key,
    required this.passes,
    required this.onShow,
    required this.onAdd,
    required this.onMove,
    required this.onRemove,
    required this.onBack,
  });

  final List<GymPass> passes;
  final ValueChanged<GymPass> onShow;
  final VoidCallback onAdd;
  final void Function(int from, int to) onMove;
  final ValueChanged<GymPass> onRemove;
  final VoidCallback onBack;

  @override
  State<PassListScreen> createState() => _PassListScreenState();
}

class _PassListScreenState extends State<PassListScreen> {
  var _editing = false;

  @override
  void didUpdateWidget(PassListScreen old) {
    super.didUpdateWidget(old);
    if (widget.passes.isEmpty) _editing = false;
  }

  @override
  Widget build(BuildContext context) {
    final passes = widget.passes;
    final editing = _editing;
    return PageFrame(
      children: [
        NavRow(
          onBack: widget.onBack,
          trailing: passes.isEmpty
              ? null
              : EditButton(editing, () => setState(() => _editing = !editing)),
        ),
        PageTitle('Gym passes', header: true),
        const SizedBox(height: Space.lg),
        Group(
          children: [
            if (editing)
              EditRows(
                names: [for (final p in passes) p.gym],
                keys: [for (final p in passes) p.id],
                trailing: (i) => passes[i].format.label,
                onRemove: (i) => widget.onRemove(passes[i]),
                onMove: widget.onMove,
              )
            else ...[
              for (final (i, p) in passes.indexed)
                PageRow(
                  p.gym,
                  () => widget.onShow(p),
                  first: i == 0,
                  value: p.format.label,
                ),
              AddRow('Add gym pass', widget.onAdd, first: passes.isEmpty),
            ],
          ],
        ),
      ],
    );
  }
}

/// Adding or changing a gym pass: its name, and its barcode,
/// scanned with [scan] or typed with its format picked. Save waits for a
/// name and a number the format can draw.
class PassEditScreen extends StatefulWidget {
  const PassEditScreen({
    super.key,
    required this.pass,
    required this.scan,
    required this.onSave,
    required this.onRemove,
    required this.onBack,
  });

  final GymPass? pass;
  final Future<ScanResult> Function() scan;
  final ValueChanged<GymPass> onSave;
  final VoidCallback onRemove;
  final VoidCallback onBack;

  @override
  State<PassEditScreen> createState() => _PassEditScreenState();
}

class _PassEditScreenState extends State<PassEditScreen> {
  late var _gym = widget.pass?.gym ?? '';
  late var _number = widget.pass?.number ?? '';
  late var _format = widget.pass?.format ?? PassFormat.code128;
  String? _problem;

  Future<void> _scan() async {
    final r = await widget.scan();
    if (!mounted) return;
    setState(() {
      _problem = null;
      switch (r) {
        case ScanCode(:final digits, :final format):
          _number = digits;
          _format = PassFormat.named(format) ?? _format;
        case ScanCannotStart():
          _problem =
              'The scanner could not start on this phone, so type the '
              'number instead.';
        case ScanCancelled():
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    final gym = _gym.trim();
    final number = _number.trim();
    final fits = _format.fits(number);
    final pass = (
      id: widget.pass?.id ?? newPass,
      gym: gym,
      number: number,
      format: _format,
    );
    return PageFrame(
      bottom: BottomBar(
        children: [
          PillButton(
            'Save pass',
            () => widget.onSave(pass),
            primary: true,
            enabled: gym.isNotEmpty && fits,
          ),
        ],
      ),
      children: [
        NavRow(onBack: widget.onBack),
        PageTitle('Gym pass'),
        const GroupHeader('Gym'),
        NameField(
          _gym,
          (v) => setState(() => _gym = v),
          placeholder: 'Gym name',
        ),
        const GroupHeader('Barcode'),
        PillButton('Scan barcode', _scan, glyph: Glyph.camera),
        const SizedBox(height: Space.md),
        NameField(
          _number,
          (v) => setState(() => _number = v),
          placeholder: 'Number on the pass',
          max: 500,
        ),
        const SizedBox(height: Space.md),
        ChipRows(
          [for (final f in PassFormat.values) f.label],
          _format.index,
          (i) => setState(() => _format = PassFormat.values[i]),
        ),
        GroupFooter(
          _problem ??
              (number.isEmpty || fits
                  ? _format.takes
                  : '${_format.label} cannot hold this number. '
                        '${_format.takes}'),
          color: _problem != null || (number.isNotEmpty && !fits)
              ? p.red
              : null,
        ),
        if (fits) ...[
          const SizedBox(height: Space.lg),
          BarcodeView(pass, maxSquare: 200),
        ],
        if (widget.pass != null) ...[
          const SizedBox(height: Space.x3),
          PillButton('Remove gym pass', widget.onRemove, danger: true),
        ],
      ],
    );
  }
}
