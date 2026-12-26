import 'package:flutter/services.dart';

import '../ui/theme.dart';

const appIconChannel = MethodChannel('dev.gzclp.tracker/app_icon');

/// Gives the app's icon the color of [tint] (`AppIcon.kt`, `Channels.swift`).
/// The icon stays as it was where the phone refuses.
Future<void> showAppIcon(Tint tint) async {
  try {
    await appIconChannel.invokeMethod<void>('set', tint.name);
  } on PlatformException {
    return;
  } on MissingPluginException {
    return;
  }
}
