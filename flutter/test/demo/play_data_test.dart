import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repsilon/account/gym_pass.dart';
import 'package:repsilon/account/progress_photos.dart';
import 'package:repsilon/app/app_model.dart';
import 'package:repsilon/app/mirror.dart' show filesChannel;
import 'package:repsilon/demo/play_data.dart';
import 'package:repsilon/demo/play_log.dart';
import 'package:repsilon/food/food_log.dart';
import 'package:repsilon/food/gallery.dart';
import 'package:repsilon/food_ui/photos.dart';

import '../log/digest.dart';

import 'package:repsilon/log/events.dart';
import 'package:repsilon/log/kotlin.dart';
import 'package:repsilon/log/app_state.dart';
import 'package:repsilon/log/stats.dart';
import 'package:repsilon/log/time.dart';
import 'package:repsilon/main.dart';
import 'package:repsilon/settings/prefs.dart';
import 'package:repsilon/settings/store.dart';
import 'package:repsilon/settings_ui/body_goal.dart';
import 'package:repsilon/ui/celebration.dart';

import '../account/keep_fixtures.dart' as keep;
import '../onboarding/harness.dart' show Rig, settle;
import '../stretch_ui/harness.dart' show FakeCoach;

const _fixtures = 'test/fixtures/logs';

/// The fixture's clock: a Wednesday evening, Pacific time.
final playNow = Stamp(Day(2026, 12, 16), 20 * 3600, -8 * 3600);

final _log = File('$_fixtures/play-log.jsonl');

List<String> playFixture() => logLines(_log.readAsBytesSync());

