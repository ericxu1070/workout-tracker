import 'package:flutter/widgets.dart';

import 'theme.dart';

/// Lucide icons (ISC), the path data of the Kotlin app's `ui/Icons.kt` and
/// `ui/Celebration.kt` and, for house, user, weight and switchCamera, of
/// lucide-static 0.460.0, stroked at 2 on a 24 grid; from barcode on, drawn
/// here in their style.
enum Glyph {
  chevronLeft(['m15 18-6-6 6-6']),
  chevronRight(['m9 18 6-6-6-6']),
  chevronDown(['m6 9 6 6 6-6']),
  plus(['M5 12h14', 'M12 5v14']),
  minus(['M5 12h14']),
  x(['M18 6 6 18', 'm6 6 12 12']),
  check(['M20 6 9 17l-5-5']),
  crop(['M6 2v14a2 2 0 0 0 2 2h14', 'M18 22V8a2 2 0 0 0-2-2H2']),
  grip(['M5 9h14', 'M5 15h14']),
  keyboard([
    'M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z',
    'M6 8h.01',
    'M10 8h.01',
    'M14 8h.01',
    'M18 8h.01',
    'M8 12h.01',
    'M12 12h.01',
    'M16 12h.01',
    'M7 16h10',
  ]),
  play(['M6 3 20 12 6 21z']),
  pause([
    'M15 3h3a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1h-3a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z',
    'M6 3h3a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z',
  ]),
  skipBack([
    'M17.971 4.285A2 2 0 0 1 21 6v12a2 2 0 0 1-3.029 1.715l-9.997-5.998a2 2 0 0 1-.003-3.432z',
    'M3 20V4',
  ]),
  skipForward([
    'M21 4v16',
    'M6.029 4.285A2 2 0 0 0 3 6v12a2 2 0 0 0 3.029 1.715l9.997-5.998a2 2 0 0 0 .003-3.432z',
  ]),
  dumbbell([
    'M17.596 12.768a2 2 0 1 0 2.829-2.829l-1.768-1.767a2 2 0 0 0 2.828-2.829l-2.828-2.828a2 2 0 0 0-2.829 2.828l-1.767-1.768a2 2 0 1 0-2.829 2.829z',
    'm2.5 21.5 1.4-1.4',
    'm20.1 3.9 1.4-1.4',
    'M5.343 21.485a2 2 0 1 0 2.829-2.828l1.767 1.768a2 2 0 1 0 2.829-2.829l-6.364-6.364a2 2 0 1 0-2.829 2.829l1.768 1.767a2 2 0 0 0-2.828 2.829z',
    'm9.6 14.4 4.8-4.8',
  ]),
  history([
    'M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8',
    'M3 3v5h5',
    'M12 7v5l4 2',
  ]),
  chartLine(['M3 3v16a2 2 0 0 0 2 2h16', 'm19 9-5 5-4-4-3 3']),
  flame([
    'M8.5 14.5A2.5 2.5 0 0 0 11 12c0-1.38-.5-2-1-3-1.072-2.143-.224-4.054 2-6 .5 2.5 2 4.9 4 6.5 2 1.6 3 3.5 3 5.5a7 7 0 1 1-14 0c0-1.153.433-2.294 1-3a2.5 2.5 0 0 0 2.5 2.5z',
  ]),
  house([
    'M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8',
    'M3 10a2 2 0 0 1 .709-1.528l7-5.999a2 2 0 0 1 2.582 0l7 5.999A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z',
  ]),
  user([
    'M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2',
    'M8 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0',
  ]),
  users([
    'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2',
    'M5 7a4 4 0 1 0 8 0a4 4 0 1 0 -8 0',
    'M22 21v-2a4 4 0 0 0-3-3.87',
    'M16 3.13a4 4 0 0 1 0 7.75',
  ]),
  camera([
    'M13.997 4a2 2 0 0 1 1.76 1.05l.486.9A2 2 0 0 0 18.003 7H20a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2h1.997a2 2 0 0 0 1.759-1.048l.489-.904A2 2 0 0 1 10.004 4z',
    'M9 13a3 3 0 1 0 6 0a3 3 0 1 0 -6 0',
  ]),
  switchCamera([
    'M11 19H4a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2h5',
    'M13 5h7a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2h-5',
    'M9 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0',
    'm18 22-3-3 3-3',
    'm6 2 3 3-3 3',
  ]),
  image([
    'M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z',
    'M7 9a2 2 0 1 0 4 0a2 2 0 1 0 -4 0',
    'm21 15-3.086-3.086a2 2 0 0 0-2.828 0L6 21',
  ]),
  settings([
    'M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z',
    'M9 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0',
  ]),
  utensils([
    'M3 2v7c0 1.1.9 2 2 2h4a2 2 0 0 0 2-2V2',
    'M7 2v20',
    'M21 15V2a5 5 0 0 0-5 5v6c0 1.1.9 2 2 2h3Zm0 0v7',
  ]),
  weight([
    'M9 5a3 3 0 1 0 6 0a3 3 0 1 0 -6 0',
    'M6.5 8a2 2 0 0 0-1.905 1.46L2.1 18.5A2 2 0 0 0 4 21h16a2 2 0 0 0 1.925-2.54L19.4 9.5A2 2 0 0 0 17.48 8Z',
  ]),
  search(['M3 11a8 8 0 1 0 16 0a8 8 0 1 0 -16 0', 'm21 21-4.3-4.3']),
  trash([
    'M10 11v6',
    'M14 11v6',
    'M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6',
    'M3 6h18',
    'M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2',
  ]),
  cardio(['M3 12h4l2.5-6 4 12 2.5-6H21']),
  stretch([
    'M11 4.5a2 2 0 1 0 4 0a2 2 0 1 0 -4 0',
    'M4 9l6 1.5 4-1 6-3',
    'M13 9.5l-1 5.5 4 6',
    'M12 15l-5 5',
  ]),
  zap(['M13 2.5 4.5 13.5H11l-1 8 8.5-11H12z']),
  trophy([
    'M6 9H4.5a2.5 2.5 0 0 1 0-5H6',
    'M18 9h1.5a2.5 2.5 0 0 0 0-5H18',
    'M4 22h16',
    'M10 14.66V17c0 .55-.47.98-.97 1.21C7.85 18.75 7 20.24 7 22',
    'M14 14.66V17c0 .55.47.98.97 1.21C16.15 18.75 17 20.24 17 22',
    'M18 2H6v7a6 6 0 0 0 12 0V2Z',
  ]),
  barcode([
    'M3 7V5a2 2 0 0 1 2-2h2',
    'M17 3h2a2 2 0 0 1 2 2v2',
    'M21 17v2a2 2 0 0 1-2 2h-2',
    'M7 21H5a2 2 0 0 1-2-2v-2',
    'M7 8v8',
    'M10 8v8',
    'M12.5 8v8',
    'M16 8v8',
  ]),
  droplet(['M12 3c3 4 6 7.5 6 11a6 6 0 0 1-12 0c0-3.5 3-7 6-11z']),
  bell(['M6 16v-5a6 6 0 0 1 12 0v5l2 2H4z', 'M10 21h4']),
  contrast(['M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0', 'M12 3v18']),
  target([
    'M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0',
    'M7 12a5 5 0 1 0 10 0a5 5 0 1 0 -10 0',
    'M11 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0',
  ]),
  calendar([
    'M5 5h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z',
    'M3 10h18',
    'M8 3v4',
    'M16 3v4',
  ]),
  sliders([
    'M3 7h11',
    'M18 7h3',
    'M14 7a2 2 0 1 0 4 0a2 2 0 1 0 -4 0',
    'M3 17h3',
    'M10 17h11',
    'M6 17a2 2 0 1 0 4 0a2 2 0 1 0 -4 0',
  ]),
  run([
    'M13 4a2 2 0 1 0 4 0a2 2 0 1 0 -4 0',
    'M14 8l-3 6',
    'M8 11l4-3 3 3h3',
    'M11 14l3 3v4',
    'M11 14l-2 4H5',
  ]),
  bike([
    'M2 17a3.5 3.5 0 1 0 7 0a3.5 3.5 0 1 0 -7 0',
    'M15 17a3.5 3.5 0 1 0 7 0a3.5 3.5 0 1 0 -7 0',
    'M5.5 17l3.5-7h7l2.5 7',
    'M9 10l3.5 7',
    'M8 7h3',
    'M14.5 7h2l-.5 3',
  ]),
  swim([
    'M15 7a2 2 0 1 0 4 0a2 2 0 1 0 -4 0',
    'M5 12l5-4 4 3',
    'M2 16q2.5-2 5 0q2.5 2 5 0q2.5-2 5 0q2.5 2 5 0',
    'M2 20.5q2.5-2 5 0q2.5 2 5 0q2.5-2 5 0q2.5 2 5 0',
  ]),
  book([
    'M4 19V5a2 2 0 0 1 2-2h14v14H6a2 2 0 0 0-2 2a2 2 0 0 0 2 2h14v-4',
    'M8 7h8',
  ]),
  row([
    'M5 17 15 7',
    'M14 6l4 4 2.5-2.5a2.83 2.83 0 0 0-4-4z',
    'M2 20.5q2.5-2 5 0q2.5 2 5 0q2.5-2 5 0q2.5 2 5 0',
  ]),
  sun([
    'M8 12a4 4 0 1 0 8 0a4 4 0 1 0 -8 0',
    'M12 2v2',
    'M12 20v2',
    'M2 12h2',
    'M20 12h2',
    'M4.9 4.9l1.4 1.4',
    'M17.7 17.7l1.4 1.4',
    'M4.9 19.1l1.4-1.4',
    'M17.7 6.3l1.4-1.4',
  ]),
  moon(['M20 14.5A8.5 8.5 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z']),
  hold([
    'M5 13a7 7 0 1 0 14 0a7 7 0 1 0 -14 0',
    'M10 2h4',
    'M12 2v4',
    'M12 13V9.5',
    'M18 6l1.5-1.5',
  ]),
  repeat([
    'M17 2l3 3-3 3',
    'M4 11V9a4 4 0 0 1 4-4h12',
    'M7 22l-3-3 3-3',
    'M20 13v2a4 4 0 0 1-4 4H4',
  ]),
  bodyUpper([
    'M9.5 4.5a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0',
    'M8.5 9h7l-1 5h-5z',
    'M8.5 9l-3 5.5',
    'M15.5 9l3 5.5',
  ]),
  bodyLower(['M9.5 14h5', 'M10 14l-1 8', 'M14 14l1 8']),
  body([
    'M9.5 4.5a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0 -5 0',
    'M8.5 9h7l-1 5h-5z',
    'M8.5 9l-3 5.5',
    'M15.5 9l3 5.5',
    'M10 14l-1 8',
    'M14 14l1 8',
  ]),
  vibrate([
    'm2 8 2 2-2 2 2 2-2 2',
    'm22 8-2 2 2 2-2 2 2 2',
    'M9 5h6a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H9a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z',
  ]);

