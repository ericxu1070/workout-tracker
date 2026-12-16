import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/icons.dart';
import 'package:repsilon/ui/theme.dart';

import '../ui/controls_test.dart' show host, size;

final _q = RegExp(r'\((-?\d+) : ℚ\) / (\d+)');

double _rat(String s) {
  final m = _q.firstMatch(s)!;
  return int.parse(m[1]!) / int.parse(m[2]!);
}

class _Item {
  _Item(
    this.site,
    this.kind,
    this.text,
    this.style,
    this.wt,
    this.scale,
    this.m,
    this.c,
  );
  final String site, kind, text, style;
  final int wt;
  final double scale, m, c;
  double box(double w) => m * w + c;
  (String, String, double) get key => (site, text, scale);
}

class _Lean {
  final advances = <int, Map<String, int>>{};
  final kerns = <int, Map<String, int>>{};
  final styles = <String, ({double size, int wt, double em, bool tnum})>{};
  final items = <_Item>[];
  final findings = <(String, String, double)>[];
  final stacked = <(String, double)>[];
  final borderline = <(String, double)>[];
  final fallbacks = <(String, String, double)>[];
  final barStacks = <(String, double)>[];
  final labels = <(String, String)>[];

  _Lean(String source) {
    final field = RegExp(
      r'site := "(.*?)", kind := "(.*?)", text := "(.*?)", style := "(.*?)", wt := (\d+), '
      r'scale := (\(.*?\) / \d+), m := (\(.*?\) / \d+), c := (\(.*?\) / \d+) \}',
    );
    final style = RegExp(
      r'name := "(.*?)", size := (\(.*?\) / \d+), wt := (\d+), em := (\(.*?\) / \d+), tnum := (true|false)',
    );
    final adv = RegExp(r"^    \('(.)', (-?\d+)\),$");
    final kern = RegExp(r"^    \(\('(.)', '(.)'\), (-?\d+)\),$");
    final head = RegExp(r'^  \((\d+), \[$');
    final tri = RegExp(r'^  \("(.*?)", "(.*?)", (\(.*?\) / \d+)\),$');
    final duo = RegExp(r'^  \("(.*?)", (\(.*?\) / \d+)\),$');
    final label = RegExp(r'^  \("(.*?)", "(.*?)", ".*?"\),$');
    var section = '';
    var wt = 0;
    for (final line in source.split('\n')) {
      if (line.startsWith('def ')) {
        section = line.split(' ')[1];
        continue;
      }
      switch (section) {
        case 'advances' || 'kerns':
          if (head.firstMatch(line) case final h?) {
            wt = int.parse(h[1]!);
            (section == 'advances' ? advances : kerns)[wt] = {};
          } else if (section == 'advances') {
            if (adv.firstMatch(line) case final a?) {
              advances[wt]![a[1]!] = int.parse(a[2]!);
            }
          } else if (kern.firstMatch(line) case final k?) {
            kerns[wt]!['${k[1]}${k[2]}'] = int.parse(k[3]!);
          }
        case 'styles':
          if (style.firstMatch(line) case final s?) {
            styles[s[1]!] = (
              size: _rat(s[2]!),
              wt: int.parse(s[3]!),
              em: _rat(s[4]!),
              tnum: s[5] == 'true',
            );
          }
        case 'items':
          if (field.firstMatch(line) case final f?) {
            items.add(
              _Item(
                f[1]!,
                f[2]!,
                f[3]!,
                f[4]!,
                int.parse(f[5]!),
                _rat(f[6]!),
                _rat(f[7]!),
                _rat(f[8]!),
              ),
            );
          }
        case 'findings' || 'fallbacks':
          if (tri.firstMatch(line) case final t?) {
            (section == 'findings' ? findings : fallbacks).add((
              t[1]!,
              t[2]!,
              _rat(t[3]!),
            ));
          }
        case 'stacked' || 'borderline' || 'barStacks':
          if (duo.firstMatch(line) case final d?) {
            final list = switch (section) {
              'stacked' => stacked,
              'borderline' => borderline,
              _ => barStacks,
            };
            list.add((d[1]!, _rat(d[2]!)));
          }
        case 'labels':
          if (label.firstMatch(line) case final l?) labels.add((l[1]!, l[2]!));
      }
    }
  }

  double width(_Item i, String t, int d, {bool floored = false}) {
    final st = styles[i.style]!;
    final px = floored
        ? (st.size * i.scale * 64).floorToDouble() / 64
        : st.size * i.scale + d / 64;
    var u = 0.0;
    for (var k = 0; k < t.length; k++) {
      u += (advances[i.wt]![t[k]]! + d) / 64;
      if (k + 1 < t.length) u += (kerns[i.wt]!['${t[k]}${t[k + 1]}']! + d) / 64;
    }
    return u * px / 2048 + t.length * st.em * st.size;
  }

