import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/exercises_ahead.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/library.dart';
import 'package:repsilon/home/home_screen.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motion.dart' as form;
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/stills.dart';
import 'package:repsilon/ui/theme.dart';

import '../form_ui/figure_ready.dart';
import '../app/shell_test.dart' show weighed;
import '../history/fixtures.dart';
import '../looks.dart';
import '../onboarding/harness.dart' show launch;

const _moves = ['squat', 'bench'];

form.Motion _only(String id) => _moves.contains(id)
    ? (Motions.of(id)..solve())
    : throw StateError('$id is not solved in this test');

/// Runs [ExercisesAhead] over the made-up lifter's log in [palette], or
/// over each of [states] a frame apart, until it has done all it can, at
/// density 2, with only [_moves] able to be solved.
Future<void> ahead(
  WidgetTester tester,
  Palette palette, [
  List<AppState>? states,
]) async {
  surface(tester, 360, 800);
  for (final state in states ?? [recorder().state]) {
    await tester.pumpWidget(
      app(
        ExercisesAhead(
          state: state,
          female: false,
          birthYear: null,
          today: now.date,
          child: const SizedBox(),
        ),
        palette: palette,
      ),
    );
  }
  var done = false;
  ExercisesAhead.ready.whenComplete(() => done = true);
  for (var i = 0; i < 3000 && !done; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(done, isTrue);
}

File saved(Palette palette, String id) =>
    File('${ExercisesAhead.saved(Figure.shape, palette, 2).path}/$id.png');

ui.Image? kept(Palette palette, String id) =>
    Stills.kept(rowStill(id, palette, 2).$1);

void main() {
  solvedApart();
  final solving = Motions.solving;
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('figures');
    ExercisesAhead.root = dir;
    ExercisesAhead.on = true;
    Motions.solving = _only;
  });

  tearDown(() {
    ExercisesAhead.on = false;
    ExercisesAhead.prepared.value = null;
    Motions.solving = solving;
    dir.deleteSync(recursive: true);
  });

  testWidgets('it draws and saves each row figure it can, and a row then '
      'shows it with nothing more drawn', (tester) async {
    final p = darkLook;
    await ahead(tester, p);
    for (final id in _moves) {
      expect(kept(p, id), isNotNull);
      expect(saved(p, id).existsSync(), isTrue);
    }
    expect(kept(p, 'deadlift'), isNull);
    final was = Stills.drawn;
    await tester.pumpWidget(
      app(
        Column(
          children: [
            for (final id in _moves)
              SizedBox.square(dimension: thumb, child: FigureWell(id)),
          ],
        ),
        palette: p,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(Stills.drawn, was);
  });

  testWidgets('two writes close together leave the later one prepared, '
      'with no figure drawn again', (tester) async {
    final p = darkLook;
    await ahead(tester, p);
    final was = Stills.drawn;
    final [b, c] = [for (var i = 0; i < 2; i++) recorder().state];
    await ahead(tester, p, [b, c]);
    expect(identical(ExercisesAhead.prepared.value, c), isTrue);
    expect(Stills.drawn, was);
  });

  testWidgets('a figure saved last time is kept before its move is solved, '
      'and one that is a picture of nothing is drawn again and saved', (
    tester,
  ) async {
    final p = Palettes.of(false, darkTint);
    Future<List<int>> redPng(int lines) async {
      final rec = ui.PictureRecorder();
      final canvas = ui.Canvas(rec)
        ..drawPaint(ui.Paint()..color = const Color(0xFFFF0000));
      for (var i = 0; i < lines; i++) {
        canvas.drawRect(
          Rect.fromLTWH((i % 112).toDouble(), (i ~/ 112).toDouble(), 1, 1),
          ui.Paint()..color = Color(0xFF000000 | (i * 2654435761) & 0xFFFFFF),
        );
      }
      final image = rec.endRecording().toImageSync(112, 112);
      final data = await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.png),
      );
      return data!.buffer.asUint8List();
    }

    final png = await redPng(112 * 8);
    final blank = await redPng(0);
    for (final (id, bytes) in [('deadlift', png), ('squat', blank)]) {
      saved(p, id)
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
    }
    await ahead(tester, p);
    expect(Motions.ready('deadlift'), isNull);
    expect(kept(p, 'deadlift')!.width, 112);
    expect(saved(p, 'deadlift').readAsBytesSync(), png);
    expect(saved(p, 'squat').readAsBytesSync(), isNot(blank));
    final squat = (await tester.runAsync(
      () => kept(p, 'squat')!.toByteData(),
    ))!;
    expect(squat.getUint32(0), isNot(0xFF0000FF));
  });

  testWidgets('a saved figure that is corrupt or cut short is passed over '
      'and drawn again', (tester) async {
    final p = Palettes.of(true, Tint.pine);
    await ahead(tester, darkLook);
    final whole = saved(darkLook, 'bench').readAsBytesSync();
    saved(p, 'bench')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3, 4]);
    saved(p, 'squat').writeAsBytesSync(whole.sublist(0, whole.length ~/ 2));
    await ahead(tester, p);
    for (final id in _moves) {
      expect(kept(p, id), isNotNull);
      final bytes = saved(p, id).readAsBytesSync();
      expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(bytes.length, greaterThan(whole.length ~/ 2));
    }
  });

  testWidgets('only the four sets of figures used most recently stay on '
      'disk', (tester) async {
    final old = DateTime(2020);
    for (var i = 0; i < 5; i++) {
      File('${dir.path}/old-$i/used')
        ..createSync(recursive: true)
        ..setLastModifiedSync(old.add(Duration(days: i)));
    }
    final p = Palettes.of(false, Tint.pine);
    await ahead(tester, p);
    expect(
      {for (final d in dir.listSync()) d.path.split('/').last},
      {
        'old-4',
        'old-3',
        'old-2',
        ExercisesAhead.saved(Figure.shape, p, 2).path.split('/').last,
      },
    );
  });

  group('the tab', () {
    tearDown(() {
      ExercisesAhead.prepared.value = null;
      ExercisesAhead.hurry = false;
    });

    testWidgets('hidden, it keeps the state last prepared, so a write '
        'rebuilds nothing but a change of day or profile rebuilds it on that '
        'state; shown over an older state it hurries the steps '
        'and swaps in the new one once ready; shown, it follows the log', (
      tester,
    ) async {
      final [a, b, c] = [for (var i = 0; i < 3; i++) recorder().state];
      final built = <AppState>[];
      Widget tab(bool shown, AppState state, [Object? inputs]) => ExercisesTab(
        shown: shown,
        state: state,
        inputs: inputs,
        build: (s) {
          built.add(s);
          return const SizedBox();
        },
      );
      ExercisesAhead.prepared.value = a;
      await tester.pumpWidget(tab(false, b));
      await tester.pumpWidget(tab(false, c));
      expect(built, [a]);
      await tester.pumpWidget(tab(false, c, 'next day'));
      expect(built, [a, a]);
      ExercisesAhead.prepared.value = c;
      await tester.pump();
      expect(built, [a, a, c]);
      await tester.pumpWidget(tab(true, b, 'next day'));
      expect(built, [a, a, c]);
      expect(ExercisesAhead.hurry, isTrue);
      ExercisesAhead.prepared.value = b;
      await tester.pump();
      expect(built, [a, a, c, b]);
      expect(ExercisesAhead.hurry, isFalse);
      await tester.pumpWidget(tab(true, a, 'next day'));
      expect(built, [a, a, c, b, a]);
    });

    testWidgets('quiet waits while a finger is down and while anything '
        'animates', (tester) async {
      await tester.pumpWidget(
        ExercisesAhead(
          state: recorder().state,
          female: false,
          birthYear: null,
          today: now.date,
          child: const SizedBox(),
        ),
      );
      Future<bool> waits(Future<void> Function() end) async {
        var done = false;
        ExercisesAhead.quiet().then((_) => done = true);
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        final waited = !done;
        await end();
        for (var i = 0; i < 5 && !done; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(done, isTrue);
        return waited;
      }

      final finger = await tester.startGesture(const Offset(10, 10));
      expect(await waits(finger.cancel), isTrue);
      final spin = AnimationController(
        vsync: tester,
        duration: const Duration(seconds: 1),
      )..repeat();
      expect(await waits(() async => spin.stop()), isTrue);
      spin.dispose();
      expect(await waits(() async {}), isFalse);
    });

    testWidgets('once its steps are done the shell builds it hidden, paints '
        'it once nearly clear under Home, and shows it on its first frame, '
        'each only while no finger is down', (tester) async {
      await launch(tester, weighed());
      Finder screen({bool offstage = false}) =>
          find.byType(ExercisesScreen, skipOffstage: !offstage);
      Future<void> wait() async {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
      }

      expect(screen(offstage: true), findsNothing);
      final home =
          tester.getTopLeft(find.byType(HomeScreen)) + const Offset(24, 120);
      var finger = await tester.startGesture(home);
      ExercisesAhead.prepared.value = tester
          .widget<HomeScreen>(find.byType(HomeScreen))
          .state;
      await wait();
      expect(screen(offstage: true), findsNothing);
      await finger.cancel();
      for (
        var i = 0;
        i < 10 && screen(offstage: true).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(screen(offstage: true), findsOneWidget);
      expect(screen(), findsNothing);
      finger = await tester.startGesture(home);
      await wait();
      expect(screen(), findsNothing);
      await finger.cancel();
      for (var i = 0; i < 10 && screen().evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      final clear = tester.widget<Opacity>(
        find.ancestor(of: screen(), matching: find.byType(Opacity)).first,
      );
      expect(clear.opacity, 1 / 255);
      expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
      await tester.pump();
      expect(screen(), findsNothing);
      await tester.tap(find.text('Exercises').last, warnIfMissed: false);
      await tester.pump();
      expect(screen().hitTestable(), findsOneWidget);
    });
  });
}
