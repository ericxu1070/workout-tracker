import 'dart:convert';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A file picker that answers [next]: a file's text or bytes, null when the
/// user picks none, or an
/// [Error] or other failure it throws.
final class FakePicker extends FileSelectorPlatform {
  FakePicker(this.next) {
    final before = FileSelectorPlatform.instance;
    FileSelectorPlatform.instance = this;
    addTearDown(() => FileSelectorPlatform.instance = before);
  }

  Object? next;
  var opened = 0;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    opened++;
    return switch (next) {
      null => null,
      final String text => XFile.fromData(utf8.encode(text)),
      final Uint8List bytes => XFile.fromData(bytes),
      final Error e => throw e,
      _ => throw PlatformException(code: 'failed'),
    };
  }
}
