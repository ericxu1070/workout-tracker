import 'package:flutter/widgets.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/rig.dart' show f32;
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/ui/theme.dart' hide f32;

import '../form/cases.dart' show loadBodies;

/// The four moves the PR shows beside the Kotlin app's own render of the
/// same pose: a squat, a press, a hold and a stretch, each at two points of
/// its rep.
final moves = <(String, Focus? Function(), List<double>)>[
  ('squat', () => Worked.of('squat'), [0.41, 1.0]),
  ('bench', () => Worked.of('bench'), [0.0, 1.0]),
  ('plank', () => Worked.of('plank'), [0.0, 1.0]),
  (
    'hamstrings_standing_fold',
    () => stretchFocus['hamstrings_standing_fold'],
    [0.41, 1.0],
  ),
];

final looks = [
  ('dark-blue', Palettes.of(true, Tint.blue)),
  ('light-graphite', Palettes.of(false, Tint.graphite)),
];

Widget figure(Palette p, String id, Focus? Function() focus, double d) =>
    WidgetsApp(
      color: p.bg,
      debugShowCheckedModeBanner: false,
      builder: (context, _) => RepsilonTheme(
        palette: p,
        child: ColoredBox(
          color: p.bg,
          child: ColoredBox(
            color: p.fill,
            child: FormView(id, focus: focus, still: d),
          ),
        ),
      ),
    );

void main() {
  setUpAll(loadBodies);

  for (final (look, palette) in looks) {
    for (final (id, focus, times) in moves) {
      for (final d in times) {
        testWidgets('$id at $d in $look', (tester) async {
          tester.view
            ..devicePixelRatio = 2
            ..physicalSize = const Size(480, 480);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(figure(palette, id, focus, f32(d)));
          await expectLater(
            find.byType(FormView),
            matchesGoldenFile('goldens/$id-$d-$look.png'),
          );
        });
      }
    }
  }
}
