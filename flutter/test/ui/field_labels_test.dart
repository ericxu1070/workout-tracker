import 'dart:ui' show Tristate;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/onboarding/onboarding.dart';
import 'package:repsilon/onboarding/onboarding_screen.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/components.dart';

import 'controls_test.dart' show host, size;

void expectFields(
  WidgetTester tester,
  Map<String, String> values, {
  bool talkBack = true,
}) {
  final fields = find.byType(EditableText);
  expect(fields, findsNWidgets(values.length));
  for (final (index, name) in values.keys.indexed) {
    final node = tester.getSemantics(fields.at(index)).getSemanticsData();
    expect(node.flagsCollection.isTextField, isTrue, reason: name);
    expect(node.flagsCollection.isFocused, isNot(Tristate.none), reason: name);
    expect(node.label, name);
    expect(node.identifier, name);
    expect(node.value, values[name], reason: name);
    expect(
      node.tooltip,
      talkBack && node.value.isNotEmpty ? name : '',
      reason: name,
    );
  }
}

void main() {
  testWidgets('Starting weights names each editable 5RM for speech and adb', (
    tester,
  ) async {
    await size(tester, 320, 4000);
    final draft = SetupDraft(Prefs(MemoryStore()));
    await tester.pumpWidget(
      host(
        ListenableBuilder(
          listenable: draft,
          builder: (_, _) => StartingWeightsPage(
            state: AppState(),
            draft: draft,
            step: 5,
            onDone: () {},
          ),
        ),
        scale: 2,
      ),
    );
    await tester.tap(find.text('I know my 5RMs', findRichText: true));
    await tester.pumpAndSettle();
    final values = {
      for (final lift in Lift.values) '${lift.label} 5-rep max': '',
    };
    expectFields(tester, values);
    await tester.enterText(find.byType(EditableText).first, '225');
    await tester.pump();
    await tester.tap(find.byType(EditableText).at(1));
    await tester.pump();
    expectFields(tester, {...values, 'Squat 5-rep max': '225'});
  });

  testWidgets('exercise search names the editable field for speech and adb', (
    tester,
  ) async {
    for (final query in ['', 'push-up', '']) {
      await tester.pumpWidget(host(SearchField(query, (_) {})));
      expectFields(tester, {'Search exercises': query});
    }
  });

  testWidgets('VoiceOver gets the label only once on filled fields', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        Column(
          children: [
            NumberField('225', (_) {}, label: 'Squat 5-rep max'),
            SearchField('push-up', (_) {}),
          ],
        ),
      ),
    );
    expectFields(tester, {
      'Squat 5-rep max': '225',
      'Search exercises': 'push-up',
    }, talkBack: false);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
