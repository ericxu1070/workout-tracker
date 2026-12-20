import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/desktop/palette.dart';
import 'package:repsilon/ui/theme.dart' show contrast;

const _themes = [
  [
    'catppuccin-latte',
    'light',
    '#eff1f5',
    '#dce0e8',
    '#4c4f69',
    '#9ca0b0',
    '#1e66f5',
    '#d20f39',
  ],
  [
    'catppuccin',
    'dark',
    '#1e1e2e',
    '#313244',
    '#cdd6f4',
    '#6c7086',
    '#89b4fa',
    '#f38ba8',
  ],
  [
    'city-783',
    'dark',
    '#181a1f',
    '#20232a',
    '#b9bec6',
    '#6a707a',
    '#ff5c5c',
    '#e53939',
  ],
  [
    'deep-ocean',
    'dark',
    '#0a1a1f',
    '#12282f',
    '#c8e6e3',
    '#6a8f93',
    '#3ee6d6',
    '#ff6b6b',
  ],
  [
    'desert-dusk',
    'dark',
    '#1f1a24',
    '#2c2532',
    '#e8d9c8',
    '#8a7a80',
    '#e8925a',
    '#e06c6c',
  ],
  [
    'ethereal',
    'dark',
    '#060b1e',
    '#131a3a',
    '#ffcead',
    '#6d7db6',
    '#7d82d9',
    '#ed5b5a',
  ],
  [
    'everforest',
    'dark',
    '#2d353b',
    '#343f44',
    '#d3c6aa',
    '#4f585e',
    '#7fbbb3',
    '#e67e80',
  ],
  [
    'flexoki-light',
    'light',
    '#fffcf0',
    '#e6e4d9',
    '#100f0f',
    '#878580',
    '#205ea6',
    '#d14d41',
  ],
  [
    'gruvbox',
    'dark',
    '#282828',
    '#3c3836',
    '#d4be98',
    '#7c6f64',
    '#7daea3',
    '#ea6962',
  ],
  [
    'hackerman',
    'dark',
    '#0b0c16',
    '#151828',
    '#ddf7ff',
    '#6a6e95',
    '#82fb9c',
    '#50f872',
  ],
  [
    'kanagawa',
    'dark',
    '#1f1f28',
    '#223249',
    '#dcd7ba',
    '#727169',
    '#dcd7ba',
    '#c34043',
  ],
  [
    'last-horizon',
    'dark',
    '#0c0b0c',
    '',
    '#fafcfb',
    '#584e51',
    '#b59790',
    '#c38b7b',
  ],
  [
    'lumon',
    'dark',
    '#16242d',
    '#1b2d40',
    '#d6e2ee',
    '#4d86b0',
    '#8bc9eb',
    '#4d86b0',
  ],
  [
    'lupine',
    'light',
    '#fafafa',
    '#f5f5f5',
    '#212121',
    '#757575',
    '#3264eb',
    '#c900c4',
  ],
  [
    'matte-black',
    'dark',
    '#121212',
    '#1e1e1e',
    '#bebebe',
    '#555555',
    '#e68e0d',
    '#d35f5f',
  ],
  [
    'miasma',
    'dark',
    '#222222',
    '#2c2c2c',
    '#c2c2b0',
    '#555555',
    '#78824b',
    '#685742',
  ],
  [
    'nord',
    'dark',
    '#2e3440',
    '#3b4252',
    '#d8dee9',
    '#667080',
    '#81a1c1',
    '#bf616a',
  ],
  [
    'retro-82',
    'dark',
    '#05182e',
    '#0a2540',
    '#f6dcac',
    '#3f8f8a',
    '#faa968',
    '#f85525',
  ],
  [
    'ristretto',
    'dark',
    '#2c2525',
    '#3d2f2a',
    '#e6d9db',
    '#72696a',
    '#f38d70',
    '#fd6883',
  ],
  [
    'rose-pine',
    'light',
    '#faf4ed',
    '#f2e9e1',
    '#575279',
    '#9893a5',
    '#56949f',
    '#b4637a',
  ],
  [
    'solitude',
    'dark',
    '#101315',
    '',
    '#cacccc',
    '#4b4e55',
    '#798186',
    '#565d60',
  ],
  [
    'starship',
    'dark',
    '#1c1c1e',
    '#2c2c2e',
    '#f5f5f7',
    '#98989d',
    '#ff9f0a',
    '#ff5f4a',
  ],
  [
    'vantablack',
    'dark',
    '#000000',
    '#1a1a1a',
    '#ffffff',
    '#505050',
    '#8d8d8d',
    '#a4a4a4',
  ],
  [
    'white',
    'light',
    '#ffffff',
    '#c0c0c0',
    '#000000',
    '#c0c0c0',
    '#6e6e6e',
    '#2a2a2a',
  ],
  [
    'tokyo-night',
    '',
    '#1a1b26',
    '#24283b',
    '#c0caf5',
    '#a9b1d6',
    '#7aa2f7',
    '#f7768e',
  ],
];

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

