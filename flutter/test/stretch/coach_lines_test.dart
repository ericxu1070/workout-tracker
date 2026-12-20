import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/stretch/coach_lines.dart';
import 'package:repsilon/stretch/stretch_moves.dart';
import 'package:repsilon/stretch/stretch_player.dart';
import 'package:repsilon/stretch/stretch_routine.dart';

Set<String> _said(StretchRoutine routine) {
  final player = StretchPlayerState(routine);
  final words = <String>{};
  while (!player.isFinished) {
    words.addAll(player.drainCues().map((c) => c.words).nonNulls);
    player.advance(250);
  }
  return words..addAll(player.drainCues().map((c) => c.words).nonNulls);
}

void main() {
  final recorded = [
    for (final v in CoachVoice.values)
      if (v != CoachVoice.phone) v,
  ];

  test('every phrase a library move or built-in routine cues is recorded', () {
    final routines = [
      for (final moves in [
        StretchMoves.all,
        [for (final m in StretchMoves.all) m.copyWith(isDynamic: true)],
        [for (final m in StretchMoves.all) m.copyWith(holdSec: 5)],
      ])
        StretchRoutine('library', 'Library', '', '', moves),
      for (var d = 0; d < 3; d++)
        ...StretchRoutines.all(null, Day(2030, 3, 14 + d)),
      StretchRoutines.flexibilityLegs(),
      StretchRoutines.flexibilityBack(),
      StretchRoutines.flexibilityRest(),
    ];
    final said = {for (final r in routines) ..._said(r)};
    expect(said.difference(coachLines.keys.toSet()), isEmpty);
    expect(coachLines.keys.toSet().difference(said), isEmpty);
  });

  test('a phrase outside the inventory has no clip', () {
    expect(clipOf(CoachVoice.brian, 'My own move'), isNull);
    expect(clipOf(CoachVoice.phone, 'Start'), isNull);
    expect(clipOf(CoachVoice.lily, 'Start'), 'assets/voice/lily/start.ogg');
  });

  test('each recorded voice has every clip, rendered from its text', () {
    final manifest = jsonDecode(
      File('assets/voice/manifest.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final slugs = {for (final w in coachLines.keys) clipSlug(w): w};
    expect(slugs, hasLength(coachLines.length));
    for (final v in recorded) {
      expect(pubspec, contains('- assets/voice/${v.name}/\n'));
      final files = {
        for (final f in Directory('assets/voice/${v.name}').listSync())
          f.uri.pathSegments.last,
      };
      expect(files, {for (final s in slugs.keys) '$s.ogg'});
      final clips = manifest[v.name] as Map<String, Object?>;
      expect(clips.keys.toSet(), slugs.keys.toSet());
      for (final MapEntry(key: slug, value: words) in slugs.entries) {
        expect(clips[slug], containsPair('say', coachLines[words]));
        expect(clips[slug], containsPair('words', words));
      }
    }
  });
}
