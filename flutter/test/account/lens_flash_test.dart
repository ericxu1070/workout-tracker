import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/progress_camera.dart';

/// The camera plugin's own side, which like the iPhone's refuses every flash
/// mode when the camera has no flash.
final class _Cameras extends CameraPlatform {
  _Cameras({required this.flash});

  final bool flash;
  final modes = <FlashMode>[];
  final calls = <String>[];
  Completer<void>? stall;
  var _ids = 0;

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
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

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings mediaSettings,
  ) async {
    calls.add('open ${++_ids}');
    return _ids;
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
  Future<void> dispose(int cameraId) async => calls.add('close $cameraId');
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
    final refused = expectLater(late, throwsStateError);
    await food.open(front: false);
    await refused;
    await progress.close();
    expect(cameras.calls.last, startsWith('open'));
    await food.close();
  });
}
