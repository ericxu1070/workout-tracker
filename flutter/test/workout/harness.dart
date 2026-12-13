import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/theme.dart';
import 'package:repsilon/workout/flow.dart';

/// Monday morning, where every workout test's clock starts.
final monday = Stamp(Day(2030, 3, 11), 9 * 3600, -7 * 3600);

final _at = Stamp(Day(2030, 1, 1), 0, 0);

/// [events] as log lines, with the sequence and time left out, so two
/// lists compare by what they would write.
List<String> lines(List<Event> events) => [
  for (final e in events) LogCodec.encode(Entry(0, _at, e)),
];

/// The app's side of a [WorkoutFlow]: the log folded so far, a clock that
/// moves only when told, prefs in memory, fake alarms, and each batch the
/// flow wrote, in order.
final class Host extends ChangeNotifier {
  Host(this.state, [Stamp? clock]) : clock = clock ?? monday;

  AppState state;
  Stamp clock;
  final alarms = FakeAlarms(allowed: true);
  final prefs = Prefs(MemoryStore());
  final batches = <List<String>>[];
  int _seq = 0;

  Future<List<Entry>> write(List<Event> events, {Stamp? at}) async {
    final entries = [for (final e in events) Entry(++_seq, at ?? clock, e)];
    state = entries.fold(state, (s, e) => s.apply(e));
    batches.add(lines(events));
    notifyListeners();
    return entries;
  }

  /// Applies [events] as if written before the test, at [clock].
  void seed(List<Event> events) {
    for (final e in events) {
      state = state.apply(Entry(++_seq, clock, e));
    }
  }

  void wait(int seconds) => clock = clock.plusSeconds(seconds);

  Map<Tier, int> get restTargets => {
    for (final t in Tier.values) t: prefs.rest(t.id),
  };
}

/// A started GZCLP log with a weight for every T3, so Start goes straight in.
Host gzclp() {
  final h = Host(AppState());
  h.seed(
    Commands.setup({
      Lift.squat: 225,
      Lift.bench: 155,
      Lift.deadlift: 275,
      Lift.ohp: 105,
    }, 'gzclp'),
  );
  for (final ex in [
    ...h.state.exercisesOf(h.state.nextDay),
    ...h.state.exercises(h.state.program, h.state.program.days[1]),
  ]) {
    if (ex.weight == null) h.seed(Commands.startingWeight(h.state, ex, 60));
  }
  return h;
}

/// The flow over [host] in [palette], [width] wide at [scale] text.
Widget flow(
  Host host, {
  Palette? palette,
  double width = 360,
  double scale = 1,
}) {
  final p = palette ?? Palettes.darkBlue;
  return WidgetsApp(
    color: p.accent,
    debugShowCheckedModeBanner: false,
    pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) =>
        PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: RepsilonTheme(
        palette: p,
        child: DefaultTextStyle(
          style: TextStyles.body.copyWith(color: p.fg),
          child: child!,
        ),
      ),
    ),
    home: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        height: double.infinity,
        child: ListenableBuilder(
          listenable: host,
          builder: (context, _) => WorkoutFlow(
            state: host.state,
            prefs: host.prefs,
            alarms: host.alarms,
            now: () => host.clock,
            onEvents: host.write,
          ),
        ),
      ),
    ),
  );
}

/// Pumps the flow over [host] on a phone-sized surface.
Future<void> open(
  WidgetTester tester,
  Host host, {
  double width = 360,
  double height = 780,
  double scale = 1,
  Palette? palette,
}) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = Size(width * 2, height * 2);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    flow(host, width: width, scale: scale, palette: palette),
  );
  await tester.pump();
}

/// Unmounts the flow, so its one-second tick stops before the test ends.
Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
}

/// Taps the control labeled [label], scrolling it on screen first.
Future<void> tapLabel(WidgetTester tester, String label) async {
  final f = find.bySemanticsLabel(label);
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first, warnIfMissed: false);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Taps the text [text], or the [last] of several.
Future<void> tapText(
  WidgetTester tester,
  String text, {
  bool last = false,
}) async {
  final all = find.text(text, findRichText: true);
  final f = last ? all.last : all.first;
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f, warnIfMissed: false);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Waits out the 400 ms write guard on a real clock, so the next tap on a
/// writing control counts.
Future<void> guard(WidgetTester tester) => tester.runAsync(
  () => Future<void>.delayed(const Duration(milliseconds: 410)),
);

/// Taps the writing control labeled [label] and waits out its guard.
Future<void> tapWrite(WidgetTester tester, String label) async {
  await guard(tester);
  await tapLabel(tester, label);
}

/// Types [text] into the number field labeled [label].
Future<void> type(WidgetTester tester, String label, String text) async {
  final f = find.descendant(
    of: find.bySemanticsLabel(label),
    matching: find.byType(EditableText),
  );
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.enterText(f.first, text);
  await tester.pump();
}
