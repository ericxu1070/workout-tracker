import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/form/accessories.dart';
import 'package:repsilon/form/bodyweight.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/gym.dart';
import 'package:repsilon/form/holds.dart';
import 'package:repsilon/form/lifts.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/one_sided.dart';
import 'package:repsilon/form/rig.dart';
import 'package:repsilon/form/stretches.dart';
import 'package:repsilon/form/skin.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/log/builtins.dart';
import 'package:repsilon/log/muscles.dart';

import 'cases.dart';

String _bone(Spot s) => s.bone.name
    .replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]}')
    .toUpperCase();

Map<String, Object?>? _focus(Focus? f) {
  if (f == null) return null;
  final shares = f.figure;
  return {
    'reach': f.reach,
    'worked': f.worked,
    'held': f.held,
    'spots': [
      for (final s in f.spots) [_bone(s), s.at.x, s.at.y, s.at.z],
    ],
    'figure': [for (var i = 0; i < shares.length; i += 120) shares[i]],
  };
}

List<List<double>> _strength(Map<String, Object?> input) {
  final from = input['from']! as List<Object?>;
  return [
    for (final (i, t) in (input['tempos']! as List<Object?>).indexed)
      () {
        final x = [for (final n in t! as List<Object?>) n];
        final tempo = Tempo(
          (x[0]! as num).toDouble(),
          (x[1]! as num).toDouble(),
          (x[2]! as num).toDouble(),
          (x[3]! as num).toDouble(),
          (from[i] as num?)?.toDouble(),
        );
        return [
          for (final d in const [-0.2, 0.0, 0.3, 0.77, 1.0, 1.4])
            for (final moving in const [true, false])
              Worked.strength(tempo, d, moving),
        ];
      }(),
  ];
}

Object? _solved(Map<String, Object?> input) => input.containsKey('stretch')
    ? withBody(
        input['body']! as String,
        () => _focus(stretchFocus[input['stretch']! as String]),
      )
    : _strength(input);

String _name(Map<String, Object?> input) => input.containsKey('stretch')
    ? 'the ${input['stretch']} stretch on ${input['body']}'
    : 'strength through a rep';

/// Every exercise the figure plays.
final _exercises = [
  for (final defs in [lifts, accessories, gym, bodyweight, holds, oneSided])
    ...defs.keys,
];

/// The bones each muscle may light.
const _where = {
  Muscle.chest: {Bone.chest, Bone.armL},
  Muscle.shoulders: {Bone.chest, Bone.armL},
  Muscle.rearDelts: {Bone.chest, Bone.armL},
  Muscle.biceps: {Bone.armL, Bone.forearmL},
  Muscle.triceps: {Bone.armL, Bone.forearmL},
  Muscle.forearms: {Bone.armL, Bone.forearmL, Bone.handL},
  Muscle.abs: {Bone.chest, Bone.waist, Bone.pelvis, Bone.thighL},
  Muscle.obliques: {Bone.chest, Bone.armL, Bone.waist, Bone.pelvis},
  Muscle.traps: {Bone.chest, Bone.neck, Bone.armL},
  Muscle.upperBack: {Bone.chest, Bone.armL, Bone.waist},
  Muscle.lowerBack: {Bone.waist, Bone.pelvis, Bone.chest},
  Muscle.glutes: {Bone.pelvis, Bone.thighL, Bone.waist},
  Muscle.quads: {Bone.pelvis, Bone.thighL, Bone.shinL},
  Muscle.hamstrings: {Bone.pelvis, Bone.thighL, Bone.shinL},
  Muscle.adductors: {Bone.pelvis, Bone.thighL},
  Muscle.calves: {Bone.thighL, Bone.shinL, Bone.footL},
};

/// What each vertex of the body in use may light as, read straight from its
/// baked file: how deep in [Muscle.values] it is, in units, on which side of
/// the body, and whether it is head or hair.
({List<List<double>> deep, List<double> x, List<bool> bare}) _map() {
  final file = bodyFile('skin-${Figure.shape}');
  final n = file.getInt32(0, Endian.little);
  final each = file.getInt32(4, Endian.little);
  expect(each, Muscle.values.length);
  final pos = Figure.mesh.pos;
  int at(int row, int v) => file.getUint8(8 + (each + row) * n + v);
  return (
    deep: [
      for (var v = 0; v < n; v++)
        [
          for (var m = 0; m < each; m++)
            (file.getUint8(8 + v * each + m) - 128) / 4,
        ],
    ],
    x: [for (var v = 0; v < n; v++) pos[v * 3]],
    bare: [for (var v = 0; v < n; v++) at(1, v) > 200 || at(2, v) > 110],
  );
}

