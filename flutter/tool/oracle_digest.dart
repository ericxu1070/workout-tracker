import 'dart:io';

import 'package:repsilon/log/digest.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/time.dart';

void main(List<String> args) {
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
  final inputs =
      Directory(positional[0])
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.jsonl'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in inputs) {
    final name = f.uri.pathSegments.last;
    final lines = logLines(f.readAsBytesSync());
    File(
      '${out.path}/${name.substring(0, name.length - '.jsonl'.length)}.digest',
    ).writeAsStringSync(_safeDigest(lines, today));
  }
  stdout.writeln(inputs.length);
}

String _safeDigest(List<String> lines, Day today) {
  try {
    return digest(lines, today);
  } on FormatException {
    return 'threw\n';
  }
}
