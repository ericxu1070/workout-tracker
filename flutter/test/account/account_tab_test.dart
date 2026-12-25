import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/account_tab.dart';
import 'package:repsilon/account/account_ui.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/social.dart';
import 'package:repsilon/engine/norms.dart';
import 'package:repsilon/engine/programs.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/body_weight.dart';
import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/strength_ui/rated.dart';

import '../history/fixtures.dart' show app, now;

SessionRecord workout(int daysAgo, Map<String, int> singles) {
  final program = Programs.all.first;
  final id = 's$daysAgo';
  return SessionRecord(
    id,
    program,
    program.days.first,
    now.minusDays(daysAgo),
    3600,
    [
      for (final (i, MapEntry(:key, :value)) in singles.entries.indexed)
        SetLogged(
          sessionId: id,
          exercise: key,
          tier: 't1',
          stage: '',
          setIndex: i,
          targetReps: 1,
          actualReps: 1,
          targetWeight: value,
          weight: value,
          amrap: false,
          maxAttempt: true,
        ),
    ],
  );
}

AppState log(Map<int, Map<String, int>> byDaysAgo) => AppState(
  bodyWeights: {'w': BodyWeight('w', now, 177)},
  sessions: [
    for (final d in byDaysAgo.keys.toList()..sort((a, b) => b - a))
      workout(d, byDaysAgo[d]!),
  ],
);

const all = {'squat': 265, 'bench': 205, 'deadlift': 345};
const less = {'squat': 245, 'bench': 205, 'deadlift': 345};

FriendLift friendLift(String exercise, int daysAgo, int e1rm) => FriendLift(
  'jo',
  's$daysAgo',
  exercise,
  exercise,
  now.minusDays(daysAgo),
  e1rm,
);

const passes = <GymPass>[
  (
    id: 'a',
    gym: 'Harbor Barbell Club',
    number: 'HBC-0042-7781',
    format: PassFormat.code128,
  ),
  (
    id: 'b',
    gym: 'Granite Climbing',
    number: 'CLIMB-118',
    format: PassFormat.qr,
  ),
];

const signedIn = AccountUi(
  signedIn: true,
  name: 'Sam Rivera',
  email: 'sam@example.com',
  backup: BackupState.expired,
);

final friends = <FriendCompare>[
  (id: 'jo', name: 'Jo Park', lifts: [friendLift('squat', 1, 285)]),
  (id: 'max', name: 'Max Olsen', lifts: [friendLift('squat', 1, 230)]),
];

Future<PassStore> storeOf(List<GymPass> passes) async {
  final store = PassStore(MemoryStore());
  for (final p in passes) {
    await store.save(p);
  }
  return store;
}

Widget tab(
  PassStore store, {
  AppState? state,
  AccountUi ui = signedIn,
  List<FriendCompare>? friends,
  int photos = 12,
  int hidden = 3,
  ValueChanged<GymPass>? onPass,
}) => AccountTab(
  ui: ui,
  onAccount: () {},
  state: state ?? log({100: less, 2: all}),
  female: false,
  birthYear: 1998,
  today: now.date,
  onLift: (_) {},
  onStrength: () {},
  friends: friends,
  onFriend: (_) {},
  onCompare: () {},
  passes: store.passes,
  lastPass: store.lastId,
  onPassShown: store.shown,
  onPass: onPass ?? (_) {},
  onPasses: () {},
  onAddPass: () {},
  photos: photos,
  hiddenPhotos: hidden,
  onPhotos: () {},
);

