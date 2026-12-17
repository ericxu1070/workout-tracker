import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/cycle.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/commands.dart';

import 'harness.dart';

Finder text(String s) => find.text(s, findRichText: true);

Future<void> days(WidgetTester tester, Host host) =>
    open(tester, host, (c, nav) => nav.days(c), height: 2400);

Future<void> split(WidgetTester tester, Host host) => open(
  tester,
  host,
  (c, nav) => nav.split(c, host.model.state.customPrograms.keys.single),
  height: 1400,
);

Program splitOf(Host host) => host.model.state.customPrograms.values.single;

Future<void> splitDay(WidgetTester tester, Host host) => open(
  tester,
  host,
  (c, nav) => nav.splitDay(c, splitOf(host).id, splitOf(host).days.first.id),
  height: 1400,
);

/// Runs the screen-reader action [action] on the node labeled [label].
Future<void> act(WidgetTester tester, String label, String action) async {
  final node = tester.semantics.find(find.bySemanticsLabel(label));
  node.owner!.performAction(
    node.id,
    SemanticsAction.customAction,
    CustomSemanticsAction.getIdentifier(CustomSemanticsAction(label: action)),
  );
  await settle(tester);
}

/// Taps the first control labeled [label].
Future<void> tapFirst(WidgetTester tester, String label) async {
  final f = find.bySemanticsLabel(label).first;
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f, warnIfMissed: false);
  await settle(tester);
}

