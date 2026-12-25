import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/pages.dart';
import 'package:repsilon/engine/program.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/commands.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/store.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/platform/fake_alarms.dart';
import 'package:repsilon/settings/prefs.dart' hide Tint;
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/settings_ui/settings_nav.dart';
import 'package:repsilon/ui/theme.dart';

import '../workout/harness.dart' show AndroidTextScaler;

/// Monday morning, where every settings test's clock starts.
final monday = Stamp(Day(2030, 3, 11), 9 * 3600, -7 * 3600);

final _at = Stamp(Day(2030, 1, 1), 0, 0);

/// [events] as log lines with the sequence and time left out, so two lists
/// compare by what they would write.
List<String> lines(List<Event> events) => [
  for (final e in events) LogCodec.encode(Entry(0, _at, e)),
];

/// [build]'s events folded, one batch at a time, from an empty log.
AppState fold(List<List<Event> Function(AppState)> build) {
  var state = AppState();
  var seq = 0;
  for (final b in build) {
    for (final e in b(state)) {
      state = state.apply(Entry(++seq, monday, e));
    }
  }
  return state;
}

/// The synthetic log every settings test and still starts from: GZCLP from
/// four 5RMs, the first two days' T3s at 60 lb, and a split copied from
/// Push, pull, legs.
List<List<Event> Function(AppState)> fixture({bool split = true}) => [
  (_) => Commands.setup({
    Lift.squat: 225,
    Lift.bench: 155,
    Lift.deadlift: 275,
    Lift.ohp: 105,
  }, 'gzclp'),
  for (final i in [0, 1])
    (s) {
      final out = <Event>[];
      var t = s;
      for (final ex in t.exercisesOf(t.program.days[i])) {
        if (ex.weight != null) continue;
        final e = Commands.startingWeight(t, ex, 60);
        out.addAll(e);
        for (final x in e) {
          t = t.apply(Entry(0, monday, x));
        }
      }
      return out;
    },
  if (split) (s) => Commands.copySplit(s, 'ppl', 'My push, pull, legs'),
];

/// The app's side of Settings: a log in memory over [store], settings over
/// [prefStore], fake alarms, a clock that moves only when told, and a
/// time picker that answers [picked].
final class Host {
  Host({
    List<List<Event> Function(AppState)>? build,
    PrefStore? prefStore,
    bool allowed = true,
    AccountSlot? account,
  }) : prefStore = prefStore ?? MemoryStore(),
       alarms = FakeAlarms(allowed: allowed) {
    var state = AppState();
    final out = StringBuffer();
    var seq = 0;
    for (final b in build ?? fixture()) {
      for (final e in b(state)) {
        final entry = Entry(++seq, monday, e);
        state = state.apply(entry);
        out.writeln(LogCodec.encode(entry));
      }
    }
    store = Store(javaUtf8(out.toString()));
    model = AppModel(
      store,
      prefs: Prefs(this.prefStore),
      alarms: alarms,
      clock: () => monday,
      offsetOf: (_) => monday.offset,
    );
    _seen = logLines(store.bytes).length;
    pages = Pages(model, (_) => throw UnimplementedError());
    nav = SettingsNav(
      model,
      pages.settings.push,
      account: account,
      pickTime: (_) async => switch (picked) {
        final m? => (hour: m ~/ 60, minute: m % 60),
        null => null,
      },
    );
  }

  final PrefStore prefStore;
  final FakeAlarms alarms;
  late final Store store;
  late final AppModel model;
  late final Pages pages;
  late final SettingsNav nav;
  int? picked;
  late int _seen;

  /// The lines written since the last call, with sequence and time left
  /// out.
  List<String> written() {
    final all = logLines(store.bytes);
    final fresh = all.skip(_seen).toList();
    _seen = all.length;
    return [
      for (final l in fresh)
        if (LogCodec.decode(l) case final e?) ...lines([e.event]),
    ];
  }
}

/// [host]'s app in [palette], [width] wide at [scale] text, with an empty
/// page under the ones pushed.
Widget app(
  Host host, {
  Palette? palette,
  double width = 360,
  double scale = 1,
  WidgetBuilder? page,
}) {
  final p = palette ?? Palettes.of(true, Tint.blue);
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
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    ),
    home: ColoredBox(
      color: p.bg,
      child: page == null
          ? const SizedBox.expand()
          : ListenableBuilder(
              listenable: host.model,
              builder: (context, _) => page(context),
            ),
    ),
  );
}

/// The context of the page under the pushed ones.
BuildContext home(WidgetTester tester) =>
    tester.element(find.byType(SizedBox).first);

/// Pumps [host]'s app [width] wide on a [height] dp surface, then opens a
/// page through [go] and lets it slide in.
Future<void> open(
  WidgetTester tester,
  Host host,
  Future<void> Function(BuildContext context, SettingsNav nav) go, {
  double width = 360,
  double height = 800,
  double scale = 1,
  Palette? palette,
}) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = Size(width * 2, height * 2);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    app(host, width: width, scale: scale, palette: palette),
  );
  final context = tester.element(find.byType(ColoredBox).last);
  go(context, host.nav);
  await settle(tester);
}

/// Lets slides, sheets and writes finish.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

/// Taps the control labeled [label], scrolling it on screen first.
Future<void> tapLabel(WidgetTester tester, String label) async {
  final f = find.bySemanticsLabel(label);
  await tester.ensureVisible(f.last);
  await tester.pump();
  await tester.tap(f.last, warnIfMissed: false);
  await settle(tester);
}

/// Taps the text [text], the last one shown when several are, scrolling a
/// lazy list down to it first when it is not built yet.
Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text, findRichText: true);
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(f.last);
  await tester.pump();
  await tester.tap(f.last, warnIfMissed: false);
  await settle(tester);
}

/// Waits out the 400 ms write guard on a real clock.
Future<void> guard(WidgetTester tester) => tester.runAsync(
  () => Future<void>.delayed(const Duration(milliseconds: 410)),
);

/// Grows the surface to the page's whole scroll height.
Future<void> whole(WidgetTester tester, double width) async {
  final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
  final tall = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  tester.view.physicalSize = Size(
    width * tester.view.devicePixelRatio,
    (tall + scroll.position.maxScrollExtent) * tester.view.devicePixelRatio,
  );
  await settle(tester);
}