void main() {
  group('earlierTotal', () {
    ({int lb, Day day})? of(Map<int, Map<String, int>> l) =>
        earlierTotal(log(l), now.date);

    test('is the total 90 days ago when there was one', () {
      expect(of({100: less, 2: all}), (lb: 795, day: now.date.minusDays(90)));
    });

    test('is the first total inside the 90 days otherwise', () {
      expect(
        of({
          60: {'squat': 225},
          40: less,
          2: all,
        }),
        (lb: 795, day: now.date.minusDays(40)),
      );
    });

    test('waits for all three lifts', () {
      expect(
        of({
          40: {'squat': 225, 'bench': 185},
          30: {'deadlift': 300},
          2: all,
        }),
        (lb: 710, day: now.date.minusDays(30)),
      );
    });

    test('is null when the latest workout made the first total', () {
      expect(of({2: all}), isNull);
      expect(of({}), isNull);
      expect(
        of({
          2: {'squat': 225},
        }),
        isNull,
      );
    });
  });

  test('changeLine says which way the total went', () {
    final then = (lb: 795, day: now.date.minusDays(90));
    expect(changeLine(815, then, now.date), startsWith('Up 20 lb since '));
    expect(changeLine(790, then, now.date), startsWith('Down 5 lb since '));
    expect(changeLine(795, then, now.date), startsWith('No change since '));
  });

  test('friendNumber is the best of the 90 days up to the last workout', () {
    final squat = NormLift.lifts.first;
    int? of(List<FriendLift> l) => friendNumber(squat, l);
    expect(
      of([
        friendLift('squat', 200, 315),
        friendLift('squat', 80, 285),
        friendLift('squat', 10, 275),
        friendLift('bench', 1, 400),
      ]),
      285,
    );
    expect(
      of([friendLift('squat', 241, 315), friendLift('squat', 150, 265)]),
      265,
    );
    expect(of([friendLift('bench', 1, 400)]), isNull);
    expect(of([]), isNull);
  });

  test('lastId follows what is shown, and a removed pass', () async {
    final store = await storeOf(passes);
    expect(store.lastId.value, 'a');
    await store.shown('b');
    expect(store.lastId.value, 'b');
    await store.remove('b');
    expect(store.lastId.value, 'a');
  });

  test('reload follows a pass the lock screen turned to', () async {
    final prefs = MemoryStore();
    final store = PassStore(prefs);
    for (final p in passes) {
      await store.save(p);
    }
    expect(store.lastId.value, 'a');
    await prefs.put('last', 'b');
    await store.reload();
    expect(store.lastId.value, 'b');
  });

  testWidgets('the page opens on the pass shown last, and a swipe or the full '
      'screen moves it', (tester) async {
    final store = await storeOf(passes);
    await store.shown('b');
    GymPass? opened;
    await tester.pumpWidget(app(tab(store, onPass: (p) => opened = p)));
    await tester.pumpAndSettle();
    expect(find.text('Granite Climbing'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(300, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('Harbor Barbell Club'), findsOneWidget);
    expect(store.last!.id, 'a');

    await store.shown('b');
    await tester.pumpAndSettle();
    expect(find.text('2 of 2'), findsOneWidget);
    await tester.tap(find.byType(PageView));
    expect(opened!.id, 'b');
  });

  testWidgets('no picture shows on Account, only the count', (tester) async {
    await tester.pumpWidget(app(tab(await storeOf(passes))));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Progress photos'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('12 photos, 3 need access'), findsOneWidget);
    expect(find.byType(Image, skipOffstage: false), findsNothing);
    expect(find.byType(LatestPhoto, skipOffstage: false), findsNothing);
  });

  testWidgets('picking a friend changes the numbers', (tester) async {
    await tester.pumpWidget(
      app(Overlay.wrap(child: tab(await storeOf([]), friends: friends))),
    );
    await tester.pumpAndSettle();
    expect(find.text('285 lb'), findsOneWidget);
    expect(find.text('None'), findsNWidgets(2));
    expect(find.text('0 lb'), findsNothing);
    expect(find.textContaining('percentile'), findsOneWidget);
    await tester.ensureVisible(find.text('Jo Park').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jo Park').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Max Olsen').last);
    await tester.pumpAndSettle();
    expect(find.text('230 lb'), findsOneWidget);
    expect(find.text('285 lb'), findsNothing);
  });

  for (final (name, history) in [
    (
      'a stopped lift',
      {
        150: {'deadlift': 345},
        2: {'squat': 265, 'bench': 205},
      },
    ),
    ('a layoff', {150: all}),
  ]) {
    testWidgets('$name reads the same for you and a friend', (tester) async {
      await tester.pumpWidget(
        app(
          tab(
            await storeOf([]),
            state: log(history),
            friends: [
              (
                id: 'jo',
                name: 'Jo Park',
                lifts: [
                  for (final MapEntry(key: day, value: lifts)
                      in history.entries)
                    for (final MapEntry(:key, :value) in lifts.entries)
                      friendLift(key, day, value),
                ],
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final lb in all.values) {
        expect(find.text('$lb lb'), findsNWidgets(2));
      }
      expect(find.text('None'), findsNothing);
      expect(find.textContaining('in the last'), findsNothing);
    });
  }
}
