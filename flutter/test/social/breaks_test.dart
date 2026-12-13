import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_rows.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/social.dart';
import 'package:repsilon/account/social_model.dart';
import 'package:repsilon/social/social_screen.dart';

import '../stretch_ui/harness.dart';
import 'account_golden_test.dart' show socialTab;

/// Where [text]'s paragraph ends each line but the last: the character
/// before each break.
List<String> breaks(WidgetTester tester, String text) {
  final r = tester.renderObject<RenderParagraph>(find.text(text).first);
  final p = TextPainter(
    text: r.text,
    textDirection: TextDirection.ltr,
    textScaler: r.textScaler,
  )..layout(maxWidth: r.size.width);
  final ends = <String>[];
  var o = 0;
  while (true) {
    final r = p.getLineBoundary(TextPosition(offset: o));
    if (r.end >= text.length || r.end <= o) return ends;
    ends.add(text[r.end - 1]);
    o = r.end;
  }
}

void main() {
  testWidgets('a long email breaks only after @ and dots', (tester) async {
    const email = 'a.very.long.address.for.testing@example.com';
    surface(tester, 320, 800);
    await tester.pumpWidget(
      app(
        SingleChildScrollView(
          child: AccountRows(
            ui: const AccountUi(signedIn: true, email: email),
            started: true,
            onSignIn: () {},
            onSignOut: () {},
            onBackUp: () {},
            onAsk: (_) {},
          ),
        ),
        width: 320,
        scale: 2,
      ),
    );
    final at = breaks(tester, breakable(email));
    expect(at, isNotEmpty);
    expect(at, everyElement('\u200b'));
  });

  testWidgets('a hyphenated name breaks after its hyphen', (tester) async {
    const name = 'Maximiliana-Bartholomew';
    surface(tester, 320, 800);
    await tester.pumpWidget(
      app(
        socialTab(
          const SocialUi(
            circle: Circle(
              name: 'Bartholomew-Okonkwo',
              code: '7K3M9QAZ',
              incoming: [(id: 'r2', name: name)],
              friends: [(id: 'f3', name: name)],
            ),
          ),
        ),
        width: 320,
        scale: 2,
      ),
    );
    expect(find.text(wrapping(name)), findsNWidgets(2));
    expect(breaks(tester, wrapping(name)), ['\u200b']);
    await tester.ensureVisible(find.text(wrapping('Bartholomew-Okonkwo')));
    expect(breaks(tester, wrapping('Bartholomew-Okonkwo')), ['\u200b']);
  });
}
