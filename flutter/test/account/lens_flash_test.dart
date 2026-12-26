import 'dart:async';

import 'package:camera/camera.dart' show CameraPreview;
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_camera.dart';
import 'package:repsilon/food_ui/food_camera.dart';

import 'keep_fixtures.dart';

/// The camera plugin's own side, which like the iPhone's refuses every flash
/// mode when the camera has no flash.
final class _Cameras extends CameraPlatform {
  _Cameras({required this.flash});

  final bool flash;
  final modes = <FlashMode>[];
  final calls = <String>[];
  Completer<void>? stall;
  var _ids = 0;

  /// Each holds back that step of the plugin until it completes.
  Completer<void>? listing, starting, shooting, closing;

  /// Whether a camera is on, as Android has it: closing one closes them all.
  var on = false;

  @override
  Future<List<CameraDescription>> availableCameras() async {
    await listing?.future;
    return const [
      CameraDescription(
        name: 'back',
        lensDirection: CameraLensDirection.back,
        sensorOrientation: 90,
      ),
      CameraDescription(
        name: 'front',
        lensDirection: CameraLensDirection.front,
        sensorOrientation: 270,
      ),
    ];
  }

  @override
  Widget buildPreview(int cameraId) => const SizedBox.expand();

  @override
  Future<XFile> takePicture(int cameraId) async {
    await shooting?.future;
    if (!on) throw PlatformException(code: 'closed');
    return XFile('shot.jpg');
  }

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings mediaSettings,
  ) async {
    calls.add('open ${++_ids}');
    final id = _ids;
    await starting?.future;
    on = true;
    return id;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(
        CameraInitializedEvent(
          cameraId,
          1920,
          1080,
          ExposureMode.auto,
          true,
          FocusMode.auto,
          true,
        ),
      );

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) =>
      StreamController<CameraErrorEvent>().stream;

  @override
  Stream<CameraClosingEvent> onCameraClosing(int cameraId) =>
      const Stream.empty();

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {}

  @override
  Future<void> setFlashMode(int cameraId, FlashMode mode) async {
    if (!flash) throw PlatformException(code: 'setFlashModeFailed');
    modes.add(mode);
    if (mode == FlashMode.always) await stall?.future;
  }

  @override
  Future<void> dispose(int cameraId) async {
    calls.add('close $cameraId');
    await closing?.future;
    on = false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final front in [false, true]) {
    test('the ${front ? 'front' : 'back'} camera opens with its flash off, '
        'and fires it only when asked', () async {
      final cameras = _Cameras(flash: true);
      CameraPlatform.instance = cameras;
      final lens = PluginLens();
      await lens.open(front: front);
      expect(cameras.modes, [FlashMode.off]);
      expect(lens.hasFlash, isTrue);
      await lens.flash(true);
      await lens.open(front: front);
      expect(cameras.modes, [FlashMode.off, FlashMode.always, FlashMode.off]);
      await lens.close();
    });
  }

  test(
    'a flash change that ends after a flip leaves the new camera off',
    () async {
      final cameras = _Cameras(flash: true);
      CameraPlatform.instance = cameras;
      final lens = PluginLens();
      await lens.open(front: false);
      await lens.flash(true);
      expect(lens.lit, isTrue);
      await lens.flash(false);
      expect(lens.lit, isFalse);
      final stall = cameras.stall = Completer<void>();
      final late = lens.flash(true).then<void>((_) {}, onError: (_) {});
      await lens.open(front: true);
      stall.complete();
      await late;
      expect(lens.lit, isFalse);
      await lens.close();
    },
  );

  test('a camera without a flash still opens', () async {
    CameraPlatform.instance = _Cameras(flash: false);
    final lens = PluginLens();
    await lens.open(front: true);
    expect(lens.hasFlash, isFalse);
    await lens.close();
  });

  test("another page's camera closes before this one opens, and not after, "
      'also one still opening', () async {
    final cameras = _Cameras(flash: true);
    CameraPlatform.instance = cameras;
    final progress = PluginLens();
    final food = PluginLens();
    await progress.open(front: true);
    await food.open(front: false);
    await progress.close();
    expect(cameras.calls, ['open 1', 'close 1', 'open 2']);

    final late = progress.open(front: true);
    await food.open(front: false);
    expect(await late, isFalse);
    await progress.close();
    expect(cameras.calls.last, startsWith('open'));
    await food.close();
  });

  group('a camera left while it opens', () {
    late _Cameras cameras;
    late PluginLens lens;
    setUp(() {
      CameraPlatform.instance = cameras = _Cameras(flash: true);
      lens = PluginLens();
    });

    test('never starts when the phone was still listing its cameras', () async {
      final listing = cameras.listing = Completer<void>();
      final late = lens.open(front: false);
      await pumpEventQueue();
      await lens.close();
      listing.complete();
      await late;
      await pumpEventQueue();
      expect(cameras.on, isFalse);
      expect(cameras.calls, isEmpty);
    });

    test('is off once it has started', () async {
      final starting = cameras.starting = Completer<void>();
      final late = lens.open(front: false);
      await pumpEventQueue();
      final closed = lens.close();
      starting.complete();
      expect(await late, isFalse);
      await closed;
      expect(cameras.calls, ['open 1', 'close 1']);
      expect(cameras.on, isFalse);
    });

    test('opens once when its page is back within the second', () async {
      final listing = cameras.listing = Completer<void>();
      final left = lens.open(front: false);
      await pumpEventQueue();
      final closed = lens.close();
      final back = lens.open(front: false);
      listing.complete();
      expect(await left, isFalse);
      expect(await back, isTrue);
      await closed;
      expect(cameras.calls, ['open 1']);
      expect(cameras.on, isTrue);
      await lens.close();
    });

    test('opens again only after the last one closed', () async {
      await lens.open(front: false);
      final closing = cameras.closing = Completer<void>();
      final closed = lens.close();
      final back = lens.open(front: true);
      await pumpEventQueue();
      expect(cameras.calls, ['open 1', 'close 1']);
      closing.complete();
      await closed;
      expect(await back, isTrue);
      expect(cameras.on, isTrue);
      await lens.close();
    });

    test('hands over the photo being taken first', () async {
      await lens.open(front: false);
      final shooting = cameras.shooting = Completer<void>();
      final shot = lens.shoot();
      final flip = lens.open(front: true);
      await pumpEventQueue();
      expect(cameras.calls, ['open 1']);
      shooting.complete();
      expect((await shot).path, 'shot.jpg');
      expect(await flip, isTrue);
      expect(cameras.calls, ['open 1', 'close 1', 'open 2']);
      await lens.close();
    });

    testWidgets('shows no failure on either camera page when the app is left '
        'and back', (tester) async {
      for (final page in [
        FoodCamera(lens: lens, now: () => now, onDone: (_) {}, onCancel: () {}),
        CameraView(
          lens: lens,
          ghost: null,
          onShot: (_) {},
          onLibrary: () {},
          onBack: () {},
          title: 'Front',
        ),
      ]) {
        cameras.calls.clear();
        final listing = cameras.listing = Completer<void>();
        await tester.pumpWidget(host(page));
        for (final s in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        listing.complete();
        final view = find.byType(CameraPreview);
        for (var i = 0; i < 20 && view.evaluate().isEmpty; i++) {
          // Closing cameras are waited for outside the test's own clock.
          await tester.runAsync(pumpEventQueue);
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(view, findsOneWidget);
        expect(find.textContaining('could not start'), findsNothing);
        expect(cameras.calls, hasLength(1));
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(pumpEventQueue);
        await tester.pump();
        expect(cameras.on, isFalse);
      }
    });
  });
}
