import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/exercises/exercises_ahead.dart';
import 'package:repsilon/exercises/exercises_screen.dart';
import 'package:repsilon/exercises/library.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/stills.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/ui/theme.dart';

import '../form_ui/figure_ready.dart';

final _state = AppState.fold(const []);
final _palette = Palettes.of(true, Tint.iris);
final _moves = listedMoves(_state);

/// A picture [side] pixels wide and high of many lines, or of nothing.
Future<List<int>> _png(int side, {bool clear = false}) async {
  final image = Stills.draw(side, side, (c) {
    for (var i = 0; !clear && i < side * side; i++) {
      c.drawRect(
        Rect.fromLTWH((i % side).toDouble(), (i ~/ side).toDouble(), 1, 1),
        Paint()..color = Color(0xFF000000 + i * 7919 % 0xFFFFFF),
      );
    }
  });
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

/// Drops every picture kept in memory, as a new start of the app does.
void _forget() {
  for (var i = 0; i < 300; i++) {
    Stills.put((#blank, i), Stills.draw(1, 1, (_) {}));
  }
}

/// Starts the app's work ahead, does [meanwhile], and returns how many
/// figures it drew.
Future<int> _start(
  WidgetTester tester, [
  Future<void> Function()? meanwhile,
]) async {
  await tester.pumpWidget(const SizedBox());
  _forget();
  final before = Stills.drawn;
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(devicePixelRatio: 2),
      child: RepsilonTheme(
        palette: _palette,
        child: ExercisesAhead(
          state: _state,
          female: false,
          birthYear: null,
          today: Day(2030, 3, 14),
          child: const SizedBox(),
        ),
      ),
    ),
  );
  await meanwhile?.call();
  await ExercisesAhead.ready;
  return Stills.drawn - before;
}

void main() {
  solvedApart();

  testWidgets(
    'a start draws only the exercise pictures this install has not '
    'saved whole',
    (tester) => tester.runAsync(() async {
      final root = Directory.systemTemp.createTempSync('figures');
      addTearDown(() => root.deleteSync(recursive: true));
      ExercisesAhead.root = root;
      ExercisesAhead.on = true;
      addTearDown(() => ExercisesAhead.on = false);
      Directory saved(String install) {
        ExercisesAhead.install = install;
        return ExercisesAhead.saved(Figure.shape, _palette, 2)
          ..createSync(recursive: true);
      }

      final (_, w, _, _) = rowStill(_moves.first, _palette, 2);
      final (whole, small) = (await _png(w), await _png(w - 1));
      final nothing = await _png(w, clear: true);
      File at(Directory dir, String id) => File('${dir.path}/$id.png');
      final old = saved('1');
      for (final id in _moves) {
        at(old, id).writeAsBytesSync(whole);
      }

      expect(await _start(tester), 1);
      expect(_moves.where((id) => Motions.ready(id) != null), [_moves.first]);
      expect(
        _moves.where((id) => Stills.kept(rowStill(id, _palette, 2).$1) == null),
        isEmpty,
      );

      final [gone, junk, cut, wrong, clear, ...] = _moves;
      at(old, gone).deleteSync();
      at(old, junk).writeAsStringSync('no picture');
      at(old, cut).writeAsBytesSync(whole.sublist(0, whole.length ~/ 2));
      at(old, wrong).writeAsBytesSync(small);
      at(old, clear).writeAsBytesSync(nothing);
      expect(await _start(tester), 5);
      expect(at(old, clear).lengthSync(), greaterThan(nothing.length * 10));
      expect(_moves.where((id) => Motions.ready(id) != null).toSet(), {
        gone,
        junk,
        cut,
        wrong,
        clear,
      });
      expect(await _start(tester), 1);

      at(old, _moves[5]).deleteSync();
      void leave(List<AppLifecycleState> states) =>
          states.forEach(tester.binding.handleAppLifecycleStateChanged);
      final drawn = await _start(tester, () async {
        leave([AppLifecycleState.inactive, AppLifecycleState.hidden]);
        final before = Stills.drawn;
        await Future<void>.delayed(const Duration(milliseconds: 500));
        expect(Stills.drawn, before);
        leave([AppLifecycleState.inactive, AppLifecycleState.resumed]);
        await tester.pump();
      });
      expect(drawn, 1);
      expect(at(old, _moves[5]).existsSync(), isTrue);

      final next = saved('2');
      for (final id in _moves.skip(3)) {
        at(next, id).writeAsBytesSync(whole);
      }
      expect(await _start(tester), 3);
      expect(
        next.listSync().where((f) => f.path.endsWith('.png')),
        hasLength(_moves.length),
      );
    }),
  );
}
