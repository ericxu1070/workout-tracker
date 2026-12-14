import 'package:flutter/services.dart';

const screenChannel = MethodChannel('dev.gzclp.tracker/screen');

/// Full brightness with the screen kept on while [on], both given back when
/// not (`Screen.kt`); nothing where the phone has no such channel.
Future<void> brighten(bool on) async {
  try {
    await screenChannel.invokeMethod<void>('bright', on);
  } on MissingPluginException {
    return;
  }
}
