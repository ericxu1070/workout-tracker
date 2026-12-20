import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/ui/theme.dart';

import 'curves_test.dart' show leanRatio;

Map<String, String> _defs(String source) => {
  for (final m in RegExp(
    r'^def (\w+) : [^=]+ := (.+)$',
    multiLine: true,
  ).allMatches(source))
    m[1]!: m[2]!,
};

List<int> _ints(String s) => [
  for (final m in RegExp(r'\d+').allMatches(s)) int.parse(m[0]!),
];

List<int> _spans(String dart, String name) {
  final block = RegExp('const $name = [^;]*;')
      .firstMatch(dart)![0]!
      .replaceAll(RegExp(r'held: \w+,'), '');
  return [
    for (final m in RegExp(r'\(at: (\d+), ms: (\d+)\)').allMatches(block)) ...[
      int.parse(m[1]!),
      int.parse(m[2]!),
    ],
  ];
}

void main() {
  final lean = _defs(
    File('../proofs/RepsilonProofs/Motion/Staggers.lean').readAsStringSync(),
  );
  final menu = File('lib/app/track_menu.dart').readAsStringSync();

  test('the + menu runs on the spans Lean states', () {
    expect(_ints(lean['scrimSpan']!), _spans(menu, '_scrim'));
    expect(_ints(lean['tapRings']!), _spans(menu, '_tap'));
    expect(_ints(lean['bloomRings']!), _spans(menu, '_bloom'));
    expect(_ints(lean['fallSpans']!), _spans(menu, '_falls'));
    expect(_ints(lean['trackCloseMs']!), [Motion.trackClose.inMilliseconds]);
  });

  test('the pour, the cup and the fades take the durations Lean states', () {
    final durations = {
      'pourMs': Motion.pour,
      'pourLandMs': Motion.pourLand,
      'pourGoalMs': Motion.pourGoal,
      'landSettleMs': Motion.landSettle,
      'cupFillMs': Motion.cupFill,
      'drainMs': Motion.drain,
      'sheetInMs': Motion.sheetIn,
      'sheetOutMs': Motion.sheetOut,
      'undoFadeInMs': Motion.undoFadeIn,
      'undoFadeOutMs': Motion.undoFadeOut,
      'discloseOutMs': Motion.discloseOut,
      'discloseFadeOutMs': Motion.discloseFadeOut,
    };
    for (final MapEntry(:key, :value) in durations.entries) {
      expect(_ints(lean[key]!), [value.inMilliseconds], reason: key);
    }
  });

  test('the literal fades in the app are the ones Lean states', () {
    final player = File('lib/stretch_ui/player_screen.dart').readAsStringSync();
    final slide = RegExp(
      r'Motion\.of\(context, const Duration\(milliseconds: (\d+)\)\)',
    ).firstMatch(player)!;
    final fade = RegExp(r'incoming \? (\d+) / (\d+) : (\d+) / (\d+);')
        .firstMatch(player)!;
    expect(_ints(lean['digitSlideMs']!), [int.parse(slide[1]!)]);
    expect(fade[2], slide[1]);
    expect(fade[4], slide[1]);
    expect(_ints(lean['digitInMs']!), [int.parse(fade[1]!)]);
    expect(_ints(lean['digitOutMs']!), [int.parse(fade[3]!)]);
    final components = File('lib/ui/components/routes.dart').readAsStringSync();
    final route = RegExp(
      r'curve: const Interval\(0, ([\d /]+), curve: Curves\.fastOutSlowIn\)',
    ).firstMatch(components)!;
    expect(leanRatio(lean['routeFadeEnd']!), leanRatio(route[1]!));
  });
}
