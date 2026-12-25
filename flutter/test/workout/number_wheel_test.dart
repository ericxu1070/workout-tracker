import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:repsilon/workout/flow.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/ui/theme.dart';

import 'harness.dart';

final pop = find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Popout');
Finder get card =>
    find.descendant(of: pop, matching: find.byType(PhysicalShape));
String val(WidgetTester t, String l) => t.widget<NumberField>(field(l)).value;
Future<void> rest(WidgetTester t) async {
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<List<int>> px(WidgetTester t, Rect r) async {
  final v = RendererBinding.instance.renderViews.first;
  final layer = v.debugLayer! as OffsetLayer;
  final k = t.view.devicePixelRatio;
  return (await t.runAsync(() async {
    final im = await layer.toImage(
      Rect.fromLTRB(r.left * k, r.top * k, r.right * k, r.bottom * k),
    );
    return (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
        .asUint8List()
        .toList();
  }))!;
}

int off(List<int> a, List<int> b) {
  expect(a.length, b.length);
  var n = 0;
  for (var i = 0; i < a.length; i++) {
    if ((a[i] - b[i]).abs() > 24) n++;
  }
  return n;
}

void main() {
  Future<(Host, String)> start(
    WidgetTester t, {
    bool logged = false,
    double w = 390,
    double s = 1,
    bool still = false,
    bool hint = false,
  }) async {
    final h = gzclp();
    h.prefs.wheelHinted = !hint;
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.state.sessionExercises().first;
    if (logged) {
      h.seed(
        Commands.logSet(
          h.state,
          ex,
          1,
          ex.scheme.reps,
          190,
          h.clock,
          h.restTargets,
        ),
      );
    }
    await open(t, h, width: w, scale: s);
    return (h, ex.name);
  }

  for (final still in [false, true]) {
    testWidgets('the hint, still: $still', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: still);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final (h, n) = await start(t, hint: true);
      final l = 'Next, $n set 1 weight';
      final k = h.batches.length;
      expect(h.prefs.wheelHinted, isFalse);
      await t.pump(const Duration(milliseconds: 800));
      await t.pump();

      expect(card, findsOneWidget);
      expect(h.prefs.wheelHinted, isTrue);
      expect(t.getCenter(card).dy, closeTo(t.getCenter(field(l)).dy, 1));
      await t.pump(const Duration(milliseconds: 1000));
      expect(val(t, l), '');
      await rest(t);
      expect(card, findsNothing);
      expect(val(t, l), '');
      expect(h.batches.length, k);
      await rest(t);
      expect(card, findsNothing, reason: 'once');
      await close(t);
    });
  }

  testWidgets('no hint while another field is typed in, one after', (t) async {
    final (h, n) = await start(t, hint: true);
    await t.tap(field('$n set 1 reps'));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    await t.pump();
    expect(card, findsNothing);
    expect(h.prefs.wheelHinted, isFalse);
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(card, findsOneWidget);
    await rest(t);
    await close(t);
  });

  testWidgets('a touch in mid-roll of the hint goes back to its number', (
    t,
  ) async {
    final (h, n) = await start(t, hint: true);
    final l = 'Next, $n set 1 weight';
    await t.pump(const Duration(milliseconds: 800));
    await t.pump();
    await t.pump(const Duration(milliseconds: 1000));
    expect(card, findsOneWidget);
    double y() =>
        t
            .getCenter(
              find.descendant(
                of: card,
                matching: find.text('190', findRichText: true),
              ),
            )
            .dy -
        t.getCenter(field(l)).dy;
    final from = y();
    final g = await t.startGesture(t.getCenter(field(l)));
    final path = <double>[];
    await t.pump();
    while (card.evaluate().isNotEmpty) {
      path.add(y());
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(from.abs(), greaterThan(20));
    expect(path.last.abs(), lessThan(1));
    expect(val(t, l), '');
    await g.up();
    await rest(t);
    await close(t);
  });

  testWidgets('a touch stops the hint, and one drag before it spends it', (
    t,
  ) async {
    var (h, n) = await start(t, hint: true);
    var l = '$n set 1 weight';
    await t.pump(const Duration(milliseconds: 800));
    await t.pump(const Duration(milliseconds: 300));
    expect(card, findsOneWidget);
    await t.tapAt(const Offset(200, 20));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
    expect(card, findsNothing);
    expect(val(t, l), '');
    await close(t);
    (h, n) = await start(t, hint: true);
    await turn(t, '$n set 1 reps', 1);
    expect(card, findsNothing);
    await turn(t, l, 1);
    expect(h.prefs.wheelHinted, isTrue);
    await close(t);
  });

  for (final still in [false, true]) {
    testWidgets(
      'one touch: the box is the wheel, in place, nothing else moves, still: $still',
      (t) async {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(disableAnimations: still);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final (h, n) = await start(t);
        final l = '$n set 1 weight';
        final box = t.getRect(field(l));
        expect(box.height, 44);
        expect(pop, findsNothing);
        final rows = [
          for (var i = 1; i < 4; i++)
            t.getTopLeft(find.bySemanticsLabel('Log $n set $i')),
        ];
        final g = await t.startGesture(box.center);
        await g.moveBy(const Offset(0, -9));
        await t.pump();
        final sizes = [t.getSize(card).height];
        for (var i = 0; i < 13; i++) {
          await t.pump(const Duration(milliseconds: 16));
          sizes.add(t.getSize(card).height);
        }
        if (!still) {
          expect(sizes.first, 44);
        } else {
          expect(sizes.first, sizes.last);
        }
        final r = t.getRect(card);
        expect((r.center - box.center).distance, lessThan(.01));
        for (var i = 0; i < 40; i++) {
          await g.moveBy(Offset(i.isEven ? 3 : -1, -5));
          await t.pump(const Duration(milliseconds: 16));
          expect(t.getRect(card), r);
          expect(val(t, l), '');
        }
        expect(t.getRect(field(l)), box);
        expect([
          for (var i = 1; i < 4; i++)
            t.getTopLeft(find.bySemanticsLabel('Log $n set $i')),
        ], rows);
        await t.pump(const Duration(milliseconds: 200));
        await g.up();
        await t.pump();
        var last = 1e9;
        for (var i = 0; i < 70 && card.evaluate().isNotEmpty; i++) {
          final c = t.getRect(card);
          expect((c.center - box.center).distance, lessThan(.01));
          expect(c.height, lessThanOrEqualTo(last));
          last = c.height;
          await t.pump(const Duration(milliseconds: 16));
        }
        expect(card, findsNothing);
        expect(val(t, l), '230');
        await rest(t);
        await tapWrite(t, 'Log $n set 1');
        expect(h.batches.last.join(), contains('"weight":230'));
        expect(h.batches.last.join(), isNot(contains('rpe')));
        await close(t);
      },
    );
  }

  for (final dark in [true, false]) {
    for (final s in [1.0, 2.0]) {
      testWidgets(
        'the first and last frame are the box to the pixel, dark $dark x$s',
        (t) async {
          t.view
            ..devicePixelRatio = 3
            ..physicalSize = const Size(390 * 3, 844 * 3);
          addTearDown(t.view.reset);
          for (final (v, mark, live, range, ph) in [
            (
              '190',
              null,
              true,
              const WheelRange(0, 1500, step: 5, start: 190),
              '190',
            ),
            (
              '',
              null,
              true,
              const WheelRange(0, 1500, step: 5, start: 190),
              '190',
            ),
            ('8', 'L', true, const WheelRange(0, 99, start: 8), '8'),
            ('', null, true, const WheelRange(6, 10, step: .5, near: 8), ''),
            ('', null, false, const WheelRange(6, 10, step: .5, near: 8), ''),
            ('', null, true, const WheelRange(0, 99, start: 5), '5+'),
          ]) {
            var value = v;
            final h = gzclp();
            await t.pumpWidget(
              page(
                h,
                (c) => StatefulBuilder(
                  builder: (c, set) => ColoredBox(
                    color: RepsilonTheme.of(c).bg,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 60,
                          top: 300,
                          child: NumberField(
                            value,
                            (x) => set(() => value = x),
                            label: 'X',
                            placeholder: ph,
                            mark: mark,
                            live: live,
                            width: 88,
                            wheel: range,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                width: 390,
                scale: s,
                palette: Palettes.of(dark, Tint.iris),
              ),
            );
            await t.pump();
            final box = t.getRect(field('X'));
            final area = box.inflate(20);
            final a = await px(t, area);
            final g = await t.startGesture(box.center);
            if (!live) {
              await t.pump(const Duration(milliseconds: 250));
            } else {
              await g.moveBy(const Offset(0, -9));
            }
            await t.pump();
            expect(card, findsOneWidget);
            final first = off(a, await px(t, area));
            await t.pump(const Duration(milliseconds: 300));
            await g.moveBy(const Offset(0, -50));
            await t.pump(const Duration(milliseconds: 300));
            await g.up();
            await t.pump();
            var before = <int>[];
            for (var i = 0; i < 400 && card.evaluate().isNotEmpty; i++) {
              before = await px(t, area);
              await t.pump(const Duration(milliseconds: 4));
            }
            final last = off(before, await px(t, area));

            expect(first, lessThan(a.length * .002));
            expect(last, lessThan(a.length * .01));
            await t.pumpWidget(const SizedBox());
          }
        },
      );
    }
  }

  testWidgets(
    'a second finger does not make the number jump',
    (t) async {
      final (h, n) = await start(t);
      final l = '$n set 1 weight';
      final c = t.getCenter(field(l));
      {
        final a = await t.startGesture(c, pointer: 7);
        await a.moveBy(const Offset(0, -9));
        await t.pump();
        await a.moveBy(const Offset(0, -48));
        await t.pump(const Duration(milliseconds: 300));
        final b = await t.startGesture(c + const Offset(0, 15), pointer: 8);
        await t.pump();
        await b.moveBy(const Offset(0, 1));
        await a.moveBy(const Offset(0, -1));
        await t.pump();
        await b.up();
        await t.pump();
        await a.moveBy(const Offset(0, -1));
        await t.pump(const Duration(milliseconds: 300));
        await a.up();
        await rest(t);
        expect(val(t, l), '200');
      }
      await close(t);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'a saved set: a swipe scrolls, a hold turns and saves once, a tap types',
    (t) async {
      final (h, n) = await start(t, logged: true);
      final l = '$n set 1 weight';
      final k = h.batches.length;
      await t.ensureVisible(field(l));
      await t.pump();
      final y = t.getTopLeft(field(l)).dy;
      await t.drag(field(l), const Offset(0, -80));
      await t.pump();
      await rest(t);
      expect(t.getTopLeft(field(l)).dy, isNot(y));
      expect(h.batches.length, k);
      expect(pop, findsNothing);
      await turn(t, l, -2, hold: true);
      await rest(t);
      expect(h.batches.length, k + 1);
      expect(h.batches.last.join(), contains('"weight":180'));
      // held and let go without moving
      final g = await t.startGesture(t.getCenter(field(l)));
      await t.pump(const Duration(milliseconds: 900));
      expect(card, findsOneWidget);
      await g.up(timeStamp: const Duration(milliseconds: 900));
      await rest(t);
      expect(h.batches.length, k + 1);
      expect(t.testTextInput.isVisible, isFalse);
      await t.tap(field(l));
      await t.pump();
      await t.pump();
      expect(t.testTextInput.isVisible, isTrue);
      await close(t);
    },
  );

  testWidgets(
    'a flick glides, a second catches it, Log mid-glide writes what shows',
    (t) async {
      final (h, n) = await start(t);
      final l = '$n set 1 weight';
      await t.ensureVisible(field(l));
      await t.pump();
      await t.fling(field(l), const Offset(0, -60), 1200);
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      expect(card, findsOneWidget);
      expect(val(t, l), '', reason: 'not until it lands');
      final g = await t.startGesture(t.getCenter(field(l)));
      await t.pump(const Duration(milliseconds: 100));
      expect(card, findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(card, findsOneWidget, reason: 'caught');
      expect(val(t, l), '');
      await g.up();
      await rest(t);
      expect(card, findsNothing);
      expect(t.testTextInput.isVisible, isFalse, reason: 'a catch is no tap');
      final a = int.parse(val(t, l)), b = a;
      expect(a, greaterThan(195));
      await t.fling(field(l), const Offset(0, -60), 1200);
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 410)),
      );
      await t.tap(find.bySemanticsLabel('Log $n set 1'));
      await t.pump();
      await rest(t);
      final c = val(t, l);
      expect(int.parse(c), greaterThan(b));
      expect(h.batches.last.join(), contains('"weight":$c'));
      await close(t);
    },
  );

  testWidgets('the app leaving mid-turn saves what shows; nothing after', (
    t,
  ) async {
    final (h, n) = await start(t, logged: true);
    final l = '$n set 1 weight';
    final k = h.batches.length;
    await t.ensureVisible(field(l));
    await t.pump();
    final g = await t.startGesture(t.getCenter(field(l)));
    await t.pump(const Duration(milliseconds: 250));
    await g.moveBy(const Offset(0, -26));
    await t.pump();
    expect(val(t, l), '190');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(h.batches.length, k + 1);
    await g.moveBy(const Offset(0, -60));
    await g.up();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await rest(t);
    expect(h.batches.length, k + 1);
    expect(val(t, l), '195');
    await close(t);
  });

  testWidgets('RPE: a dash, turned on and off', (t) async {
    final (h, n) = await start(t);
    final e = '$n set 1 RPE';
    expect(
      find.descendant(
        of: field(e),
        matching: find.text('–', findRichText: true),
      ),
      findsOneWidget,
    );
    await turn(t, e, 1);
    expect(val(t, e), '8');
    await turn(t, e, -1);
    expect(val(t, e), '');
    await turn(t, e, 2);
    expect(val(t, e), '8.5');
    await tapWrite(t, 'Log $n set 1');
    expect(h.batches.last.join(), contains('"rpe":8.5'));
    await close(t);
  });

  testWidgets('screen reader and keys', (t) async {
    final sem = t.ensureSemantics();
    final (h, n) = await start(t);
    final l = '$n set 1 weight';
    final node = find.semantics.byLabel(l);
    t.semantics.increase(node);
    await t.pump();
    expect(val(t, l), '195');
    t.semantics.decrease(node);
    await t.pump();
    expect(val(t, l), '190');
    t.semantics.tap(node);
    await t.pump();
    await t.pump();
    expect(t.testTextInput.isVisible, isTrue);
    sem.dispose();
    await close(t);
  });

  testWidgets(
    'from any place it stays on the box and on screen, only shorter',
    (t) async {
      final h = gzclp();
      for (final (w, hgt) in [
        (320.0, 640.0),
        (360.0, 780.0),
        (440.0, 950.0),
        (780.0, 360.0),
      ]) {
        for (final s in [1.0, 1.3, 2.0]) {
          for (final kb in [0.0, 280.0]) {
            if (kb > 0 && hgt < 400) continue;
            t.view
              ..devicePixelRatio = 1
              ..physicalSize = Size(w, hgt)
              ..padding = const FakeViewPadding(top: 48, bottom: 24)
              ..viewInsets = FakeViewPadding(bottom: kb);
            for (final x in [0.0, .5, 1.0]) {
              for (final y in [0.02, .2, .5, 1.0]) {
                final room = hgt - 72 - kb;
                await t.pumpWidget(
                  page(
                    h,
                    (c) => ColoredBox(
                      color: RepsilonTheme.of(c).bg,
                      child: Stack(
                        children: [
                          Positioned(
                            left: 16 + x * (w - 32 - 76),
                            top: 48 + y * (room - 44),
                            child: NumberField(
                              '190',
                              (_) {},
                              label: 'X',
                              width: 76,
                              wheel: const WheelRange(
                                0,
                                1500,
                                step: 5,
                                start: 190,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    width: w,
                    scale: s,
                  ),
                );
                await t.pump();
                final box = t.getRect(field('X'));
                final g = await t.startGesture(box.center);
                await g.moveBy(const Offset(0, -9));
                await t.pump();
                await t.pump(const Duration(milliseconds: 300));
                final r = t.getRect(card);
                final num = t.getCenter(
                  find.descendant(
                    of: card,
                    matching: find.text('190', findRichText: true),
                  ),
                );
                expect(
                  (num.dx - box.center.dx).abs(),
                  lessThan(1),
                  reason: '$w $s $kb $x $y',
                );
                expect(r.expandToInclude(box), r);
                expect(
                  r.left >= 0 &&
                      r.right <= w &&
                      r.top >= 48 &&
                      r.bottom <= hgt - 8 - kb,
                  isTrue,
                  reason: '$w x$hgt x$s kb$kb $x $y $r',
                );
                if (y == .5 && hgt > 400 && kb == 0) {
                  expect(r.center.dy, closeTo(box.center.dy, .01));
                }
                await g.moveBy(const Offset(0, -100));
                await t.pump();
                expect(t.getRect(card), r);
                await g.up();
                await rest(t);
              }
            }
          }
        }
      }
      t.view.reset();
    },
  );

  /// The workout on a page of its own, as the app opens it.
  Future<(Host, String)> pushed(WidgetTester t, {required bool logged}) async {
    final h = gzclp();
    h.prefs.wheelHinted = true;
    h.seed(Commands.start(h.state, h.clock));
    final ex = h.state.sessionExercises().first;
    final n = ex.name;
    if (logged) {
      h.seed(
        Commands.logSet(
          h.state,
          ex,
          1,
          ex.scheme.reps,
          190,
          h.clock,
          h.restTargets,
        ),
      );
    }
    t.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(780, 1560);
    addTearDown(t.view.reset);
    await t.pumpWidget(page(h, (_) => const SizedBox(), width: 390));
    await t.pump();
    t
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          PushRoute<void>(
            forward: const Duration(milliseconds: 300),
            reverse: const Duration(milliseconds: 300),

            pageBuilder: (c, _, _) => ListenableBuilder(
              listenable: h,
              builder: (c, _) => WorkoutFlow(
                state: h.state,
                prefs: h.prefs,
                alarms: h.alarms,
                now: () => h.clock,
                onEvents: h.write,
                stillLifting: h.stillLifting,
                onKeepGoing: h.keepGoing,
                start: false,
              ),
            ),
          ),
        );
    await rest(t);
    return (h, n);
  }

  testWidgets('system Back during a glide saves the edit once', (t) async {
    final (h, n) = await pushed(t, logged: true);
    final l = '$n set 1 weight';
    final k = h.batches.length;
    await t.ensureVisible(field(l));
    await t.pump();
    final g = await t.startGesture(t.getCenter(field(l)));
    await t.pump(const Duration(milliseconds: 250));
    for (var i = 0; i < 8; i++) {
      await g.moveBy(
        const Offset(0, -12),
        timeStamp: Duration(milliseconds: 260 + i * 8),
      );
      await t.pump(const Duration(milliseconds: 8));
    }
    await g.up(timeStamp: const Duration(milliseconds: 326));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(card, findsOneWidget);
    expect(h.batches.length, k);
    await t.binding.handlePopRoute();
    await rest(t);
    expect(field(l), findsNothing, reason: 'left the page');
    await t.pump();
    await rest(t);
    expect(h.batches.length, k + 1);
    await close(t);
  });

  for (final speed in [25, 40, 60, 80, 150]) {
    testWidgets(
      'a scroll at $speed dp a second from a saved number leaves it',
      (t) async {
        final (h, n) = await start(t, logged: true);
        final l = '$n set 1 weight';
        final k = h.batches.length;
        await t.ensureVisible(field(l));
        await t.pump();
        final y = t.getTopLeft(field(l)).dy;
        final g = await t.startGesture(t.getCenter(field(l)));
        for (var i = 0; i < 100; i++) {
          await g.moveBy(Offset(0, -speed * .016));
          await t.pump(const Duration(milliseconds: 16));
        }
        expect(card, findsNothing);
        expect(t.getTopLeft(field(l)).dy, lessThan(y));
        await g.up();
        await rest(t);
        expect(h.batches.length, k);
        await close(t);
      },
    );
  }

  testWidgets('a trembling hold still turns', (t) async {
    final (h, n) = await start(t, logged: true);
    final l = '$n set 1 weight';
    await t.ensureVisible(field(l));
    await t.pump();
    final g = await t.startGesture(t.getCenter(field(l)));
    for (var i = 0; i < 15; i++) {
      await g.moveBy(Offset(i.isEven ? 2 : -2, i.isEven ? -3 : 3));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(card, findsOneWidget);
    await g.up();
    await rest(t);
    await close(t);
  });

  testWidgets('a copy elsewhere hears each number, the field only the last', (
    t,
  ) async {
    final passed = <String>[];
    final saved = <String>[];
    await t.pumpWidget(
      page(
        gzclp(),
        (_) => Center(
          child: NumberField(
            '',
            saved.add,
            label: 'X',
            placeholder: '190',
            onTurn: passed.add,
            wheel: const WheelRange(0, 500, step: 5, start: 190),
          ),
        ),
      ),
    );
    await turn(t, 'X', 3);
    expect(passed, ['195', '200', '205']);
    expect(saved, ['205']);
  });

  for (final logged in [false, true]) {
    for (final aside in [false, true]) {
      testWidgets(
        'a finger that slides off the wheel still turns it, '
        'saved set: $logged, sideways first: $aside',
        (t) async {
          final (h, n) = await pushed(t, logged: logged);
          final l = '$n set 1 weight';
          await t.ensureVisible(field(l));
          await t.pump();
          final box = t.getRect(field(l));
          Map<String, String> others() => {
            for (final f in t.widgetList<NumberField>(find.byType(NumberField)))
              if (f.label != l && f.label != 'Next, $l') f.label: f.value,
          };
          final before = others();
          var lb = 190;
          for (final end in [
            t.getCenter(find.bySemanticsLabel('Log $n set 3')),
            t.getCenter(field('$n set 2 reps')),
            const Offset(380, 20),
            const Offset(380, 775),
            const Offset(5, 775),
          ]) {
            final k = h.batches.length;
            final g = await t.startGesture(box.center);
            if (logged) await t.pump(const Duration(milliseconds: 250));
            Future<void> move(double dx, double dy) async {
              for (var i = 0; i < 20; i++) {
                await g.moveBy(Offset(dx / 20, dy / 20));
                await t.pump(const Duration(milliseconds: 16));
              }
            }

            int middle() {
              final shown = find.descendant(
                of: card,
                matching: find.byType(Txt),
              );
              final y = {
                for (final e in shown.evaluate())
                  (e.widget as Txt).text: t
                      .getCenter(find.byWidget(e.widget))
                      .dy,
              };
              double off(String v) => (y[v]! - box.center.dy).abs();
              return int.parse(
                y.keys.reduce((a, b) => off(a) < off(b) ? a : b),
              );
            }

            if (!aside) await g.moveBy(const Offset(0, -9));
            await move(end.dx - box.center.dx, 0);
            if (aside) await g.moveBy(const Offset(0, -9));
            final slop = logged ? 9 : 0;
            await move(0, -72.0 + slop);
            expect(middle(), lb + 15, reason: 'up, out at $end');
            await move(0, 48);
            expect(middle(), lb + 5, reason: 'down, out at $end');
            final left = end.dy - (box.center.dy - 9 - 24 + slop);
            await move(0, left);
            lb = math.max(0, lb + 5 * ((24 - left) / 24).round());
            expect(middle(), lb);
            expect(t.getRect(field(l)), box, reason: 'the page scrolled');
            expect(h.batches.length, k);
            await t.pump(const Duration(milliseconds: 200));
            await g.up();
            await rest(t);
            expect(card, findsNothing);
            expect(val(t, l), '$lb', reason: 'ended at $end');
            if (!logged) expect(val(t, 'Next, $l'), '$lb');
            expect(others(), before);
            expect(h.batches.length, logged ? k + 1 : k);
            expect(t.testTextInput.isVisible, isFalse);
            expect(t.getRect(field(l)), box);
          }
          await close(t);
        },
        variant: const TargetPlatformVariant({
          TargetPlatform.android,
          TargetPlatform.iOS,
        }),
      );
    }
  }

  for (final how in ['as shown', 'turned', 'typed', 'held']) {
    testWidgets('a change of text size leaves the numbers alone, $how', (
      t,
    ) async {
      final (h, n) = await start(t);
      final l = '$n set 1 weight';
      final reps = '$n set 1 reps';
      var want = 190;
      if (how == 'turned') {
        await turn(t, l, 2);
        await turn(t, reps, -1);
        want = 200;
      }
      if (how == 'typed') {
        await type(t, l, '47');
        want = 47;
      }
      final shown = val(t, l);
      final count = val(t, reps);
      TestGesture? g;
      if (how == 'held') {
        g = await t.startGesture(t.getCenter(field(l)));
        await g.moveBy(const Offset(0, -9));
        await g.moveBy(const Offset(0, -48));
        await t.pump(const Duration(milliseconds: 300));
        want = 200;
      }
      for (final s in [1.15, 1.3, 1.5, 1.8, 2.0, 1.3, 1.0]) {
        await t.pumpWidget(flow(h, width: 390, scale: s));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
        expect(val(t, l), shown, reason: 'x$s');
        expect(val(t, reps), count, reason: 'x$s');
        expect(card, how == 'held' ? findsOneWidget : findsNothing);
      }
      if (g != null) {
        await g.up();
        await rest(t);
        expect(val(t, l), '$want');
      }
      if (how == 'typed') {
        expect(t.testTextInput.isVisible, isTrue);
        await t.testTextInput.receiveAction(TextInputAction.done);
        await rest(t);
      }
      await t.ensureVisible(find.bySemanticsLabel('Log $n set 1'));
      await t.dragFrom(const Offset(20, 400), const Offset(0, 160));
      await rest(t);
      await tapWrite(t, 'Log $n set 1');
      expect(h.batches.last.join(), contains('"weight":$want'));
      await close(t);
    });
  }

  testWidgets('a drag that brakes before the lift never glides back', (
    t,
  ) async {
    for (final way in [-1, 1]) {
      for (final brake in [1, 2, 3, 4, 6]) {
        final (h, n) = await start(t);
        final l = '$n set 1 weight';
        var ms = 0;
        final g = await t.startGesture(t.getCenter(field(l)));
        Future<void> move(double dy) async {
          ms += 8;
          await g.moveBy(Offset(0, dy), timeStamp: Duration(milliseconds: ms));
          await t.pump(const Duration(milliseconds: 8));
        }

        await move(way * 9);
        for (var i = 0; i < 12; i++) {
          await move(way * 12);
        }
        for (var i = 0; i < brake; i++) {
          await move(way * 0.4);
        }
        await g.up(timeStamp: Duration(milliseconds: ms + 4));
        await rest(t);
        final past = (int.parse(val(t, l)) - 190) / 5 * -way;
        expect(past, greaterThanOrEqualTo(6), reason: '$way, $brake');
        await close(t);
      }
    }
  });
}
