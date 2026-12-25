import 'package:flutter/services.dart';

const screenChannel = MethodChannel('dev.gzclp.tracker/screen');

/// Full brightness with the screen kept on while [on], both given back when
/// not (`Screen.kt`); nothing where the phone has no such channel.
Future<void> brighten(bool on) => _screen('bright', on);

/// The screen kept on while [on], for a timer under way, and let go when
/// not. It stays on while either this or [brighten] holds it (`Screen.kt`).
Future<void> keepOn(bool on) => _screen('keepOn', on);

/// One screen's hold on [keepOn], asking the channel only when it changes,
/// so a page can say what it wants on every step and let go once. The screen
/// stays on until the last hold lets go.
final class KeepOn {
  static var _holds = 0;
  var _on = false;

  void call(bool on) {
    if (_on == on) return;
    _on = on;
    _holds += on ? 1 : -1;
    if (_holds == (on ? 1 : 0)) keepOn(on);
  }
}

Future<void> _screen(String method, bool on) async {
  try {
    await screenChannel.invokeMethod<void>(method, on);
  } on MissingPluginException {
    return;
  }
}
