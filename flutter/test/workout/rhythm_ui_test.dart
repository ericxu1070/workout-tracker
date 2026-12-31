import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/rhythm.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings_ui/settings_screen.dart';
import 'package:repsilon/settings_ui/program_screens.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/top_sets.dart';
import 'package:repsilon/workout/upcoming.dart';

import '../home/harness.dart' as home;
import '../settings_ui/harness.dart' as settings;
import 'flow_test.dart' show named, start, logSets;
import 'harness.dart';

/// Twelve top-sets workouts on Monday, Wednesday and Friday evenings over
/// the four weeks before [monday], each 52 minutes, started at 6:10 PM,
/// the last with five more squat sets rested 3:10 apart.
List<Event> rhythm(AppState s) {
  final days = s.program.days;
  final first = Day(2030, 2, 11);
  final out = <Event>[];
  var i = 0;
  for (var w = 0; w < 4; w++) {
    for (final d in [0, 2, 4]) {
      final at = Stamp(first.plusDays(w * 7 + d), 18 * 3600 + 600, -7 * 3600);
      final id = 'r$i';
      final day = days[i % days.length].id;
      SetLogged set(int index, {int? sets, int? rest}) => SetLogged(
        sessionId: id,
        exercise: 'squat',
        tier: 't1',
        stage: '5x3',
        setIndex: index,
        targetReps: 3,
        actualReps: 3,
        targetWeight: 135,
        weight: 135,
        amrap: false,
        sets: sets,
        restSec: rest,
      );
      out.addAll([
        SessionStart(
          sessionId: id,
          program: s.programId,
          day: day,
          mode: 'top',
        ),
        set(1, sets: 5),
        if (i == 11)
          for (var k = 2; k <= 6; k++) set(k, rest: 190),
        SessionEnd(
          sessionId: id,
          program: s.programId,
          day: day,
          startedAt: at.format(),
          durationSec: 52 * 60,
        ),
      ]);
      i++;
    }
  }
  return out;
}

Host learned() => gzclp()..seed(rhythm(gzclp().state));

Widget upcoming(
  Host h, {
  Palette? palette,
  double width = 360,
  double scale = 1,
}) => page(
  h,
  (_) => UpcomingScreen(
    state: h.state,
    today: h.clock.date,
    plates: h.prefs.plates,
    onBack: () {},
    onUseSuggestion: (_, _) {},
  ),
  palette: palette,
  width: width,
  scale: scale,
);

settings.Host settingsHost({bool custom = false}) => settings.Host(
  build: [
    ...settings.fixture(),
    rhythm,
    if (custom) (s) => Commands.chooseProgram(s, s.customPrograms.keys.single),
  ],
);

