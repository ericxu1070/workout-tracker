import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _timed = [
  'highlight',
  'follow',
  'lift',
  'swell',
  'appear',
  'zoom',
  'pages',
  'pagesSettle',
  'pagesEdge',
  'pour',
  'pourLand',
  'pourGoal',
  'land',
  'landSettle',
  'cupFill',
  'drain',
  'pagesCurve',
  'sheetSettle',
  'fadeIn',
  'fadeOut',
  'blurIn',
  'blurOut',
  'recolor',
  'pressIn',
  'pressOut',
  'sheetIn',
  'sheetOut',
  'scrimIn',
  'scrimOut',
  'undoFadeIn',
  'undoFadeOut',
  'toggle',
  'discloseIn',
  'discloseOut',
  'discloseFadeOut',
  'chevron',
  'trackGrow',
  'trackClose',
  'magnify',
  'bloom',
  'collapse',
  'rippleIn',
  'rippleOut',
  'wheelIn',
  'wheelOut',
  'wheelHint',
];

String _code(String source) =>
    source.split('\n').where((l) => !l.trimLeft().startsWith('//')).join('\n');

String _withoutGuarded(String code) {
  final out = StringBuffer();
  var i = 0;
  while (i < code.length) {
    final at = code.indexOf('Motion.of(', i);
    if (at < 0) break;
    out.write(code.substring(i, at));
    var depth = 0;
    var j = at + 'Motion.of'.length;
    do {
      if (code[j] == '(') depth++;
      if (code[j] == ')') depth--;
      j++;
    } while (depth > 0);
    i = j;
  }
  out.write(code.substring(i));
  return out.toString();
}

Map<String, int> motionUses() {
  final uses = <String, int>{};
  final word = RegExp('Motion\\.(${_timed.join('|')})\\b');
  for (final f in Directory('lib').listSync(recursive: true)) {
    if (f is! File || !f.path.endsWith('.dart')) continue;
    if (f.path.endsWith('ui/theme.dart')) continue;
    final code = _withoutGuarded(_code(f.readAsStringSync()));
    for (final m in word.allMatches(code)) {
      final key = '${f.path.substring(4)} ${m[1]}';
      uses[key] = (uses[key] ?? 0) + 1;
    }
  }
  return uses;
}

/// [passed]: the caller hands the file a flag it set from `Motion.on`.
enum Use { guarded, passed, share, scroll, finding }

const _passes = {
  'ui/components/wheel.dart': (
    'ui/components/fields.dart',
    'glides: Motion.on(context)',
  ),
};

const _reviewed = <String, (int, Use)>{
  'app/track_menu.dart bloom': (1, Use.guarded),
  'app/track_menu.dart collapse': (2, Use.guarded),
  'app/track_menu.dart magnify': (4, Use.guarded),
  'app/track_menu.dart trackClose': (2, Use.guarded),
  'exercises/library.dart zoom': (1, Use.guarded),
  'exercises/row_zoom.dart zoom': (1, Use.guarded),
  'food_ui/meal_sheet.dart pages': (1, Use.guarded),
  'food_ui/meal_sheet.dart sheetIn': (1, Use.guarded),
  'history/history_screen.dart pagesCurve': (1, Use.guarded),
  'history/history_screen.dart pagesSettle': (1, Use.guarded),
  'ui/components/disclosure.dart blurIn': (1, Use.share),
  'ui/components/disclosure.dart blurOut': (1, Use.share),
  'ui/components/disclosure.dart discloseFadeOut': (1, Use.share),
  'ui/components/disclosure.dart discloseIn': (1, Use.guarded),
  'ui/components/disclosure.dart discloseOut': (2, Use.guarded),
  'ui/components/page_frame.dart lift': (1, Use.guarded),
  'ui/components/routes.dart pages': (1, Use.scroll),
  'ui/components/routes.dart pagesEdge': (2, Use.scroll),
  'ui/components/undo_bar.dart sheetIn': (2, Use.guarded),
  'ui/components/undo_bar.dart sheetOut': (2, Use.guarded),
  'ui/components/undo_bar.dart sheetSettle': (1, Use.guarded),
  'ui/components/undo_bar.dart undoFadeIn': (1, Use.share),
  'ui/components/undo_bar.dart undoFadeOut': (1, Use.share),
  'ui/components/wheel.dart pages': (1, Use.passed),
  'ui/components/wheel.dart wheelHint': (1, Use.passed),
  'ui/components/wheel.dart wheelOut': (1, Use.passed),
  'ui/sheets.dart scrimIn': (1, Use.guarded),
  'ui/sheets.dart scrimOut': (1, Use.guarded),
  'ui/sheets.dart sheetIn': (1, Use.guarded),
  'ui/sheets.dart sheetOut': (1, Use.guarded),
  'ui/sheets.dart sheetSettle': (2, Use.guarded),
  'ui/step_pill.dart appear': (1, Use.guarded),
  'ui/step_pill.dart highlight': (1, Use.guarded),
  'ui/thumb.dart follow': (1, Use.guarded),
  'ui/thumb.dart highlight': (1, Use.guarded),
  'ui/thumb.dart lift': (1, Use.guarded),
  'ui/thumb.dart swell': (1, Use.guarded),
  'workout/set_bar.dart sheetIn': (1, Use.guarded),
  'water/water_screen.dart cupFill': (2, Use.guarded),
  'water/water_screen.dart drain': (1, Use.guarded),
  'water/water_screen.dart highlight': (1, Use.guarded),
  'water/water_screen.dart land': (1, Use.guarded),
  'water/water_screen.dart landSettle': (2, Use.guarded),
  'water/water_screen.dart pour': (2, Use.guarded),
  'water/water_screen.dart pourGoal': (3, Use.guarded),
  'water/water_screen.dart pourLand': (2, Use.guarded),
};

void main() {
  test('every Motion duration and spring outside Motion.of was reviewed', () {
    expect(motionUses(), {
      for (final MapEntry(:key, value: (n, _)) in _reviewed.entries) key: n,
    });
    for (final MapEntry(:key, value: (_, use)) in _reviewed.entries) {
      final path = key.split(' ').first;
      if (use == Use.passed) {
        final (caller, flag) = _passes[path]!;
        expect(File('lib/$caller').readAsStringSync(), contains(flag));
      }
      if (use != Use.guarded) continue;
      final file = File('lib/$path').readAsStringSync();
      expect(
        file,
        anyOf(contains('Motion.on('), contains('Motion.of(')),
        reason: key,
      );
    }
  });

  test('with animations off nothing moves', () {
    expect([
      for (final MapEntry(:key, value: (_, use)) in _reviewed.entries)
        if (use == Use.finding) key,
    ], isEmpty);
  });
}
