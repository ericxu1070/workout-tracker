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

void expectFields(WidgetTester tester, List<String> names) {
  final fields = find.byType(EditableText);
  expect(fields, findsNWidgets(names.length));
  for (final (index, name) in names.indexed) {
    final node = tester.getSemantics(fields.at(index)).getSemanticsData();
    expect(node.flagsCollection.isTextField, isTrue, reason: name);
    expect(node.flagsCollection.isFocused, isNot(Tristate.none), reason: name);
    expect(node.label, name);
    expect(node.identifier, name);
  }
}

void main() {
  testWidgets('Starting weights names each editable 5RM for speech and adb', (
    tester,
  ) async {
    await size(tester, 320, 4000);
    await tester.pumpWidget(
      host(
        StartingWeightsPage(
          state: AppState(),
          draft: SetupDraft(Prefs(MemoryStore())),
          step: 5,
          onDone: () {},
        ),
        scale: 2,
      ),
    );
    await tester.tap(find.text('I know my 5RMs', findRichText: true));
    await tester.pumpAndSettle();
    expectFields(tester, [
      for (final lift in Lift.values) '${lift.label} 5-rep max',
    ]);
  });

  testWidgets('exercise search names the editable field for speech and adb', (
    tester,
  ) async {
    await tester.pumpWidget(host(SearchField('', (_) {})));
    expectFields(tester, ['Search exercises']);
  });
}