void main() {
  testWidgets('Home\'s next workout says how long it usually takes, else '
      'about how long (Eric 2026-12-18)', (tester) async {
    final fresh = gzclp().state;
    await home.pumpWhole(tester, home.home(fresh), 360);
    expect(find.textContaining(RegExp(r'^About \d+ min$')), findsOneWidget);
    expect(find.textContaining('Usually'), findsNothing);
    await home.pumpWhole(tester, home.home(learned().state), 360);
    expect(find.text('Usually 52 min'), findsOneWidget);
    expect(find.textContaining('About'), findsNothing);
  });

  testWidgets('Upcoming shows the usual length and the usual days '
      '(Eric 2026-12-18)', (tester) async {
    tester.view
      ..devicePixelRatio = 2
      ..physicalSize = const Size(720, 1600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(upcoming(gzclp()));
    expect(find.textContaining('Usually'), findsNothing);
    final h = learned();
    await tester.pumpWidget(upcoming(h));
    expect(find.text('Usually 52 min'), findsOneWidget);
    expect(find.text('Usually Mon, Wed, Fri'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('Upcoming cuts no text when its dates reach the next year', (
    tester,
  ) async {
    final h = gzclp()..clock = Stamp(Day(2030, 12, 30), 18 * 3600, -8 * 3600);
    for (final scale in [1.0, 1.3, 2.0]) {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 4000);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(upcoming(h, width: 320, scale: scale));
      expect(find.textContaining('2031'), findsWidgets);
      for (final e in find.byType(RichText).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        final at = '"${p.text.toPlainText()}" at $scale';
        expect(p.didExceedMaxLines, isFalse, reason: 'cut: $at');
        expect(
          p.getMinIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(p.size.width + 0.01),
          reason: 'word broken: $at',
        );
      }
    }
  });

  testWidgets('a learned rest times the rest; one set by hand wins '
      '(Eric 2026-12-18)', (tester) async {
    for (final (byHand, want) in [(null, 150), (200, 200)]) {
      final h = learned();
      if (byHand != null) h.prefs.setRest('t1', byHand);
      await start(tester, h);
      await logSets(tester, h, named(h, 'Squat'), to: 1);
      expect(
        h.alarms.rest?.end,
        DateTime.fromMillisecondsSinceEpoch(
          (h.clock.epochSecond + want) * 1000,
        ),
      );
      await close(tester);
    }
  });

  test('the top-sets finish starts at the usual length, to 5 minutes', () {
    final h = learned();
    h.seed(Commands.startTop(h.state, h.clock));
    expect(topEstimateSec(h.state, const []), 50 * 60);
    expect(activeUsualMinutes(h.state), 52);
    final fresh = gzclp();
    fresh.seed(Commands.startTop(fresh.state, fresh.clock));
    expect(topEstimateSec(fresh.state, const []), Commands.topDurationSec([]));
  });

  testWidgets('Settings shows each learned value and steps it by hand '
      '(Eric 2026-12-18)', (tester) async {
    final host = settingsHost();
    await tester.pumpWidget(
      settings.app(
        host,
        page: (_) => SettingsScreen(nav: host.nav, page: SettingsPage.lifting),
      ),
    );
    await settings.settle(tester);
    expect(find.text('Usually 2:30'), findsOneWidget);
    expect(find.text('1 to 5 reps'), findsNothing);
    await settings.tapLabel(tester, 'Longer T1 rest');
    expect(host.model.prefs.restByHand('t1'), 165);

    final custom = settingsHost(custom: true);
    await tester.pumpWidget(
      settings.app(
        custom,
        page: (_) =>
            SettingsScreen(nav: custom.nav, page: SettingsPage.lifting),
      ),
    );
    await settings.settle(tester);
    expect(find.text('1 to 5 reps'), findsOneWidget);
    expect(find.text('6 to 10 reps'), findsOneWidget);
    expect(find.text('11+ reps'), findsOneWidget);

    host.model.changeSettings((p) => p.workoutReminder = true);
    await tester.pumpWidget(
      settings.app(
        host,
        page: (_) =>
            SettingsScreen(nav: host.nav, page: SettingsPage.reminders),
      ),
    );
    await settings.settle(tester);
    expect(find.text('Usually 6:10 PM'), findsOneWidget);
    expect(find.text('6:10 PM'), findsOneWidget);
  });

  testWidgets('the Days page ends each day with its length', (tester) async {
    final host = settingsHost();
    await tester.pumpWidget(
      settings.app(host, page: (_) => DaysScreen(nav: host.nav)),
    );
    await settings.settle(tester);
    await settings.whole(tester, 360);
    expect(find.text('Usually 52 min'), findsNWidgets(4));
  });

  testWidgets('a split day says about how long it takes until its '
      'sessions teach it', (tester) async {
    final host = settingsHost();
    final split = host.model.state.customPrograms.values.single;
    await tester.pumpWidget(
      settings.app(
        host,
        page: (_) =>
            SplitDayScreen(nav: host.nav, split: split, day: split.days.first),
      ),
    );
    await settings.settle(tester);
    expect(find.textContaining(RegExp(r'^About \d+ min$')), findsOneWidget);
  });

  testWidgets('the finish page says the usual length', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      page(
        learned(),
        (context) => ColoredBox(
          color: RepsilonTheme.of(context).bg,
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.lg,
              children: howLong(
                context,
                estimateSec: 50 * 60,
                durationSec: 50 * 60,
                unlogged: null,
                usualMin: 52,
                onDuration: (_) {},
                onSave: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Usually 52 min'), findsOneWidget);
  });
}