void main() {
  group('Days', () {
    testWidgets('a preset day per group, its T3s with weights, Add exercise', (
      tester,
    ) async {
      await days(tester, Host());
      expect(text('GZCLP'), findsOneWidget);
      expect(text('T3 lifts per workout'), findsNothing);
      expect(text('Workout A1, Squat T1, Bench press T2'), findsOneWidget);
      expect(text('Lat pulldown'), findsWidgets);
      expect(text('60 lb'), findsWidgets);
      expect(text('Add exercise'), findsNWidgets(4));
    });

    testWidgets('a cycle preset lists its days, no line under its name', (
      tester,
    ) async {
      final host = Host();
      await host.model.apply(Commands.chooseProgram(host.model.state, 'bro'));
      await days(tester, host);
      expect(text('Exercises per workout'), findsNothing);
      expect(text('Chest'), findsOneWidget);
      expect(text('No weight yet'), findsWidgets);
    });

    testWidgets('Add exercise picks from the list or adds a new name, as '
        "Commands' addExercise", (tester) async {
      final host = Host();
      final s = host.model.state;
      final day = s.program.days.first;
      await days(tester, host);
      await tester.tap(text('Add exercise').first);
      await settle(tester);
      expect(text('Add to Workout A1'), findsOneWidget);
      final pick = s.moves['face_pull']!;
      final want = lines(Commands.addExercise(s, s.program, day, pick.name));
      await tapText(tester, pick.name);
      expect(host.written(), want);
      expect(text('Add to Workout A1').hitTestable(), findsNothing);
    });

    testWidgets('Edit: remove asks Delete, which writes removeExercise once; '
        'no grips', (tester) async {
      final host = Host();
      final s = host.model.state;
      final day = s.program.days.first;
      final id = Commands.dayList(s, s.program, day).first;
      final name = s.name(id);
      await days(tester, host);
      expect(find.bySemanticsLabel('Remove $name'), findsNothing);
      await tapText(tester, 'Edit');
      expect(text('Done'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Reorder ')), findsNothing);
      await tapFirst(tester, 'Remove $name');
      expect(host.written(), isEmpty);
      final want = lines(Commands.removeExercise(s, s.program, day, id));
      final delete = find.bySemanticsLabel('Delete $name');
      await tester.tap(delete.first);
      await tester.tap(delete.first, warnIfMissed: false);
      await settle(tester);
      expect(host.written(), want);
    });
  });

  group('Split', () {
    testWidgets('name, Set all, days with their exercises, Add day', (
      tester,
    ) async {
      final host = Host();
      await split(tester, host);
      final s = splitOf(host);
      expect(text(s.name), findsNWidgets(2));
      expect(text('Every exercise'), findsOneWidget);
      expect(text('Set all'), findsOneWidget);
      expect(text('Push A'), findsOneWidget);
      expect(text('Add day'), findsOneWidget);
    });

    testWidgets('Rename split saves through renameSplit', (tester) async {
      final host = Host();
      await split(tester, host);
      await tapText(tester, 'Name');
      expect(text('Rename program'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'My PPL');
      await tester.pump();
      final want = lines(
        Commands.renameSplit(host.model.state, splitOf(host).id, 'My PPL'),
      );
      await tapText(tester, 'Save name');
      expect(host.written(), want);
      expect(text('My PPL'), findsNWidgets(2));
    });

    testWidgets('Add day is disabled while blank, then adds the day', (
      tester,
    ) async {
      final host = Host();
      await split(tester, host);
      await tapText(tester, 'Add day');
      expect(text('Name, e.g. Push A'), findsOneWidget);
      await tapText(tester, 'Add day');
      expect(host.written(), isEmpty);
      await tester.enterText(find.byType(EditableText), 'Arms');
      await tester.pump();
      final want = lines(
        Commands.addDay(host.model.state, splitOf(host).id, 'Arms'),
      );
      await tapText(tester, 'Add day');
      expect(host.written(), want);
      expect(text('Arms'), findsOneWidget);
      expect(text('No exercises'), findsOneWidget);
    });

    testWidgets('Set all applies one wave to every exercise', (tester) async {
      final host = Host();
      await split(tester, host);
      await tapText(tester, 'Set all');
      expect(text('Every exercise').last, findsOneWidget);
      await tapLabel(tester, 'More sets');
      await tapLabel(tester, 'Fewer week 3 reps');
      final want = lines(
        Commands.setAll(
          host.model.state,
          splitOf(host).id,
          const Wave(4, [12, 10, 7]),
        ),
      );
      await tapText(tester, 'Apply to all exercises');
      expect(host.written(), want);
    });

    testWidgets('Edit: days reorder by the grip actions, remove, and Delete '
        'split leaves the page', (tester) async {
      final host = Host();
      await split(tester, host);
      final s = splitOf(host);
      await tapText(tester, 'Edit');
      expect(text('Delete program'), findsOneWidget);
      final first = s.days.first.title;
      final want = lines(Commands.moveDay(host.model.state, s.id, 0, 1));
      await act(tester, 'Reorder $first', 'Move down');
      expect(host.written(), want);
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Reorder $first'))
            .getSemanticsData()
            .customSemanticsActionIds,
        hasLength(2),
      );

      await tapText(tester, 'Delete program');
      expect(text('Delete ${s.name}?'), findsOneWidget);
      final gone = lines(Commands.deleteSplit(host.model.state, s.id));
      await tapText(tester, 'Delete program');
      expect(host.written(), gone);
      expect(text('Set all'), findsNothing);
    });

    testWidgets('the current split names the preset that takes over', (
      tester,
    ) async {
      final host = Host();
      await host.model.apply(
        Commands.chooseProgram(host.model.state, splitOf(host).id),
      );
      await split(tester, host);
      await tapText(tester, 'Edit');
      await tapText(tester, 'Delete program');
      expect(text('Push, pull, legs takes over.'), findsOneWidget);
    });

    testWidgets('a day opens its page', (tester) async {
      final host = Host();
      await split(tester, host);
      await tapText(tester, 'Push A');
      expect(text('Add exercise'), findsOneWidget);
    });
  });

  group('Split day', () {
    testWidgets('each exercise with weight and wave; the wave sheet saves', (
      tester,
    ) async {
      final host = Host();
      await splitDay(tester, host);
      final s = splitOf(host);
      final day = s.days.first;
      final slot = day.slots.first;
      final name = host.model.state.name(slot.ex);
      expect(text('3 × 12·10·8'), findsWidgets);
      expect(text('No weight yet'), findsWidgets);
      await tapText(tester, name);
      expect(text('Sets'), findsOneWidget);
      await tapLabel(tester, 'More week 1 reps');
      final want = lines(
        Commands.setWave(
          host.model.state,
          s.id,
          day.id,
          slot.ex,
          const Wave(3, [13, 10, 8]),
        ),
      );
      await tapText(tester, 'Save reps');
      expect(host.written(), want);
      expect(text('3 × 13·10·8'), findsOneWidget);
    });

    testWidgets('Add exercise adds a typed new name to the split day', (
      tester,
    ) async {
      final host = Host();
      final s = splitOf(host);
      await splitDay(tester, host);
      await tapText(tester, 'Add exercise');
      await tester.enterText(find.byType(EditableText), 'Zercher carry');
      await tester.pump();
      final want = lines(
        Commands.addSplitExercise(
          host.model.state,
          s.id,
          s.days.first.id,
          'Zercher carry',
        ),
      );
      await tapText(tester, 'Add “Zercher carry”');
      expect(host.written(), want);
      expect(text('Zercher carry'), findsOneWidget);
    });

    testWidgets('Edit: remove, move, rename day, delete day', (tester) async {
      final host = Host();
      final s = splitOf(host);
      final day = s.days.first;
      final names = [for (final x in day.slots) host.model.state.name(x.ex)];
      await splitDay(tester, host);
      await tapText(tester, 'Edit');
      expect(text('Rename day'), findsOneWidget);
      expect(text('Delete day'), findsOneWidget);

      final moved = lines(
        Commands.moveSplitExercise(host.model.state, s.id, day.id, 1, 0),
      );
      await act(tester, 'Reorder ${names[1]}', 'Move up');
      expect(host.written(), moved);

      final removed = lines(
        Commands.removeSplitExercise(
          host.model.state,
          s.id,
          day.id,
          day.slots.first.ex,
        ),
      );
      await tapLabel(tester, 'Remove ${names[0]}');
      await tapLabel(tester, 'Delete ${names[0]}');
      expect(host.written(), removed);

      await tapText(tester, 'Delete day');
      expect(text('Delete ${day.title}?'), findsOneWidget);
      final gone = lines(Commands.removeDay(host.model.state, s.id, day.id));
      await tapText(tester, 'Delete day');
      expect(host.written(), gone);
      expect(text('Rename day'), findsNothing);
    });

    testWidgets('the only day has no Delete day, and no remove', (
      tester,
    ) async {
      final host = Host();
      final s = splitOf(host);
      for (final d in s.days.skip(1)) {
        await host.model.apply(
          Commands.removeDay(host.model.state, s.id, d.id),
        );
      }
      await split(tester, host);
      await tapText(tester, 'Edit');
      final only = splitOf(host).days.single.title;
      final remove = tester.getSemantics(find.bySemanticsLabel('Remove $only'));
      expect(remove, isSemantics(isEnabled: false));
      expect(Programs.of('ppl').days.length, greaterThan(1));
    });
  });
}