  const Glyph(this.paths);
  final List<String> paths;

  Path get path => _parsed.putIfAbsent(this, () {
    final p = Path();
    for (final d in paths) {
      p.addPath(svgPath(d), Offset.zero);
    }
    return p;
  });

  static final _parsed = <Glyph, Path>{};
}

/// A [Glyph] drawn in [color] at [size]; silent to screen readers, since the
/// control around it carries the label.
class GlyphIcon extends StatelessWidget {
  const GlyphIcon(
    this.glyph, {
    super.key,
    required this.color,
    this.size = Sizes.icon,
  });

  final Glyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _GlyphPainter(glyph, color),
    ),
  );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);
  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.scale(s);
    canvas.drawPath(
      glyph.path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = Sizes.glyphStroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}

final _token = RegExp(
  r'[MmLlHhVvCcQqAaZz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
);

/// An SVG path's `d`, for the commands Lucide and the body map use: M L H V
/// C Q A Z, absolute and relative.
Path svgPath(String d) {
  final tokens = [for (final m in _token.allMatches(d)) m[0]!];
  final path = Path();
  var i = 0;
  var cmd = 'M';
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  double n() => double.parse(tokens[i++]);
  bool isCmd(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
  while (i < tokens.length) {
    if (isCmd(tokens[i])) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + n();
        y = oy + n();
        path.moveTo(x, y);
        sx = x;
        sy = y;
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = ox + n();
        y = oy + n();
        path.lineTo(x, y);
      case 'H':
        x = ox + n();
        path.lineTo(x, y);
      case 'V':
        y = (rel ? y : 0.0) + n();
        path.lineTo(x, y);
      case 'C':
        final c = [for (var k = 0; k < 6; k++) n()];
        path.cubicTo(
          ox + c[0],
          oy + c[1],
          ox + c[2],
          oy + c[3],
          ox + c[4],
          oy + c[5],
        );
        x = ox + c[4];
        y = oy + c[5];
      case 'Q':
        final c = [for (var k = 0; k < 4; k++) n()];
        path.quadraticBezierTo(ox + c[0], oy + c[1], ox + c[2], oy + c[3]);
        x = ox + c[2];
        y = oy + c[3];
      case 'A':
        final rx = n(), ry = n(), rot = n(), large = n(), sweep = n();
        x = ox + n();
        y = oy + n();
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          rotation: rot,
          largeArc: large != 0,
          clockwise: sweep != 0,
        );
      case 'Z':
        path.close();
        x = sx;
        y = sy;
      default:
        throw FormatException('Unsupported path command', d, i);
    }
  }
  return path;
}
