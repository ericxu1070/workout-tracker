import 'dart:convert';

import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:test/test.dart';

import 'vectors.dart';

void main() {
  final v = leanVectors('setup');

  test('the setup steps and the cut names are the Lean model\'s', () {
    expect([for (final s in OnboardingStep.values) s.saved], v['steps']);
    expect(Onboarding.cut.toList(), v['cut']);
    expect(Onboarding.moved.toList(), v['moved']);
  });

  test('a saved step resumes where the Lean model says', () {
    for (final [name as String, want] in (v['resume']! as List).cast<List>()) {
      final prefs = Prefs(MemoryStore())..onboarding = name;
      expect(
        Onboarding.resume(prefs, hasLog: false)?.saved,
        want,
        reason: name,
      );
    }
  });

  test('next, skip, a stale next, back, leave, resume, and the Finish setup '
      'card\'s reopen and dismiss move and mark the steps as the Lean model '
      'does', () async {
    final walks = (v['walks']! as List).cast<List>();
    expect(walks.length, greaterThan(7000));
    for (final [screens as List, start as String, acts as List, want]
        in walks) {
      final config = screens.cast<int>();
      final store = MemoryStore();
      final log = StepLog(null);
      Onboarding open() {
        final f = Onboarding(Prefs(store), hasLog: false, log: log);
        f.screens = (s) => config[s.index];
        return f;
      }

      Prefs(store).onboarding = start;
      var flow = open();
      for (final a in acts.cast<List>()) {
        switch (a) {
          case ['next', final String step, final int sub, final bool skip]:
            flow.next(
              OnboardingStep.values.firstWhere((s) => s.saved == step),
              sub: sub,
              skipped: skip,
            );
          case ['next', null, _, _]:
            break;
          case ['back']:
            flow.back();
          case ['leave']:
            flow.leave();
          case ['resume']:
            flow = open();
          case ['reopen']:
            flow.reopen();
          case ['dismiss']:
            flow.dismiss();
        }
      }
      await log.flushed;
      final got = {
        'at': switch (flow.step) {
          final s? => [s.saved, flow.sub],
          null => null,
        },
        'saved': Prefs(store).onboarding,
        'left': Prefs(store).setupLeft,
        'log': [
          for (final l in log.lines)
            switch (jsonDecode(l)) {
              {'step': final s, 'mark': final m} => [s, m],
              _ => null,
            },
        ],
      };
      expect(got, want, reason: '$screens $start $acts');
    }
  });
}
