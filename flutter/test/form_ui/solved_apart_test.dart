import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/lifts.dart';
import 'package:repsilon/form/motion.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/scene.dart';
import 'package:repsilon/ui/theme.dart' show Palettes;

import '../form/cases.dart';

Motion broken(String id) => throw StateError('$id breaks');

Future<Uint8List> drawn(Motion motion) async {
  final rec = ui.PictureRecorder();
  Scene().draw(
    ui.Canvas(rec),
    480,
    480,
    motion,
    0.6,
    0.0,
    35,
    15,
    Tones(Palettes.darkBlue),
    Worked.of('bench'),
    3.0,
  );
  final image = await rec.endRecording().toImage(480, 480);
  final bytes = await image.toByteData();
  image.dispose();
  return bytes!.buffer.asUint8List();
}

void main() {
  setUpAll(loadBodies);

  for (final (file, id) in [
    ('figure_bodyweight', 'side_plank'),
    ('figure_bodyweight', 'wall_sit'),
    ('figure_stretches', 'spine_sun_salutation_a'),
    ('figure_lifts', 'bench'),
  ]) {
    test('$id solved in a background isolate matches Kotlin', () async {
      final want = cases(file).firstWhere((c) {
        final input = c['in']! as Map<String, Object?>;
        return input['id'] == id && input['body'] == 'male';
      })['out'];
      expect(Motions.ready(id), isNull);
      final m = await Motions.solved(id);
      expect(m.solved, isTrue);
      expect(Motions.ready(id), same(m));
      expect(differences(motion(m), want).take(8), isEmpty);
    });
  }

  test('a bench press solved in the background draws as one solved here, '
      'pixel for pixel', () async {
    final apart = await Motions.solved('bench');
    final here = lifts['bench']!()..solve();
    expect(await drawn(apart), await drawn(here));
  });

  test('moves asked in one frame are solved in the order asked, and those '
      'asked in a later frame first', () async {
    final done = <String>[];
    Future<void> ask(String id) => Motions.solved(id).then((_) => done.add(id));
    final first = [
      for (final id in ['squat', 'deadlift', 'ohp']) ask(id),
    ];
    await Future<void>.delayed(Duration.zero);
    final later = [
      for (final id in ['push_up', 'lat_pulldown']) ask(id),
    ];
    await Future.wait([...first, ...later]);
    expect(done, ['squat', 'push_up', 'lat_pulldown', 'deadlift', 'ohp']);
  });

  test('a move that throws in its isolate fails its future, and is solved '
      'when asked again', () async {
    final was = Motions.solving;
    Motions.solving = broken;
    addTearDown(() => Motions.solving = was);
    await expectLater(Motions.solved('dips'), throwsA(isA<StateError>()));
    Motions.solving = was;
    expect((await Motions.solved('dips')).solved, isTrue);
  });

  test('a focus weighed in the background matches one weighed here', () async {
    final f = stretchFocus['hips_pigeon']!;
    await f.weigh(Figure.shape);
    expect(f.weighed(Figure.shape), isTrue);
    final here = Focus(f.reach, f.spots, worked: f.worked, held: f.held);
    expect(f.figure, here.figure);
  });
}