void main() {
  group('the gate', () {
    const builds = {
      'dev.gzclp.tracker': false,
      'dev.gzclp.tracker.flutter': false,
      'dev.gzclp.tracker.debug': true,
      'dev.gzclp.tracker.playtest': true,
      'dev.gzclp.repsilon': false,
      'dev.gzclp.repsilon.debug': true,
      'org.example.lifts': false,
      'org.example.lifts.debug': true,
      'org.example.lifts.playtest': true,
      null: false,
    };

    test('only the debug and playtest builds offer play data', () {
      for (final MapEntry(key: id, value: allowed) in builds.entries) {
        expect(playDataAllowed(id), allowed, reason: '$id');
      }
    });

    test('every build but the app in use keeps its photos in a folder of '
        'its own', () {
      expect(galleryRootOf('dev.gzclp.tracker'), 'Pictures/Repsilon');
      expect(galleryRootOf('dev.gzclp.tracker.flutter'), 'Pictures/Repsilon');
      expect(galleryRootOf('org.example.lifts'), 'Pictures/org.example.lifts');
      expect(
        galleryRootOf('org.example.lifts.debug'),
        'Pictures/org.example.lifts.debug',
      );
      for (final id in builds.keys.where(
        (id) => playDataAllowed(id) && id!.startsWith('dev.gzclp.'),
      )) {
        expect(galleryRootOf(id), 'Pictures/Repsilon Playtest');
        expect(
          Gallery(filesChannel, galleryRootOf(id)).meals,
          'Pictures/Repsilon Playtest/Meals',
        );
      }
      expect(const Gallery(filesChannel).body, bodyFolder);
    });

    for (final (id, android, ios) in [
      ('dev.gzclp.tracker', 'Movies/Repsilon', 'Pictures/Repsilon/Timelapses'),
      (
        'org.example.lifts',
        'Movies/org.example.lifts',
        'Pictures/org.example.lifts/Timelapses',
      ),
    ]) {
      testWidgets('$id saves its timelapses in a folder of its own', (_) async {
        expect(
          Gallery(filesChannel, galleryRootOf(id)).videos,
          defaultTargetPlatform == TargetPlatform.iOS ? ios : android,
        );
      }, variant: const TargetPlatformVariant({.android, .iOS}));
    }

    testWidgets('Progress photos names the folder this build keeps them in', (
      tester,
    ) async {
      await keep.screen(tester);
      final shelf = keep.Shelf().seeded();
      await tester.pumpWidget(
        keep.host(
          ProgressScreen(
            album: shelf.album,
            source: shelf.source,
            now: () => keep.now,
            takenAt: (_) async => null,
            onBack: () {},
            gallery: Gallery(filesChannel, playtestRoot),
          ),
        ),
      );
      await keep.settle(tester);
      await keep.openGroup(tester);
      await tester.tap(find.bySemanticsLabel('Edit'));
      await keep.settle(tester);
      expect(
        find.textContaining('under Pictures/Repsilon Playtest/Body and'),
        findsOneWidget,
      );
    });

    for (final offered in [false, true]) {
      testWidgets('the first setup step ${offered ? 'offers' : 'hides'} '
          'Load play data', (tester) async {
        final rig = Rig();
        final pass = PassStore(MemoryStore());
        tester.view
          ..devicePixelRatio = 2
          ..physicalSize = const Size(720, 1600);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          Repsilon(
            model: rig.model,
            account: rig.account,
            coachOf: (_) => FakeCoach(),
            celebrations: Celebrations(CelebrationPrefs(MemoryStore())),
            loadPlayData: offered
                ? () => loadPlayData(rig.model, pass: pass)
                : null,
          ),
        );
        await settle(tester);
        expect(find.text('Have a log already?'), findsOneWidget);
        expect(
          find.text('Load play data'),
          offered ? findsOneWidget : findsNothing,
        );
        if (!offered) return;
        await tester.tap(find.text('Load play data'));
        await tester.tap(find.text('Load play data'), warnIfMissed: false);
        await settle(tester);
        expect(rig.model.state.started, isTrue);
        expect(find.text('Have a log already?'), findsNothing);
        final bytes = await rig.model.bytes();
        expect(await loadPlayData(rig.model), isFalse);
        expect(await rig.model.bytes(), bytes);
        expect(pass.passes, hasLength(playPasses.length));
      });
    }
  });

  group('the fixture', () {
    test('is the play history at its clock', () {
      final lines = playLog(playNow);
      if (Platform.environment['PLAY_LOG_UPDATE'] == '1') {
        _log.writeAsStringSync('${lines.join('\n')}\n');
      }
      expect(lines, playFixture());
    });

    test('folds to the digest Kotlin prints for it', () {
      final kotlin = File('$_fixtures/play-log.digest.txt').readAsStringSync();
      expect(kotlin, startsWith('lines=${playFixture().length} '));
      expect(kotlin, contains(' undecodable=0\n'));
      expect(kotlin, isNot(contains('\nthrew')));
      expect(digest(playFixture(), playNow.date), kotlin);
    });

    test('charts no main lift under 70% of its best of the 8 weeks before', () {
      final state = AppState.fold([
        for (final l in playFixture()) ?LogCodec.decode(l),
      ]);
      for (final id in ['squat', 'bench', 'deadlift', 'ohp']) {
        final bests = recentBests(
          state.exerciseLogs().firstWhere((l) => l.id == id).bests,
        );
        for (final (i, b) in bests.indexed) {
          final since = b.at.date.minusDays(56);
          final before = [
            for (final p in bests.take(i))
              if (!p.at.date.isBefore(since)) p.e1rm,
          ];
          if (before.isEmpty) continue;
          expect(
            b.e1rm * 10,
            greaterThanOrEqualTo(before.reduce(math.max) * 7),
            reason: '$id on ${b.at.date}',
          );
        }
      }
    });

    test('uses every feature the log holds', () {
      final text = playFixture().join('\n');
      int count(String s) => s.allMatches(text).length;
      for (final s in [
        for (final mode in ['program', 'top', 'open', 'quick'])
          '"mode":"$mode"',
        '"type":"one_off"',
        '"kind":"stage_change"',
        '"kind":"reset"',
        '"kind":"manual_edit"',
        '"kind":"cycle_up"',
        '"type":"program_define"',
        '"type":"exercise_swap"',
        '"type":"set_clear"',
        '"type":"body_weight_clear"',
        '"type":"cardio_clear"',
        '"type":"cardio_start"',
        '"type":"stretch_routine_define"',
        '"routine":"after_workout"',
        '"type":"water"',
        '"type":"food_estimate"',
        '"seconds":',
        '"left":',
        '"added_lb":',
      ]) {
        expect(count(s), greaterThan(0), reason: s);
      }
      expect(
        RegExp(r'"type":"session_start"(?![^\n]*"mode")').hasMatch(text),
        isTrue,
        reason: 'a session with no mode, as the first versions wrote',
      );
      final days = {for (final l in playFixture()) LogCodec.decode(l)!.ts.date};
      expect(days, hasLength(greaterThan(300)));
    });
  });

  testWidgets('loads into an empty app once; loading again writes nothing', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final dir = Directory.systemTemp.createTempSync('play_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final model = AppModel.memory(playNow, const []);
      final meals = FoodLog(
        DirShelf(Directory('${dir.path}/food')),
        const CopyPhotoWriter(),
      );
      final album = PhotoAlbum(
        FoodLog(
          DirShelf(Directory('${dir.path}/progress')),
          const CopyPhotoWriter(),
        ),
        File('${dir.path}/progress/$categoriesFile'),
      );
      final pass = PassStore(MemoryStore());
      Future<bool> load() => loadPlayData(
        model,
        meals: meals,
        album: album,
        pass: pass,
        scratch: dir,
      );

      expect(
        await Future.wait([load(), load()]),
        unorderedEquals([true, false]),
      );
      final bytes = await model.bytes();
      expect(model.state.started, isTrue);
      expect(model.prefs.cardioGoalMin, 120);
      expect(model.prefs.bodyGoal, BodyGoal.stronger.name);
      expect(pass.passes.map((p) => p.gym), [
        for (final p in playPasses) p.gym,
      ]);
      expect(album.groups.map((g) => g.name), ['Front', 'Side']);
      for (final c in album.groups) {
        expect(album.of(c.id), hasLength(6));
      }
      final shot = meals.meals();
      expect(shot, isNotEmpty);
      expect(
        shot.every(
          (m) => model.state.foodEstimates.containsKey(
            m.file.uri.pathSegments.last,
          ),
        ),
        isTrue,
      );

      expect(await load(), isFalse);
      expect(await model.bytes(), bytes);
      expect(meals.meals(), hasLength(shot.length));
      expect(pass.passes, hasLength(playPasses.length));
    });
  });
}
