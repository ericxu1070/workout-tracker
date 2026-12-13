/// [n] with a comma between each group of three digits.
String thousands(int n) {
  final s = n.abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// [n] and its unit, never split across lines.
String plural(int n, String one, [String? many]) =>
    '${thousands(n)}$nb${n == 1 ? one : many ?? '${one}s'}';

/// A no-break space, between a number and its unit.
const nb = '\u00a0';
