import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart' hide Focus;
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/form/figure.dart';
import 'package:repsilon/form/focus.dart';
import 'package:repsilon/form/motions.dart';
import 'package:repsilon/form_ui/form_view.dart';
import 'package:repsilon/form_ui/scene.dart';
import 'package:repsilon/ui/theme.dart';

import '../looks.dart';
import 'figure_ready.dart';

Widget host(Widget child, {bool still = false}) => WidgetsApp(
  color: const Color(0xFF000000),
  debugShowCheckedModeBanner: false,
  builder: (context, _) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: still),
    child: RepsilonTheme(palette: darkLook, child: child),
  ),
);

Future<Uint8List> pixels(
  WidgetTester tester,
  bool keep, {
  String id = 'squat',
  Focus? Function()? focus,
}) async {
  await tester.pumpWidget(
    host(
      ColoredBox(
        color: darkLook.bg,
        child: FormView(
          id,
          key: UniqueKey(),
          still: 1,
          keep: keep,
          focus: focus,
        ),
      ),
    ),
  );
  if (Motions.apart) await figureReady(tester, id);
  return shot(tester);
}

Future<Uint8List> shot(WidgetTester tester) async => (await tester.runAsync(
  () async {
    final image = await captureImage(find.byType(WidgetsApp).evaluate().single);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!.buffer.asUint8List();
  },
))!;

/// The share of [a]'s pixels that differ from [b]'s by more than 8 in 255.
double off(Uint8List a, Uint8List b) {
  expect(a.length, b.length);
  var off = 0;
  for (var i = 0; i < a.length; i += 4) {
    if ([for (var c = 0; c < 4; c++) (a[i + c] - b[i + c]).abs()]
        .any((d) => d > 8)) {
      off++;
    }
  }
  return off / (a.length / 4);
}

void main() {
  testWidgets('a kept still draws as the live one does', (tester) async {
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(224, 224);
    addTearDown(tester.view.reset);
    final live = await pixels(tester, false);
    final kept = await pixels(tester, true);
    expect(off(kept, live), lessThan(0.001));
  });

  testWidgets('a kept still lights once its focus is weighed in the '
      'background, as one weighed here does', (tester) async {
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(224, 224);
    addTearDown(tester.view.reset);
    final pigeon = stretchFocus['hips_pigeon']!;
    Focus fresh() => Focus(pigeon.reach, pigeon.spots);
    final here = await pixels(tester, false, id: 'hips_pigeon', focus: fresh);
    Motions.apart = true;
    addTearDown(() => Motions.apart = false);
    final focus = fresh();
    final plain = await pixels(
      tester,
      true,
      id: 'hips_pigeon',
      focus: () => focus,
    );
    await tester.runAsync(() => focus.weigh(Figure.shape));
    await tester.pump();
    await tester.pump();
    final lit = await shot(tester);
    expect(off(plain, here), greaterThan(0.002));
    expect(off(lit, here), lessThan(0.001));
  });

  testWidgets('a kept still built before its body is read lights once it is, '
      'and so does every later view of its focus', (tester) async {
    final was = Figure.shape;
    Figure.shape = 'female-normal';
    Motions.apart = true;
    final messenger = tester.binding.defaultBinaryMessenger;
    final read = Completer<void>();
    messenger.setMockMessageHandler('flutter/assets', (asked) async {
      await read.future;
      final name = utf8.decode(Uint8List.sublistView(asked!));
      return ByteData.sublistView(File(name).readAsBytesSync());
    });
    addTearDown(() {
      messenger.setMockMessageHandler('flutter/assets', null);
      Figure.shape = was;
      Motions.apart = false;
    });
    final focus = Focus(0.3, stretchFocus['hips_pigeon']!.spots);
    await tester.pumpWidget(
      host(FormView('jump_squat', still: 1, keep: true, focus: () => focus)),
    );
    read.complete();
    await figureReady(tester, 'jump_squat');
    await tester.runAsync(() => focus.weigh(Figure.shape));
    expect(focus.weighed(Figure.shape), isTrue);
  });

  testWidgets('a vertical drag on the figure tilts it and leaves the list '
      'where it was', (tester) async {
    final orbit = Orbit();
    final list = ScrollController();
    addTearDown(list.dispose);
    await tester.pumpWidget(
      host(
        ListView(
          controller: list,
          children: [
            SizedBox(height: 300, child: FormView('squat', orbit: orbit)),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    await tester.drag(find.byType(FormView), const Offset(0, 60));
    await tester.pump();
    expect(orbit.pitch, greaterThan(defaultPitch + 20));
    expect(list.offset, 0);
    expect(orbit.held, isFalse);
    await tester.pump(const Duration(milliseconds: 400));
  });

  for (final mirror in [false, true]) {
    testWidgets('a drag right turns the ${mirror ? 'mirrored ' : ''}figure '
        'under the finger, and a double tap sets it back', (tester) async {
      final orbit = Orbit();
      await tester.pumpWidget(
        host(FormView('squat', orbit: orbit, mirror: mirror), still: true),
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.drag(find.byType(FormView), const Offset(50, 0));
      await tester.pump();
      expect(
        orbit.yaw,
        mirror ? greaterThan(defaultYaw) : lessThan(defaultYaw),
      );

      final at = tester.getCenter(find.byType(FormView));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 400));
      expect((orbit.yaw, orbit.pitch), (defaultYaw, defaultPitch));
    });
  }

  testWidgets('Remove animations on and off again stops the figure and '
      'plays it again', (tester) async {
    final orbit = Orbit();
    for (final still in [false, true, false, true, false]) {
      await tester.pumpWidget(
        host(FormView('squat', orbit: orbit), still: still),
      );
      final yaw = orbit.yaw;
      await tester.pump(const Duration(milliseconds: 500));
      expect(orbit.yaw == yaw, still);
    }
  });

  testWidgets('a playing figure circles while no finger holds it', (
    tester,
  ) async {
    final orbit = Orbit();
    await tester.pumpWidget(host(FormView('squat', orbit: orbit)));
    await tester.pump(const Duration(seconds: 1));
    expect(orbit.yaw, closeTo(defaultYaw + 12, 1e-9));
  });
}
