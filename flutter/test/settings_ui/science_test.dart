import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/history/history_math.dart';
import 'package:repsilon/log/load.dart';
import 'package:repsilon/log/muscles.dart';
import 'package:repsilon/platform/links.dart';
import 'package:repsilon/settings/science.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';

import 'harness.dart';

void main() {
  test('every rule has its words, a citation and an https link', () {
    expect(scienceRules, isNotEmpty);
    for (final r in scienceRules) {
      expect(r.rule.trim(), isNotEmpty, reason: r.source);
      expect(r.source.trim(), isNotEmpty, reason: r.rule);
      expect(Uri.parse(r.url).scheme, 'https', reason: r.rule);
      expect(Uri.parse(r.url).host, isNotEmpty, reason: r.rule);
      expect('${r.rule}${r.source}', isNot(contains('\u2014')), reason: r.rule);
    }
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

  test('the rows on a raise from total reps say what a missed set does', () {
    for (final source in ['Lefever', 'r/Fitness Basic Beginner Routine']) {
      expect(
        scienceRules.where(
          (r) =>
              r.source.startsWith(source) &&
              r.rule.contains('After a missed set') &&
              r.rule.endsWith("the app's own choice."),
        ),
        hasLength(1),
        reason: source,
      );
    }
  });

  test('the row on what the presets train is true of the muscle table', () {
    const trained = {
      MuscleGroup.chest,
      MuscleGroup.pull,
      MuscleGroup.shoulders,
      MuscleGroup.arms,
      MuscleGroup.legs,
    };
    Map<MuscleGroup, int> days(Program p) {
      final n = <MuscleGroup, int>{};
      for (final d in p.days) {
        final hit = {
          for (final s in d.slots)
            for (final m in Muscles.credit(Muscles.catalog[s.ex]!).keys)
              MuscleGroup.ofMuscle(m),
        };
        for (final g in hit) {
          n[g] = (n[g] ?? 0) + 1;
        }
      }
      return n;
    }

    for (final p in Programs.all) {
      expect(days(p).keys, containsAll(trained), reason: p.id);
      expect(
        days(p).containsKey(MuscleGroup.core),
        p.id.startsWith('wendler'),
        reason: p.id,
      );
    }
    for (final (id, perWeek) in [
      ('full_body', 3),
      ('upper_lower', 4),
      ('gzclp', 4),
    ]) {
      final p = Programs.of(id);
      for (final g in trained) {
        expect(
          perWeek * days(p)[g]! / p.days.length,
          greaterThanOrEqualTo(2),
          reason: '$id, ${g.name}',
        );
      }
    }
    final row = scienceRules.singleWhere(
      (r) => r.rule.contains('preset works'),
    );
    expect(row.rule, contains('chest, back, shoulders, arms and legs'));
    expect(row.rule, contains('only the 5/3/1 presets work your abs'));
    expect(
      scienceRules.where((r) => r.rule.contains('trains every muscle')),
      isEmpty,
    );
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