  List<String> parts(_Item i) => switch (i.kind) {
    'track' => i.text.split(' '),
    'wrap' => i.text.split('|'),
    _ => [i.text],
  };
}

TextStyle _real(String name) => switch (name) {
  'largeTitle' => TextStyles.largeTitle,
  'title1' => TextStyles.title1,
  'title2' => TextStyles.title2,
  'title3' => TextStyles.title3,
  'headline' => TextStyles.headline,
  'body' => TextStyles.body,
  'subhead' => TextStyles.subhead,
  'footnote' => TextStyles.footnote,
  'caption' => TextStyles.caption,
  'display' => TextStyles.display,
  'tabLabel' => TextStyles.tabLabel,
  _ => throw ArgumentError(name),
};

TextStyle _styleOf(_Item i) {
  final base = TextStyles.weighted(_real(i.style), i.wt);
  return i.site == 'fixed.value' ? TextStyles.tabularOf(base) : base;
}

double _measure(String text, TextStyle style, double scale) => (TextPainter(
  text: TextSpan(text: text, style: style),
  textDirection: TextDirection.ltr,
  textScaler: TextScaler.linear(scale),
  maxLines: 1,
)..layout()).width;

void main() {
  final lean = _Lean(
    File('../proofs/RepsilonProofs/Font/Data.lean').readAsStringSync(),
  );
  var worst = 0.0;
  var worstAt = '';
  var checked = 0;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto.ttf'));
    await loader.load();
  });

  tearDownAll(() {
    final line =
        'font: $checked widths, max |measured - model with the size cut to 1/64 px| = ${worst.toStringAsExponential(2)} dp at $worstAt';
    stdout.writeln(line);
  });

  test('the Lean data parsed whole', () {
    expect(lean.advances.keys, [400, 500, 600, 700]);
    expect(lean.kerns.keys, [400, 500, 600, 700]);
    expect(lean.styles, hasLength(11));
    expect(lean.items.length, greaterThan(800));
    expect(lean.findings, isEmpty);
    expect(lean.fallbacks, [('seg.theme', 'System', 1.0)]);
    expect(lean.barStacks, [('bar.food', 1.3)]);
  });

  test('every label Lean fits is a string the app shows', () {
    final lib = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f.readAsStringSync(),
    ].join();
    const filled = {
      'Keep 99 photos': [r"'Keep $n photos'"],
      'Save 1000.0 lb': [r"'Save ${lbTenths(s.lb)}'", r"'Save $shown lb'"],
      '7-day average 1000.0 lb': [
        r"'7-day average ${lbTenths(avg.values.last)}'",
      ],
      'Total 99999 lb among lifters like you': [
        r"'Total ${total.lb} lb among lifters like you'",
      ],
    };
    expect(lean.labels, isNotEmpty);
    for (final (site, text) in lean.labels) {
      expect(
        (filled[text] ?? ["'$text'"]).any(lib.contains),
        isTrue,
        reason: '$site "$text"',
      );
    }
  });

  test('TextStyles has the sizes, weights and spacing Lean assumes', () {
    final names = {
      'largeTitle',
      'title1',
      'title2',
      'title3',
      'headline',
      'body',
      'subhead',
      'footnote',
      'caption',
      'display',
      'tabLabel',
    };
    expect(lean.styles.keys.toSet(), names);
    for (final MapEntry(:key, :value) in lean.styles.entries) {
      final s = _real(key);
      expect(s.fontSize, value.size, reason: key);
      expect(s.fontWeight, FontWeight.values[value.wt ~/ 100 - 1], reason: key);
      expect(
        s.letterSpacing!,
        closeTo(value.em * value.size, 1e-9),
        reason: key,
      );
      expect(s.fontFamily, TextStyles.family, reason: key);
      expect(
        s.fontFeatures?.contains(const FontFeature.tabularFigures()) ?? false,
        value.tnum,
        reason: key,
      );
    }
  });

  test('every measured width lies inside the Lean interval', () {
    for (final i in lean.items) {
      final style = _styleOf(i);
      for (final t in lean.parts(i)) {
        final lo = lean.width(i, t, -1);
        final hi = lean.width(i, t, 1);
        final got = _measure(t, style, i.scale);
        final err = (got - lean.width(i, t, 0, floored: true)).abs();
        if (err > worst) {
          worst = err;
          worstAt = '${i.site} "$t" x${i.scale} ${i.style}/${i.wt}';
        }
        checked++;
        expect(
          got,
          inInclusiveRange(lo - 0.01, hi + 0.01),
          reason: '${i.site} "$t" ${i.style} ${i.wt} x${i.scale}',
        );
      }
    }
    expect(worst, lessThan(0.005));
  });

  test('a box holds what Lean says it holds, and a finding overflows', () {
    final found = lean.findings.toSet();
    final fallbacks = lean.fallbacks.toSet();
    final stacks = <(String, double)>{};
    for (final i in lean.items.where((i) => i.kind != 'line')) {
      final style = _styleOf(i);
      final widths = [
        for (final t in lean.parts(i)) _measure(t, style, i.scale),
      ];
      final room = i.kind == 'track'
          ? math.max(i.box(320), widths.reduce(math.max))
          : i.box(320);
      final fits = widths.every((w) => w <= room);
      final reason = '${i.site} "${i.text}" x${i.scale} ${i.kind}';
      switch (i.kind) {
        case 'oneline':
          expect(fits, isFalse, reason: reason);
        case 'glyph':
          expect(fits, !fallbacks.contains(i.key), reason: reason);
        case 'half':
          if (!fits) stacks.add((i.site, i.scale));
        default:
          expect(fits, !found.contains(i.key), reason: reason);
      }
    }
    expect(stacks, lean.barStacks.toSet());
  });

  test('the halves pairs stack exactly where Lean says', () {
    final lines = lean.items.where((i) => i.kind == 'line');
    final stacks = <(String, double)>{};
    for (final i in lines) {
      if (_measure(i.text, _styleOf(i), i.scale) > i.box(320)) {
        stacks.add((i.site, i.scale));
      }
    }
    expect(stacks.containsAll(lean.stacked), isTrue);
    expect({...lean.stacked, ...lean.borderline}.containsAll(stacks), isTrue);
  });

  for (final site in {
    for (final i in lean.items)
      if (i.site.startsWith('seg.')) i.site,
  }) {
    testWidgets('the real Segmented at $site wraps, fits or drops its words '
        'as Lean says, at 320 dp', (tester) async {
      final cells = lean.items.where((i) => i.site == site).toList();
      final glyph = cells.first.kind == 'glyph';
      final options = [
        for (final c in cells)
          if (c.kind != 'wrap') c.text,
      ];
      final n = options.length;
      final inset = -(cells.first.c + (glyph ? 46 : 8)) * n - 8;
      final shown = {
        for (final c in cells)
          if (c.kind != 'oneline')
            c.kind == 'wrap' ? c.text.replaceAll('|', ' ') : c.text: c.text
                .replaceAll('|', '\n'),
      };
      final box = cells.first.box(320);
      for (final s in [1.0, 1.3, 2.0]) {
        await size(tester, 320, 400);
        await tester.pumpWidget(
          host(
            SizedBox(
              width: 320 - inset,
              child: Segmented(
                options,
                0,
                (_) {},
                glyphs: glyph ? [for (final _ in options) Glyph.sun] : null,
              ),
            ),
            scale: s,
          ),
        );
        final reason = '$site x$s';
        expect(tester.takeException(), isNull, reason: reason);
        final texts = tester
            .widgetList<RichText>(
              find.descendant(
                of: find.byType(Segmented),
                matching: find.byType(RichText),
              ),
            )
            .toList();
        if (glyph) {
          final dropped = lean.fallbacks.any((f) => f.$1 == site);
          expect(texts.isEmpty, dropped, reason: reason);
          continue;
        }
        expect(
          {for (final t in texts) t.text.toPlainText()},
          {for (final o in options) shown[o]!},
          reason: reason,
        );
        for (final t in texts) {
          for (final part in t.text.toPlainText().split('\n')) {
            final w = (TextPainter(
              text: TextSpan(text: part, style: t.text.style),
              textDirection: TextDirection.ltr,
              textScaler: t.textScaler,
              maxLines: 1,
            )..layout()).width;
            expect(w, lessThanOrEqualTo(box), reason: '$reason "$part"');
          }
        }
      }
    });
  }

  testWidgets('fitLabels at tab.bar holds as Lean says', (tester) async {
    final cells = lean.items.where((i) => i.site == 'tab.bar').toList();
    final room = cells.first.box(320);
    for (final s in [1.0, 1.3, 2.0]) {
      late TextStyle fitted;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(s)),
          child: Builder(
            builder: (context) {
              fitted = fitLabels(
                context,
                [for (final c in cells) c.text],
                TextStyles.tabLabel,
                room,
              );
              return const SizedBox();
            },
          ),
        ),
      );
      final widest = cells
          .map((c) => _measure(c.text, TextStyles.weighted(fitted, 600), s))
          .reduce(math.max);
      expect(widest, lessThanOrEqualTo(room), reason: 'tab.bar x$s');
    }
  });

  for (final f in lean.findings) {
    final site = f.$1;
    final i = lean.items.firstWhere((i) => i.key == f);
    final room = i.box(320);
    test(
      'finding: $site "${f.$2}" x${f.$3} fits its box',
      () => expect(
        lean
            .parts(i)
            .map((t) => _measure(t, _styleOf(i), i.scale))
            .reduce(math.max),
        lessThanOrEqualTo(room),
      ),
      skip:
          'Finding: $site "${f.$2}" (${i.style} ${i.wt}) is wider than its ${room.toStringAsFixed(1)} dp box at 320 dp, text scale ${f.$3}',
    );
  }
}
