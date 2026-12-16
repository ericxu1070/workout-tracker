import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/history/deletes.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/ui/components.dart';
import 'package:repsilon/water/water_screen.dart';

import '../ui/controls_test.dart' show host;
import 'vectors.dart';

class _Probe extends StatefulWidget {
  const _Probe({super.key});

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with Deletes {
  @override
  AppState get deleteState => AppState.fold(const []);

  @override
  Apply get deleteApply =>
      (events, {at}) async => const [];

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 100, child: Stack(children: [undoBar()]));
}

void main() {
  testWidgets('the undo bar shows and applies what the Lean model says', (
    tester,
  ) async {
    final runs = (leanVectors('undo')['runs']! as List).cast<List<Object?>>();
    expect(runs, hasLength(3906));
    for (final [steps as List, texts, want] in runs) {
      final key = GlobalKey<_ProbeState>();
      await tester.pumpWidget(host(_Probe(key: key)));
      final applied = <int>[];
      final seen = <int?>[];
      var n = 0;
      for (final step in steps) {
        final bar = tester.widget<UndoBar>(find.byType(UndoBar));
        switch (step) {
          case 'put':
            final id = n++;
            key.currentState!.showUndo((
              '$id',
              (_) {
                applied.add(id);
                return const [];
              },
            ));
          case 'undo':
            bar.onUndo();
          case 'dismiss':
            bar.onDismiss();
          case final int ms:
            await tester.pump(Duration(milliseconds: ms));
        }
        await tester.pump();
        final text = tester.widget<UndoBar>(find.byType(UndoBar)).text;
        seen.add(text == null ? null : int.parse(text));
      }
      expect(seen, texts, reason: '$steps');
      expect(applied, want, reason: '$steps');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
