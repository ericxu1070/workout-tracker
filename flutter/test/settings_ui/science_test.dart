import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/load.dart';
import 'package:repsilon/platform/links.dart';
import 'package:repsilon/settings/science.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';

import 'harness.dart';

Set<int> _docSections() => {
  for (final m in RegExp(
    r'^## (\d+)\. ',
    multiLine: true,
  ).allMatches(File('../docs/formulas.md').readAsStringSync()))
    int.parse(m[1]!),
};

void main() {
  test('every rule has its words, a citation and an https link', () {
    expect(scienceRules, isNotEmpty);
    for (final r in scienceRules) {
      expect(r.rule.trim(), isNotEmpty, reason: r.source);
      expect(r.source.trim(), isNotEmpty, reason: r.rule);
      expect(Uri.parse(r.url).scheme, 'https', reason: r.rule);
      expect(Uri.parse(r.url).host, isNotEmpty, reason: r.rule);
      expect(r.sections, isNotEmpty, reason: r.rule);
      expect('${r.rule}${r.source}', isNot(contains('—')), reason: r.rule);
    }
  });

  test('every section of docs/formulas.md has a rule, and no other', () {
    final doc = _docSections();
    final rows = {for (final r in scienceRules) ...r.sections};
    expect(doc, isNotEmpty);
    expect(doc.difference(rows), isEmpty, reason: 'sections with no row');
    expect(rows.difference(doc), isEmpty, reason: 'rows naming no section');
  });

  test('each bodyweight factor row states the factor the code uses', () {
    for (final (id, source) in [
      ('push_up', 'Wurm'),
      ('knee_push_up', 'Wurm'),
      ('bodyweight_squat', 'de Leva'),
      ('dip', 'de Leva'),
      ('inverted_row', 'Vural'),
      ('bulgarian_split_squat', 'Arakawa'),
    ]) {
      final percent = '${(defaultBodyweightFactors[id]! * 100).round()}%';
      expect(
        scienceRules.where(
          (r) => r.source.startsWith(source) && r.rule.contains(percent),
        ),
        isNotEmpty,
        reason: '$id at $percent, from $source',
      );
    }
  });

  test('every group has a rule', () {
    for (final g in ScienceGroup.values) {
      expect(
        scienceRules.where((r) => r.group == g),
        isNotEmpty,
        reason: g.title,
      );
    }
  });

  testWidgets('Settings opens the page, and a tap opens its source', (
    tester,
  ) async {
    final opened = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      linksChannel,
      (call) async {
        opened.add((call.method, call.arguments));
        return true;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        linksChannel,
        null,
      ),
    );
    final host = Host();
    await open(tester, host, (c, nav) => nav.open(c));
    await tapText(tester, SettingsPage.science.title);
    expect(
      find.text(SettingsPage.science.title, findRichText: true),
      findsOneWidget,
    );
    final first = scienceRules.first;
    await tapText(tester, first.rule);
    expect(opened, [('open', first.url)]);
    final last = scienceRules.last;
    await tester.scrollUntilVisible(
      find.text(last.source, findRichText: true),
      400,
      scrollable: find.byType(Scrollable).last,
    );
    await tapText(tester, last.source);
    expect(opened.last, ('open', last.url));
  });
}
