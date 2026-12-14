import 'package:barcode/barcode.dart';
import 'package:flutter/widgets.dart';

import '../food/scanner.dart';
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
            horizontal: Space.x3,
            vertical: Space.lg,
          ),
          child: Column(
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

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = Shades.black
      ..isAntiAlias = false;
    for (final e in format.barcode.make(
      data,
      width: size.width,
      height: size.height,
    )) {
      if (e is BarcodeBar && e.black) {
        canvas.drawRect(
          Rect.fromLTRB(
            _snap(e.left),
            _snap(e.top),
            _snap(e.right),
            _snap(e.bottom),
          ),
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Bars old) =>
      old.data != data || old.format != format || old.ratio != ratio;
}

/// The gym pass on the Account tab: the gym's name over its barcode, which
/// [onOpen] shows full screen, and the row to change it.
class PassCard extends StatelessWidget {
  const PassCard(
    this.pass, {
    super.key,
    required this.onOpen,
    required this.onEdit,
  });

  final GymPass pass;
  final VoidCallback onOpen;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = RepsilonTheme.of(context);
    return Group(
      children: [
        Pressable(
          onTap: onOpen,
          shape: const RoundedRectangleBorder(),
          scale: 1,
          label: 'Show ${pass.gym} pass full screen',
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.md,
              children: [
                Txt(pass.gym, TextStyles.headline),
                BarcodeView(pass, maxSquare: 200),
              ],
            ),
          ),
        ),
        GroupRow(
          first: false,
          onTap: onEdit,
          children: [
            Expanded(child: Txt('Edit gym pass', TextStyles.body)),
            GlyphIcon(Glyph.chevronRight, color: p.fg3, size: Sizes.icon),
          ],
        ),
      ],
    );
  }
}

/// The pass held up to the desk's scanner: the screen at full brightness and
/// kept on while it shows ([brighten] true), both given back when it closes.
class PassScreen extends StatefulWidget {
  const PassScreen(
    this.pass, {
    super.key,
    required this.brighten,
    required this.onBack,
  });

  final GymPass pass;
  final Future<void> Function(bool on) brighten;
  final VoidCallback onBack;

  @override
  State<PassScreen> createState() => _PassScreenState();
}

class _PassScreenState extends State<PassScreen> {
  @override
  void initState() {
    super.initState();
    widget.brighten(true);
  }

  @override
  void dispose() {
    widget.brighten(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageFrame(
    children: [
      NavRow(onBack: widget.onBack),
      Txt(widget.pass.gym, TextStyles.title1),
      const SizedBox(height: Space.xxl),
      BarcodeView(widget.pass),
    ],
  );
}

/// Adding or changing the gym pass: the gym's name, and its barcode,
/// scanned with [scan] (null where there is no scanner) or typed with its
/// format picked. Save waits for a name and a number the format can draw.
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
  final Future<ScanResult> Function()? scan;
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
    final r = await widget.scan!();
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
    final pass = (gym: gym, number: number, format: _format);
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
        Txt('Gym pass', TextStyles.largeTitle),
        const GroupHeader('Gym'),
        NameField(
          _gym,
          (v) => setState(() => _gym = v),
          placeholder: 'Gym name',
        ),
        const GroupHeader('Barcode'),
        if (widget.scan != null) ...[
          PillButton('Scan barcode', _scan, glyph: Glyph.camera),
          const GroupFooter(
            'Or type the number on the pass and pick its kind.',
          ),
          const SizedBox(height: Space.md),
        ],
        NameField(
          _number,
          (v) => setState(() => _number = v),
          placeholder: 'Number on the pass',
          max: 500,
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final f in PassFormat.values)
              FilterChip(
                f.label,
                f == _format,
                () => setState(() => _format = f),
              ),
          ],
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
