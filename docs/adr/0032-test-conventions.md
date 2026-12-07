# 32. Test conventions for Robolectric, Compose and the local stack

Status: Accepted

## Context

Most tests run under Robolectric with Compose's test rule and a paused clock; some run against a local Supabase stack. Several platform quirks shape how they are written.

## Decision

- A Compose rule takes one `setContent`, so each screenshot is its own test. Screenshots render with `LocalInspectionMode` on, because without a test clock the library's looping figures would keep a render from ever going idle. Glass shots use Loaded motion, as shipped; solid looks use Performance. Sheets in the shared shot render solid because nothing records a backdrop there, so the blur gets its own shot.
- Clocks: where a figure draws every frame (the stretch player, the exercise viewer), the test turns off `autoAdvance` and steps time by hand. Writes made off the UI's own handlers reach the paused clock only after `Snapshot.sendApplyNotifications()`. Syncs on the model's io thread are flushed by running an empty task on that executor.
- Interaction quirks: some buttons take a raw touch (down and up), not a click action. Scroll the button, not its label, or the button's lower edge stays cut off. The system folder picker cannot be driven, so restore is tested as the store reading the folder's log.
- Robolectric: the next test class may share a sandbox, so a test leaves no model behind. `GraphicsMode.NATIVE` is used where decoding must fail on a missing file, because the legacy shadow decodes any path. A fake `DocumentsProvider` must pass the parent as the "uri" extra and read the new document back from the result, as `DocumentsContract.createDocument` does.
- Local stack: tests skip when the stack is absent, but CI sets `LOCAL_STACK=required` so a broken setup step fails instead of skipping. The JDK's `HttpURLConnection` refuses PATCH, which Android's accepts, so PATCH goes through a helper and the emulator run covers the app's own. A log near the cap is seeded with 99,999 lines directly so the app's own upload crosses 100,000. The fake server's maps are read under its lock, and its refresh answer includes the user although the client must not need it. A phone on a fixed offset sends its `Etc/GMT` zone.
- The monkey test gives the tab bar and header switch their own share of events and mixes short and long gaps, so some events land mid-animation.
- The demo log rates RPE on last sets only, rising near failure; a stretch's time is its holds plus the player's get-ready count; it leaves out program switches, increment changes, remaps and bodyweight metadata, which would change what every screen shows.
- Expected values are worked from the rule a test pins, not copied from a run: an estimated max by Epley with reps in reserve (`load * (1 + (reps + rir) / 30)`, a single counting as lifted), the body weight in effect from the last weigh-in on or before the day, dates in the zone that owns them (the starter's for a challenge, the phone's for a log), and the desktop fixture's sets and minutes from `make_fixture.py`. The tests state the arithmetic in their names and assertions.

## Consequences

New UI tests follow these patterns or they flake or never idle.

## Code paths

- `app/src/test/java/dev/gzclp/tracker/account/AccountModelTest.kt`
- `app/src/test/java/dev/gzclp/tracker/account/ChallengesLocalStackTest.kt`
- `app/src/test/java/dev/gzclp/tracker/account/FakeSupabase.kt`
- `app/src/test/java/dev/gzclp/tracker/account/LocalStackTest.kt`
- `app/src/test/java/dev/gzclp/tracker/food/NutritionTest.kt`
- `app/src/test/java/dev/gzclp/tracker/sync/MirrorTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/Demo.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/DemoTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/LibraryTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/MealSheetTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/ScreenShots.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/AccountUiTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/CelebrationShots.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/CelebrationTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/MonkeyTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/OnboardingTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/StretchPlayerUiTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/SwipeShots.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/TabBarShots.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/WorkoutMenuShots.kt`
