import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/gym_pass_ui.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// The phone's own store, whose next read waits for [gate].
base class _Phone extends InMemorySharedPreferencesAsync {
  _Phone() : super.empty();

  Completer<void>? gate;

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    final now = await super.getPreferences(parameters, options);
    await gate?.future;
    return now;
  }
}

GymPass _pass(String id) =>
    (id: id, gym: 'Gym $id', number: '123$id', format: PassFormat.code128);

void main() {
  late _Phone phone;
  late PassStore passes;

  List<String> ids() => [for (final p in passes.passes) p.id];

  setUp(() async {
    phone = _Phone();
    SharedPreferencesAsyncPlatform.instance = phone;
    passes = PassStore(await openFile(passFile));
    await passes.save(_pass('a'));
    await passes.save(_pass('b'));
  });

  test('the passes stay while the file is read again', () async {
    phone.gate = Completer();
    final reload = passes.reload();
    await pumpEventQueue();
    expect(ids(), ['a', 'b']);
    phone.gate!.complete();
    await reload;
    expect(ids(), ['a', 'b']);
  });

  test('a pass saved while the file is read again joins the others', () async {
    phone.gate = Completer();
    final reload = passes.reload();
    await pumpEventQueue();
    await passes.save(_pass('c'));
    await passes.shown('c');
    phone.gate!.complete();
    await reload;
    expect(ids(), ['a', 'b', 'c']);
    expect(passes.last!.id, 'c');
    expect(passes.lastId.value, 'c');
    expect(
      [for (final p in PassStore(await openFile(passFile)).passes) p.id],
      ['a', 'b', 'c'],
    );
  });

  test('the passes stay when the file cannot be read again', () async {
    phone.gate = Completer();
    final reload = passes.reload();
    await pumpEventQueue();
    phone.gate!.completeError(StateError('unreadable'));
    await expectLater(reload, throwsStateError);
    expect(ids(), ['a', 'b']);

    phone.gate = null;
    await passes.save(_pass('c'));
    await passes.reload();
    expect(ids(), ['a', 'b', 'c']);
  });

  test('a reload tells its listeners only when the passes changed', () async {
    var told = 0;
    passes.addListener(() => told++);
    await passes.reload();
    expect(told, 0);

    final other = PassStore(await openFile(passFile));
    await other.shown('b');
    await passes.reload();
    expect((told, passes.lastId.value), (0, 'b'));

    await other.remove('b');
    await passes.reload();
    expect((told, passes.lastId.value), (1, 'a'));
    expect(ids(), ['a']);
  });

  testWidgets('the full screen pass stays open when the app comes back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final kit = tempAccountKit();
    await tester.pumpWidget(
      Repsilon(
        now: Stamp(const Day(2030, 3, 14), 12 * 3600, -8 * 3600),
        kept: (
          pass: passes,
          album: kit.album,
          gallery: kit.gallery,
          photos: kit.photos,
          scan: kit.scan,
          saveVideo: kit.saveVideo,
          makeVideo: kit.makeVideo,
          lens: kit.lens,
          findLandmarks: kit.findLandmarks,
          brighten: kit.brighten,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(
      find.bySemanticsLabel(RegExp('^Account')).last,
      warnIfMissed: false,
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(
      find.bySemanticsLabel(RegExp('^Show Gym a')).first,
      warnIfMissed: false,
    );
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PassScreen), findsOneWidget);

    phone.gate = Completer();
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PassScreen), findsOneWidget);
    phone.gate!.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PassScreen), findsOneWidget);
  });
}
