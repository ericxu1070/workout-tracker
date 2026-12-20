import 'dart:io';

import 'package:test/test.dart';

typedef Table = ({List<String> header, List<List<String>> rows});

List<String> cells(String line) => [
  for (final c in line.trim().split('|').skip(1).toList()..removeLast())
    c.trim(),
];

/// The tables in [lines], each its header and its rows.
List<Table> tables(List<String> lines) {
  final out = <Table>[];
  for (var i = 0; i < lines.length; i++) {
    if (i + 1 >= lines.length ||
        !lines[i].startsWith('|') ||
        !lines[i + 1].startsWith('|---')) {
      continue;
    }
    final rows = <List<String>>[];
    var j = i + 2;
    for (; j < lines.length && lines[j].startsWith('|'); j++) {
      rows.add(cells(lines[j]));
    }
    out.add((header: cells(lines[i]), rows: rows));
    i = j;
  }
  return out;
}

/// The status column a row counts under in the summary: a status naming a
/// change counts as changed wherever it says so, and the rest by how it
/// starts.
String status(String s) => s.startsWith('phone')
    ? 'phone'
    : s.startsWith('not ported')
    ? 'not ported'
    : s.contains('changed (')
    ? 'changed'
    : 'tested';

/// Whether [row] of a group counts under [column] of a summary table whose
/// header is [header].
bool counts(List<String> header, String column, List<String> row) =>
    switch (header) {
      [_, _, 'tested', ...] => status(row[5]) == column,
      [_, _, 'widget', ...] => row[4].split(' ').first == column,
      ['Kind', ...] => row[2] == column,
      _ => throw StateError('unknown summary table ${header.join(' | ')}'),
    };

void main() {
  final dir = Directory('../oracle/parity');
  final readme = File('${dir.path}/README.md').readAsLinesSync();
  final lines = [
    ...readme,
    for (final f
        in dir
            .listSync()
            .whereType<File>()
            .where((f) => RegExp(r'/\d+b?-[^/]*\.md$').hasMatch(f.path))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      ...f.readAsLinesSync(),
  ];
  final groups = <String, List<List<String>>>{};
  String? at;
  final summary = <String>[];
  for (final l in readme) {
    if (l.startsWith('## ')) {
      at = l.substring(3);
      continue;
    }
    if (at == 'Summary') {
      summary.add(
        l.replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!),
      );
    }
  }
  for (var i = 0; i < lines.length; i++) {
    final m = RegExp(r'^## (\d+b?\. .*)').firstMatch(lines[i]);
    if (m == null) continue;
    final end = lines.indexWhere((l) => l.startsWith('## '), i + 1);
    groups[m[1]!] = tables(lines.sublist(i + 1, end < 0 ? lines.length : end))
        .where((t) => t.header.first == 'ID')
        .expand((t) => t.rows)
        .toList();
  }
  final all = groups.values.expand((r) => r).toList();
  final sums = tables(summary);

  test('the summary has its three tables and every group', () {
    expect(sums, hasLength(3));
    for (final t in sums.where((t) => t.header.first == 'Group')) {
      expect(
        [for (final r in t.rows) r.first],
        [...groups.keys, '**All**'],
        reason: t.header.join(' | '),
      );
    }
  });

  for (final t in sums) {
    final name = t.header.join(' | ');
    test('$name: each row equals its rows\' counts, All their sum', () {
      for (final r in t.rows) {
        final rows = switch (r.first) {
          '**All**' || 'Rows' => all,
          final g => groups[g] ?? (throw StateError('no group $g')),
        };
        for (var c = 1; c < t.header.length; c++) {
          final column = t.header[c];
          final want = column == 'Rows'
              ? rows.length
              : rows.where((row) => counts(t.header, column, row)).length;
          expect(
            int.parse(r[c].replaceAll('*', '')),
            want,
            reason: 'table "$name", row "${r.first}", column "$column"',
          );
        }
      }
      if (t.header.first != 'Group') return;
      int n(List<String> r, int c) => int.parse(r[c].replaceAll('*', ''));
      final groupRows = t.rows.where((r) => r.first != '**All**');
      final total = t.rows.singleWhere((r) => r.first == '**All**');
      for (var c = 1; c < t.header.length; c++) {
        expect(
          n(total, c),
          groupRows.fold(0, (s, r) => s + n(r, c)),
          reason:
              'table "$name", All row, column "${t.header[c]}": '
              'not the sum of the groups',
        );
      }
    });
  }
}
