import 'package:repsilon/ui/components.dart' show NumberField;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/settings/prefs.dart' hide Tint;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/ui/celebration.dart';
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
  final celebrations = Celebrations();
  List<Stamp> meals = const [];
  String? _keptOpen;
  int _seq = 0;

  /// `AppModel.stillLifting` over this log and clock.
  Stamp? stillLifting() {
    final a = state.active;
    if (a == null || a.id == _keptOpen) return null;
    final last = a.sets.isEmpty
        ? a.startedAt
        : a.sets.values.map((s) => s.ts).reduce((x, y) => x.isAfter(y) ? x : y);
    return Stamp.secondsBetween(last, clock) > stillLiftingAfterSec
        ? last
        : null;
  }

  void keepGoing() {
    _keptOpen = state.active?.id;
    notifyListeners();
  }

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

/// [child] over [host]'s celebrations in [palette], [width] wide at [scale]
/// text, rebuilt whenever [host] changes.
Widget page(
  Host host,
  WidgetBuilder child, {
  Palette? palette,
  double width = 360,
  double scale = 1,
  bool still = false,
}) {
  final p = palette ?? Palettes.of(true, Tint.iris);
  return WidgetsApp(
    color: p.accent,
    debugShowCheckedModeBanner: false,
    pageRouteBuilder: <T>(RouteSettings s, WidgetBuilder b) =>
        PageRouteBuilder<T>(settings: s, pageBuilder: (c, _, _) => b(c)),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: AndroidTextScaler(scale)),
      child: RepsilonTheme(
        palette: p,
        child: DefaultTextStyle(
          style: TextStyles.body.copyWith(color: p.fg),
          child: CelebrationScope(
            celebrations: host.celebrations,
            child: Stack(
              fit: StackFit.expand,
              children: [
                child!,
                Positioned.fill(
                  child: CelebrationOverlay(
                    celebrations: host.celebrations,
                    still: still,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    home: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        height: double.infinity,
        child: ListenableBuilder(listenable: host, builder: (c, _) => child(c)),
      ),
    ),
  );
}

/// The flow over [host] in [palette], [width] wide at [scale] text,
/// starting the next workout as it opens when [start].
Widget flow(
  Host host, {
  Palette? palette,
  double width = 360,
  double scale = 1,
  bool still = false,
  bool start = false,
}) => page(
  host,
  (context) => WorkoutFlow(
    state: host.state,
    prefs: host.prefs,
    alarms: host.alarms,
    now: () => host.clock,
    onEvents: host.write,
    stillLifting: host.stillLifting,
    onKeepGoing: host.keepGoing,
    start: start,
  ),
  palette: palette,
  width: width,
  scale: scale,
  still: still,
);

/// Pumps the flow over [host] on a phone-sized surface.
Future<void> open(
  WidgetTester tester,
  Host host, {
  double width = 360,
  double height = 780,
  double scale = 1,
  Palette? palette,
  bool still = false,
  bool start = false,
}) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = Size(width * 2, height * 2);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    flow(
      host,
      width: width,
      scale: scale,
      palette: palette,
      still: still,
      start: start,
    ),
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

/// Answers the effort check with Good where a first set of a new lift
/// asked it (ADR 88), so the weight stays as it was.
Future<void> answerEffort(WidgetTester tester) async {
  if (find.text('How was that set?', findRichText: true).evaluate().isEmpty) {
    return;
  }
  await answer(tester, 'Good');
}

/// Answers the effort check or the buzz question with [text], after the second
/// in which they take no tap.
Future<void> answer(WidgetTester tester, String text) async {
  await tester.pump(const Duration(seconds: 1));
  await tapText(tester, text, last: true);
}

/// Taps the writing control labeled [label] and waits out its guard.
Future<void> tapWrite(WidgetTester tester, String label) async {
  await guard(tester);
  await tapLabel(tester, label);
}

/// The number field labeled [label].
Finder field(String label) =>
    find.byWidgetPredicate((w) => w is NumberField && w.label == label);

/// Drags the number labeled [label] by [stops], up for more, after a [hold]
/// where a swipe scrolls the page instead.
Future<void> turn(
  WidgetTester tester,
  String label,
  int stops, {
  bool hold = false,
}) async {
  await tester.ensureVisible(field(label));
  await tester.pump();
  final g = await tester.startGesture(tester.getCenter(field(label)));
  await tester.pump(Duration(milliseconds: hold ? 250 : 10));
  final up = -stops.sign * 1.0;
  if (!hold) await g.moveBy(Offset(0, up * 9));
  for (var i = 0; i < stops.abs() * 6; i++) {
    await g.moveBy(Offset(0, up * 4));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 200));
  await g.up();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

/// Types [text] into the field labeled [label], opening its number pad where
/// the number turns.
Future<void> type(WidgetTester tester, String label, String text) async {
  Finder field() => find.descendant(
    of: find.bySemanticsLabel(label),
    matching: find.byType(EditableText),
  );
  if (field().evaluate().isEmpty) await tapLabel(tester, label);
  await tester.ensureVisible(field().first);
  await tester.pump();
  await tester.enterText(field().first, text);
  await tester.pump();
}

/// Grows the surface to the page's whole scroll height, so every row of a
/// workout screen shows above its pinned bar.
Future<void> whole(WidgetTester tester, double width) async {
  final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
  final tall = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  tester.view.physicalSize = Size(
    width * tester.view.devicePixelRatio,
    (tall + scroll.position.maxScrollExtent) * tester.view.devicePixelRatio,
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Draws shadows, as the device does, for this test only.
void shadows() {
  debugDisableShadows = false;
  addTearDown(() => debugDisableShadows = true);
}

/// Android 14's nonlinear font scaling, from AOSP's FontScaleConverterFactory
/// tables: what Flutter's SystemTextScaler applies on the phone, and what
/// Compose applied in Kotlin's SetRowCheckTest. Past Android's 200% it scales
/// every size alike, as iOS does up to its largest, 310%.
final class AndroidTextScaler extends TextScaler {
  const AndroidTextScaler(this.textScaleFactor);

  @override
  final double textScaleFactor;

  static const _sp = [8.0, 10.0, 12.0, 14.0, 18.0, 20.0, 24.0, 30.0, 100.0];
  static final _dp = {
    1.15: [9.2, 11.5, 13.8, 16.4, 19.8, 21.8, 25.2, 30.0, 100.0],
    1.3: [10.4, 13.0, 15.6, 18.8, 21.6, 23.6, 26.4, 30.0, 100.0],
    1.5: [12.0, 15.0, 18.0, 22.0, 24.0, 26.0, 28.0, 30.0, 100.0],
    1.8: [14.4, 18.0, 21.6, 24.4, 27.6, 30.8, 32.8, 34.8, 100.0],
    2.0: [16.0, 20.0, 24.0, 26.0, 30.0, 34.0, 36.0, 38.0, 100.0],
  };

  @override
  double scale(double fontSize) {
    if (textScaleFactor > 2) return fontSize * textScaleFactor;
    final dp = _dp[textScaleFactor];
    if (dp == null) {
      assert(textScaleFactor == 1, 'no Android table for $textScaleFactor');
      return fontSize * textScaleFactor;
    }
    if (fontSize >= _sp.last) return fontSize;
    var i = 0;
    while (fontSize > _sp[i]) {
      i++;
    }
    final (s0, d0) = i == 0 ? (0.0, 0.0) : (_sp[i - 1], dp[i - 1]);
    return d0 + (dp[i] - d0) * (fontSize - s0) / (_sp[i] - s0);
  }

  @override
  TextScaler clamp({
    double minScaleFactor = 0,
    double maxScaleFactor = double.infinity,
  }) => this;

  @override
  bool operator ==(Object other) =>
      other is AndroidTextScaler && other.textScaleFactor == textScaleFactor;

  @override
  int get hashCode => textScaleFactor.hashCode;
}

String shownNumber(WidgetTester tester, String label) {
  final f = tester.widget<NumberField>(
    find.byWidgetPredicate((w) => w is NumberField && w.label == label),
  );
  return f.value.isEmpty ? f.placeholder : f.value;
}
