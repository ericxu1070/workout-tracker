import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/platform/home_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the pass widgets get the number, its format and its module grid, '
      'and null once the pass is removed or cannot be drawn', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(widgetsChannel, (call) async {
          calls.add(call);
          return null;
        });
    const pass = (
      gym: 'Northside Barbell Club',
      number: 'https://example.com/pass/0420-1337-9001',
      format: PassFormat.qr,
    );
    await showPassOnWidgets(pass);
    await showPassOnWidgets(null);
    await showPassOnWidgets((
      gym: 'Northside',
      number: '40063813339',
      format: PassFormat.ean13,
    ));
    final m = PassFormat.qr.modules(pass.number);
    expect(
      [
        for (final c in calls) [c.method, c.arguments],
      ],
      [
        [
          'pass',
          {
            'number': pass.number,
            'format': 'qr',
            'cols': m.cols,
            'rows': m.rows,
            'cell': m.cell,
            'bits': m.bits,
          },
        ],
        ['pass', null],
        ['pass', null],
      ],
    );
    expect((m.cols, m.rows, m.cell), (29, 29, 1));
  });

  test('the Android side answers the call and registers each widget', () {
    const main = 'android/app/src/main';
    final kotlin = File('$main/kotlin/dev/gzclp/tracker/pass/PassWidgets.kt')
        .readAsStringSync();
    expect(kotlin, contains('"dev.gzclp.tracker/widgets"'));
    expect(kotlin, contains('call.method != "pass"'));
    final manifest = File('$main/AndroidManifest.xml').readAsStringSync();
    for (final (name, xml) in [
      ('.pass.PassWidget', 'widget_pass'),
      ('.pass.PassBarcodeWidget', 'widget_pass_wide'),
      ('.quicklog.QuickLogWidget', 'widget_quick_log'),
    ]) {
      expect(manifest, contains('<receiver android:name="$name"'));
      expect(manifest, contains('android:resource="@xml/$xml"'));
      expect(File('$main/res/xml/$xml.xml').existsSync(), isTrue);
    }
  });
}
