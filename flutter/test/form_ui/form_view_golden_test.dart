import 'package:flutter/widgets.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/log/kotlin.dart' show toFloat;
import 'package:repsilon/form/worked.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/ui/theme.dart';

import 'figure_ready.dart';
import '../workout/harness.dart' show AndroidTextScaler;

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
  setUpAll(
    () => solvedHere(['squat', 'bench', 'plank', 'hamstrings_standing_fold']),
  );

  for (final (look, palette) in looks) {
    for (final (id, focus, times) in moves) {
      for (final d in times) {
        testWidgets('$id at $d in $look', (tester) async {
          tester.view
            ..devicePixelRatio = 2
            ..physicalSize = const Size(480, 480);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(figure(palette, id, focus, toFloat(d)));
          await expectLater(
            find.byType(FormView),
            matchesGoldenFile('goldens/$id-$d-$look.png'),
          );
        });
      }
    }
  }

  for (final (look, palette) in looks) {
    for (final (size, width, scale) in [
      ('360', 360.0, 1.0),
      ('320-200', 320.0, 2.0),
    ]) {
      testWidgets('Show form opened, $look at $size', (tester) async {
        tester.view
          ..devicePixelRatio = 2
          ..physicalSize = Size(width * 2, (scale == 1 ? 340 : 400) * 2);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          WidgetsApp(
            color: palette.bg,
            debugShowCheckedModeBanner: false,
            builder: (context, _) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: AndroidTextScaler(scale),
              ),
              child: RepsilonTheme(
                palette: palette,
                child: ColoredBox(
                  color: palette.bg,
                  child: const Padding(
                    padding: EdgeInsets.all(16),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: FormToggle('squat'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Show form'));
        await tester.pump();
        await expectLater(
          find.byType(FormToggle),
          matchesGoldenFile('goldens/form-toggle-open-$look-$size.png'),
        );
      });
    }
  }
}
