import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _slots = <RegExp, bool Function(String? name, int index)>{
  RegExp(r'\bGroupFooter\('): (n, i) => n == null && i == 0,
  RegExp(r'\bEmptyState\('): (n, _) => n == 'body',
  RegExp(r'\bSheetTitle\('): (n, _) => n == 'body',
  RegExp(r'\bStepFrame\('): (n, _) => n == 'why',
  RegExp(r'\bCheckRow\('): (n, _) => n == 'detail',
  RegExp(r'\bVisualTile\('): (n, _) => n == 'detail',
  RegExp(r'\bFigureRow\('): (n, _) => n == 'detail',
  RegExp(r'\bProblemRow\('): (n, i) => n == null && i == 0,
  RegExp(r'\b_DeleteSheet\('): (n, _) => n == 'body',
  RegExp(r'\b_ActionRow\('): (n, i) => n == null && i == 1,
  RegExp(r'\b_Link\('): (n, i) => n == null && i == 1,
  RegExp(r'\bTxt\('): (n, i) => n == null && i == 0,
};

final _quiet = RegExp(r'TextStyles\.(footnote|subhead|caption)\b|\.fg[23]\b');
final _named = RegExp(r'^(\w+)\s*:');
final _words = RegExp(r'[A-Za-z]');
final _interpolation = RegExp(r'\$(\{[^}]*\}|\w+)');

int _close(String s, int open) {
  var depth = 0;
  for (var j = open; j < s.length; j++) {
    final c = s[j];
    if (c == "'" || c == '"') {
      j = _endOfString(s, j);
    } else if ('([{'.contains(c)) {
      depth++;
    } else if (')]}'.contains(c) && --depth == 0) {
      return j;
    }
  }
  return s.length;
}

int _endOfString(String s, int at) {
  final q = s[at];
  final triple = s.startsWith(q * 3, at);
  var j = at + (triple ? 3 : 1);
  while (j < s.length) {
    if (s[j] == r'\') {
      j += 2;
    } else if (s[j] == r'$' && j + 1 < s.length && s[j + 1] == '{') {
      j = _close(s, j + 1) + 1;
    } else if (triple ? s.startsWith(q * 3, j) : s[j] == q) {
      return j + (triple ? 2 : 0);
    } else {
      j++;
    }
  }
  return s.length;
}

List<String> _args(String s) {
  final out = <String>[];
  var start = 0;
  var j = 0;
  while (j < s.length) {
    final c = s[j];
    if (c == "'" || c == '"') {
      j = _endOfString(s, j);
    } else if ('([{'.contains(c)) {
      j = _close(s, j);
    } else if (c == ',') {
      out.add(s.substring(start, j).trim());
      start = j + 1;
    }
    j++;
  }
  if (s.substring(start).trim() case final last when last.isNotEmpty) {
    out.add(last);
  }
  return out;
}

List<String> _literals(String expr) {
  final out = <String>[];
  var run = StringBuffer();
  void flush() {
    if (run.isNotEmpty) out.add(run.toString());
    run = StringBuffer();
  }

  var j = 0;
  while (j < expr.length) {
    final c = expr[j];
    if (c == "'" || c == '"') {
      final end = _endOfString(expr, j);
      final w = expr.startsWith(c * 3, j) ? 3 : 1;
      run.write(expr.substring(j + w, end + 1 - w));
      j = end + 1;
      continue;
    }
    if (c.trim().isNotEmpty) flush();
    final called = c == '(' && RegExp(r'\w\s*$').hasMatch(expr.substring(0, j));
    j = called ? _close(expr, j) + 1 : j + 1;
  }
  flush();
  return out;
}

Iterable<String> _lines(File f) sync* {
  final src = f.readAsStringSync();
  for (final MapEntry(key: call, value: picks) in _slots.entries) {
    final txt = call.pattern.contains('Txt');
    for (final m in call.allMatches(src)) {
      final args = _args(src.substring(m.end, _close(src, m.end - 1)));
      if (txt && !args.any(_quiet.hasMatch)) continue;
      final line = src.substring(0, m.start).split('\n').length;
      var index = 0;
      for (final a in args) {
        final name = _named.firstMatch(a)?.group(1);
        if (picks(name, name == null ? index++ : -1)) {
          for (final l in _literals(a)) {
            final bare = l.replaceAll(_interpolation, '');
            if (!_words.hasMatch(bare) || (txt && bare != l)) continue;
            yield '${f.path}:$line: $l';
          }
        }
      }
    }
  }
}

void main() {
  test('no line under a row, option, button or step explains it (ADR 85)', () {
    final kept = {
      for (final l in File('test/ui/kept_lines.txt').readAsLinesSync())
        if (l.contains(': ') && !l.startsWith('#'))
          l.substring(l.indexOf(': ') + 2),
    };
    final found = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart'))
          for (final l in _lines(f))
            if (!kept.contains(l.substring(l.indexOf(': ') + 2))) l,
    ];
    expect(
      found,
      isEmpty,
      reason:
          'A line under a label only says what the label says. Delete it, '
          'or add it to test/ui/kept_lines.txt with why it stays: warn, '
          'value, required, empty or label (DESIGN.md rule 13).',
    );
  });
}