void main() {
  for (final t in _themes) {
    test('text reads flat and in glass in ${t[0]}', () {
      final colors = {
        'background': t[2],
        'foreground': t[4],
        'dark_foreground': t[5],
        'accent': t[6],
        'red': t[7],
        if (t[1].isNotEmpty) 'mode': t[1],
        if (t[3].isNotEmpty) 'lighter_background': t[3],
      };
      final flat = DeskPalette.parse(colors)!;
      expect(flat.glass, isFalse);
      expect(flat.textReads, isTrue);
      final glass = flat.glassed();
      expect(glass.glass, isTrue);
      expect(glass.textReads, isTrue);
      expect(glass.bar.a, greaterThanOrEqualTo(0.3 - 1e-3));
      expect(glass.chromeAlpha, greaterThanOrEqualTo(0.82 - 1e-9));
      expect(flat.dark, t[1] != 'light');
    });
  }

  test('the palette matches the phone', () {
    final p = DeskPalette.parse({
      'background': '#1a1b26',
      'lighter_background': '#24283b',
      'foreground': '#c0caf5',
      'dark_foreground': '#a9b1d6',
      'accent': '#7aa2f7',
      'red': '#f7768e',
    })!;
    expect(_hex(p.accent), '#7aa2f7');
    expect(_hex(p.fg2), '#a9b1d6');
    expect(_hex(p.onAccent), '#000000');
    expect((p.separator.a * 255).round(), 26);
    final e = DeskPalette.parse({
      'background': '#2d353b',
      'foreground': '#d3c6aa',
      'dark_foreground': '#4f585e',
      'accent': '#7fbbb3',
    })!;
    expect(contrast(e.fg2, e.elevated), greaterThanOrEqualTo(4.5));
    expect(_hex(e.fg2), isNot('#4f585e'));
    expect(_hex(e.elevated), '#3a4144');
    expect(contrast(e.red, e.elevated), greaterThanOrEqualTo(4.5));
    expect(e.red.r, greaterThan(e.red.g));
    expect(DeskPalette.parse({'background': '#000000'}), isNull);
  });

  test('a theme reads its colors and mode, and falls back without them', () {
    final colors = readColors(
      'mode = "light"\naccent = "#112233"\nbackground = "#FFFCF0"\n'
      '# note = "#000000"\nmuted = 12\n',
    );
    expect(colors, {
      'mode': 'light',
      'accent': '#112233',
      'background': '#FFFCF0',
    });
    final theme = DeskTheme.of(colors);
    expect(theme.light, isTrue);
    expect(theme.colors, {'accent': '#112233', 'background': '#FFFCF0'});

    final none = DeskTheme.of(const {});
    expect(none.light, isFalse);
    expect(none.colors, isEmpty);
    expect(_hex(none.flat.bg), '#1c1c1e');
    expect(_hex(none.flat.accent), '#ffd60a');
  });
}
