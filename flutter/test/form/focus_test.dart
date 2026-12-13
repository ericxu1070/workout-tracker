import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/worked.dart';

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
      for (final s in f.spots)
        [_bone(s), s.at.x, s.at.y, s.at.z, s.reach, s.weight],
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

void main() {
  setUpAll(loadBodies);

  final changed = changedCases(
    'figure_focus_changed',
    (input) => withBody(
      input['body']! as String,
      () => _focus(Worked.of(input['id']! as String)),
    ),
  );
  final mine = {for (final c in changed) caseKey(c)};

  test('every focus changed on purpose replaces a Kotlin one', () {
    expect(
      mine.difference({
        for (final c in cases('figure_focus'))
          if ((c['in']! as Map<String, Object?>).containsKey('id')) caseKey(c),
      }),
      isEmpty,
    );
  });

  for (final c in changed) {
    test('${caseKey(c).replaceFirst(' ', ' worked on ')} matches its changed '
        'case', () {
      expect(
        differences(
          withBody(
            (c['in']! as Map<String, Object?>)['body']! as String,
            () => _focus(
              Worked.of((c['in']! as Map<String, Object?>)['id']! as String),
            ),
          ),
          c['out'],
        ).take(8),
        isEmpty,
      );
    });
  }

  for (final c in cases('figure_focus')) {
    final input = c['in']! as Map<String, Object?>;
    if (input.containsKey('id') && mine.contains(caseKey(c))) continue;
    final name = input.containsKey('id')
        ? '${input['id']} worked on ${input['body']}'
        : input.containsKey('stretch')
        ? 'the ${input['stretch']} stretch'
        : 'strength through a rep';
    test('$name matches Kotlin', () {
      final Object? got = input.containsKey('id')
          ? withBody(
              input['body']! as String,
              () => _focus(Worked.of(input['id']! as String)),
            )
          : input.containsKey('stretch')
          ? withBody(
              input['body']! as String,
              () => _focus(stretchFocus[input['stretch']! as String]),
            )
          : _strength(input);
      expect(differences(got, c['out']).take(8), isEmpty);
    });
  }
}
