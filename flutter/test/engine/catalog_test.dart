import 'dart:io';

import 'package:repsilon/engine/ladders.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/load.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/stretch/stretch_moves.dart';
import 'package:repsilon/stretch/stretch_routine.dart';
import 'package:test/test.dart';

import '../kotlin_app.dart';

const _kotlin = '$kotlinApp/src/main/java/dev/gzclp/tracker';

String _read(String path) => File('$_kotlin/$path').readAsStringSync();

String _camel(String constant) {
  final parts = constant.toLowerCase().split('_');
  return parts.first +
      parts.skip(1).map((p) => p[0].toUpperCase() + p.substring(1)).join();
}

void main() {
  test('the original catalog is the Kotlin catalog, move for move', () {
    final src = _read('engine/Programs.kt');
    final moves = [
      for (final m in RegExp(
        r'^\s+Move\((.*)\),$',
        multiLine: true,
      ).allMatches(src))
        m[1]!,
    ];
    final dart = [
      for (final m in Catalog.original)
        [
          '"${m.id}"',
          '"${m.name}"',
          if (m.lower || m.equipment != null) '${m.lower}',
          if (m.equipment != null) 'Equipment.${m.equipment!.label}',
          if (m.oneSided) 'oneSided = true',
          if (m.hold) 'hold = true',
        ].join(', '),
    ];
    expect(dart, moves);
  }, skip: withoutKotlin);

  test('every built-in program but ADR 90\'s Dart-only presets has the '
      'Kotlin days and exercises', () {
    final src = _read('engine/Programs.kt');
    final days = [
      for (final m in RegExp(r'(?:gz|day)\(("[^)]*)\)').allMatches(src)) m[1]!,
    ];
    final dart = [
      for (final p in Programs.all)
        if (!const {'bbr', 'wendler', 'wendler_bbb'}.contains(p.id))
          for (final d in p.days)
            p.gzclp
                ? '"${d.id}", ${d.slots.map((s) => '"${s.ex}"').join(', ')}'
                : '"${d.id}", "${d.title}", ${d.slots.map((s) => '"${s.ex}"').join(', ')}',
    ];
    expect(dart, days);
  }, skip: withoutKotlin);

  test('ladders, and the original moves\' muscles and bodyweight factors, '
      'are the Kotlin tables', () {
    final ladders = _read('engine/Ladders.kt');
    expect(
      Ladders.all.expand((l) => l).toList(),
      RegExp(r'"([a-z_]+)"')
          .allMatches(ladders.substring(0, ladders.indexOf('/** The step')))
          .map((m) => m[1])
          .toList(),
    );
    final muscles = _read('log/Muscles.kt');
    final rows = RegExp(r'"(\w+)" to t\("([A-Z_ ]*)"(?:, "([A-Z_ ]*)")?\)')
        .allMatches(muscles)
        .map((m) => '${m[1]} ${m[2]} ${m[3] ?? ''}'.trim())
        .toList();
    expect([
      for (final MapEntry(:key, :value) in Muscles.catalog.entries)
        if (!Catalog.addedIds.contains(key))
          '$key ${value.primary.map((m) => m.constant).join(' ')} '
                  '${value.secondary.map((m) => m.constant).join(' ')}'
              .trim(),
    ], rows);
    final load = _read('log/Load.kt');
    const sourced = {
      'pistol_squat': (0.8, 0.94),
      'dip': (0.95, 0.96),
      'ring_dip': (0.95, 0.96),
      'push_up': (0.65, 0.64),
      'decline_push_up': (0.75, 0.72),
      'inverted_row': (0.5, 0.7),
      'bulgarian_split_squat': (0.84, 0.6),
    };
    expect(
      defaultBodyweightFactors.entries
          .where((e) => !Catalog.addedIds.contains(e.key))
          .map((e) => '${e.key} ${sourced[e.key]?.$1 ?? e.value}'),
      RegExp(r'"(\w+)" to ([0-9.]+),')
          .allMatches(load)
          .map((m) => '${m[1]} ${double.parse(m[2]!)}'),
    );
    for (final MapEntry(:key, value: (_, now)) in sourced.entries) {
      expect(
        defaultBodyweightFactors[key],
        now,
        reason: '$key takes its source\'s value (ADR 70)',
      );
    }
  }, skip: withoutKotlin);

  test('stretch moves and built-in routine ids are the Kotlin ones', () {
    final src = _read('stretch/StretchMoves.kt');
    final blocks = {
      for (final m in RegExp(
        r'val (\w+) = StretchMove\((.*?)\n    \)\n',
        dotAll: true,
      ).allMatches(src))
        _camel(m[1]!): m[2]!,
    };
    final all = src.substring(src.indexOf('val ALL'), src.indexOf('fun of('));
    expect(
      StretchMoves.all.length,
      RegExp(r'[A-Z][A-Z0-9_]{2,}').allMatches(all).length - 1,
    );
    for (final move in StretchMoves.all) {
      final block = blocks.values.firstWhere(
        (b) => b.contains('id = "${move.id}"'),
      );
      final kotlinHold = int.parse(
        RegExp(r'holdSec = (\d+),').firstMatch(block)![1]!,
      );
      if (move.holdSec != kotlinHold) {
        expect(
          (move.isUnilateral, move.isDynamic, move.holdSec),
          (true, false, 60),
          reason: '${move.id}: only a one-sided stretch holds 60 s (ADR 60)',
        );
      }
      expect(
        block,
        contains(
          'BodyArea.${move.targetArea.name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]}').toUpperCase()}',
        ),
      );
      expect(block.contains('isUnilateral = true'), move.isUnilateral);
    }
    final routines = _read('stretch/StretchRoutine.kt');
    final library = RegExp(r'preset\(\s*"([a-z0-9-]+)"')
        .allMatches(routines)
        .map((m) => m[1]!)
        .where((id) => id.contains('-'));
    expect(StretchRoutines.ids, {
      'after_workout',
      'flexibility',
      'dance',
      'athletics',
      'athletics_dynamic',
      ...library,
    });
  }, skip: withoutKotlin);
}