void main() {
  setUpAll(loadBodies);

  final changed = changedCases('figure_focus_changed', _solved);
  final mine = {for (final c in changed) caseKey(c)};

  test('every focus changed on purpose replaces a Kotlin one', () {
    expect(
      mine.difference({for (final c in cases('figure_focus')) caseKey(c)}),
      isEmpty,
    );
  });

  for (final c in changed) {
    final input = c['in']! as Map<String, Object?>;
    test('${_name(input)} matches its changed case', () {
      expect(differences(_solved(input), c['out']).take(8), isEmpty);
    });
  }

  for (final c in cases('figure_focus')) {
    if (mine.contains(caseKey(c))) continue;
    final input = c['in']! as Map<String, Object?>;
    test('${_name(input)} matches Kotlin', () {
      expect(differences(_solved(input), c['out']).take(8), isEmpty);
    });
  }

  test(
    'every catalog exercise has one figure, and it and all 52 stretches light',
    () {
      expect(_exercises, unorderedEquals([for (final m in Catalog.all) m.id]));
      // Saved logs name them, so an exercise is never dropped.
      expect(_exercises.length, greaterThanOrEqualTo(166));
      expect(_exercises.where((id) => Worked.of(id) == null), isEmpty);
      expect(stretches.keys.toSet(), stretchFocus.keys.toSet());
      expect(stretches, hasLength(52));
    },
  );

  for (final body in Figure.bodies) {
    test('each muscle lights where it is on $body, the same on each side', () {
      withBody(body, () {
        for (final m in Muscle.values) {
          final lit = {
            for (final s in sides)
              s: [
                for (final (v, d) in Focus.muscles({
                  (m, s),
                }, const {}).depths.$1.indexed)
                  if (d > 0) v,
              ],
          };
          expect(lit[l]!.length, greaterThan(20), reason: '$m');
          expect(lit[r], hasLength(lit[l]!.length), reason: '$m');
          for (final MapEntry(key: s, value: on) in lit.entries) {
            for (final v in on) {
              final bone = Bone.values[Figure.lead[v]];
              expect(
                _where[m]!.expand((b) => [b, if (s == r) b.mirrored]),
                contains(bone),
                reason: '$m $s at $v',
              );
            }
          }
        }
      });
    });

    test('the stray thigh on the hands and lower back on the hips stay dark '
        'on $body', () {
      withBody(body, () {
        final map = _map();
        List<int> strays(Muscle m, bool Function(int) there) {
          final lit = Focus.muscles({(m, 1), (m, -1)}, const {});
          final (works, _) = lit.depths;
          final baked = [
            for (var v = 0; v < works.length; v++)
              if (there(v) && map.deep[v][m.index] > 0) v,
          ];
          for (final v in baked) {
            expect(Focus.share(works[v], -Skin.rim), 0, reason: '$m at $v');
          }
          return baked;
        }

        bool hand(int v) => Bone.values[Figure.lead[v]].name.startsWith('hand');
        expect([
          ...strays(Muscle.quads, hand),
          ...strays(Muscle.hamstrings, hand),
        ], isNotEmpty);
        expect(
          strays(Muscle.lowerBack, (v) => map.x[v].abs() > 0.105),
          isNotEmpty,
        );
      });
    });

    test('every exercise lights just the muscles it names on $body', () {
      withBody(body, () {
        final map = _map();
        final wrong = <String>[];
        for (final id in _exercises) {
          final named = const Builtins().targets(id)!;
          final side = Motions.of(id).side;
          final (works, helps) = Worked.of(id)!.depths;
          final seen = <Muscle>{};
          for (var v = 0; v < works.length; v++) {
            final hand = Bone.values[Figure.lead[v]].name.startsWith('hand');
            double deepest(List<Muscle> muscles) {
              var most = -Skin.rim;
              for (final m in muscles) {
                if (map.bare[v] || hand && m != Muscle.forearms) continue;
                if (m == Muscle.lowerBack && map.x[v].abs() > 0.1) continue;
                final other =
                    side != 0 &&
                    !Worked.midline.contains(m) &&
                    map.x[v] * side < Focus.soft * 0.00128;
                final d = map.deep[v][m.index];
                if (!other && d > most) most = d;
              }
              return most;
            }

            final a = deepest(named.primary), b = deepest(named.secondary);
            final got = Focus.share(works[v], helps[v]);
            final near =
                a.abs() < 1.2 ||
                b.abs() < 1.2 ||
                side != 0 && map.x[v].abs() < 1.2 * 0.00128;
            final want = a > 0 ? 1.0 : (b > 0 ? Focus.half : 0.0);
            if (!near && (got - want).abs() > 0.01) {
              wrong.add('$id $v: $got, not $want');
            }
            for (final m in Muscle.values) {
              if (got > 0.5 && map.deep[v][m.index] > Focus.soft) seen.add(m);
            }
          }
          for (final m in [...named.primary, ...named.secondary]) {
            if (!seen.contains(m)) wrong.add('$id does not light $m');
          }
        }
        expect(wrong.take(8), isEmpty);
      });
    });
  }
}
