import 'dart:io';
import 'dart:isolate';

import 'package:repsilon/log/digest.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';

Future<void> main(List<String> args) async {
  final positional = <String>[];
  var today = Day(2030, 3, 15);
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--today' && i + 1 < args.length) {
      today = Day.parse(args[++i]);
    } else {
      positional.add(args[i]);
    }
  }
  if (positional.length != 2) {
    stderr.writeln(
      'usage: dart run tool/oracle_digest.dart IN_DIR OUT_DIR '
      '[--today YYYY-MM-DD]',
    );
    exitCode = 64;
    return;
  }
  final out = Directory(positional[1])..createSync(recursive: true);
  final inputs = [
    for (final f in Directory(positional[0]).listSync())
      if (f is File && f.path.endsWith('.jsonl')) f.path,
  ]..sort();
  final workers = Platform.numberOfProcessors;
  final dir = out.path;
  await Future.wait([
    for (var w = 0; w < workers; w++)
      Isolate.run(() {
        for (var i = w; i < inputs.length; i += workers) {
          final name = File(inputs[i]).uri.pathSegments.last;
          File(
            '$dir/${name.substring(0, name.length - '.jsonl'.length)}.digest',
          ).writeAsStringSync(
            digest(logLines(File(inputs[i]).readAsBytesSync()), today),
          );
        }
      }),
  ]);
  stdout.writeln(inputs.length);
}
