import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/demo/demo_log.dart';
import 'package:repsilon/history/history_screen.dart';

import '../onboarding/harness.dart';
import 'shell_test.dart' show weighed;

Finder _shown(Type screen) => find
    .descendant(
      of: find.byType(screen),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    )
    .hitTestable();

double _at(WidgetTester tester, Finder f) =>
    tester.state<ScrollableState>(f.first).position.pixels;

Future<double> _scroll(WidgetTester tester, Type screen) async {
  await tester.drag(_shown(screen).first, const Offset(0, -300));
  await settle(tester);
  final at = _at(tester, _shown(screen));
  expect(at, greaterThan(0));
  return at;
}

void main() {
  testWidgets('tabs.kept: Progress keeps its page and each page its scroll '
      'across a trip to another tab', (tester) async {
    await launch(tester, Rig(log: utf8.encode('${demoLog(now).join('\n')}\n')));
    await tapText(tester, 'Progress');
    await tapText(tester, 'Month');
    final month = await _scroll(tester, HistoryScreen);
    await tapText(tester, 'All');
    final all = await _scroll(tester, HistoryScreen);

    await tapText(tester, 'Home');
    await tapText(tester, 'Progress');
    expect(_at(tester, _shown(HistoryScreen)), all);
    await tapText(tester, 'Month');
    expect(_at(tester, _shown(HistoryScreen)), month);
  });

  testWidgets('tabs.kept: Account keeps its scroll across a trip to another '
      'tab', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launch(tester, weighed());
    await tapText(tester, 'Account');
    final account = await _scroll(tester, AccountTab);
    await tapText(tester, 'Home');
    await tapText(tester, 'Account');
    expect(_at(tester, _shown(AccountTab)), account);
  });
}
