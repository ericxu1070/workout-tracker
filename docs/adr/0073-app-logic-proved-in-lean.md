# 73. The app's logic is proved in Lean and replayed against the code

Status: Accepted. Flutter port; the fold is also replayed through the Kotlin app. Findings F1 to F3 fixed in Dart (Eric 2026-12-16).

## Context

ADR 70 proved the science page's formulas and tied their constants to the Dart code. On 2026-12-15 Eric asked for the same of the rest of the app: "make lean proofs for all the app logic as well like pages, scrolling, design overlay everything and make sure it all makes sense". A proof about a Lean model says nothing about the app unless something fails when the two drift apart, so every model here is tied to the code it describes, and each tie was checked by breaking the code on purpose.

## Decision

- **One model, two uses.** Each area is a Lean definition written to mirror the Dart code, with theorems about it under `proofs/RepsilonProofs/` (`Fold`, `Program`, `Design`, `Daily`, `Overlay`, `Nav`, `Stretch`, `Scroll`; 188 theorems, no `sorry`, no axiom beyond `propext`, `Classical.choice` and `Quot.sound`, no `native_decide`). The same definitions compute test cases: `proofs/Vectors.lean` (`lake env lean --run Vectors.lean`, from `proofs/`) writes `proofs/vectors/*.json`, which are committed.
- **Three kinds of tie.** A definition counts as tied to the code only by one of these; one with none is "model only" and says so below.
  - **V (vectors):** a test feeds the Lean cases to the real code and expects the Lean answer (`flutter/test/proofs/*_test.dart`; the fold also through the Kotlin app, `LeanFoldVectorsTest.kt`).
  - **C (constants):** a test reads the Lean file and the code and checks the values both ways (`tokens_test.dart`, `daily_test.dart`, `contrast_pairs_test.dart`, with `lean_constants_test.dart` from ADR 70).
  - **E (existing test):** a test already in the suite asserts the property over its range, named in the table.
- **Each tie bites.** For every area one comparison or constant in the code was flipped, the tie test failed, and the change was reverted:

  | Area | Claims proved | Tie | Flipped | The tie test's failure |
  |---|---|---|---|---|
  | Log fold (`log/app_state.dart`, `log/deleted.dart`, `log/store.dart`; Kotlin `AppState.kt`, `Deleted.kt`) | Unreadable, unknown, torn and blank lines are skipped; unknown fields are ignored; a top or quick session's end whose start cannot be read changes nothing in its step, and a clock session's end never reads it; undoing a new set restores the state; a late clear drops only its set and keeps order; water and one-off lines touch nothing else; inserting a water line leaves the rest of the fold unchanged; the rotation returns after four days; `lastSeq` is the highest seq of every line whose seq reads; appending a line as the app does gives the reload of what it wrote (`append_is_refold`, `appended_is_reloaded`), and the seq it writes is the line's position (`appended_seq_is_position`) | V: 12,400 logs over session modes `program`, `open`, `top`, `quick`, none, one-off sets, water, late deletes, a session id used again and broken lines, folded from bytes in Dart and Kotlin (Kotlin's history only, see F1); and the 12,321 of them whose lines all decode, appended one line at a time through `Store.dispatch` against Lean's `appendAll`, then one more line, with backup sending every line | `deleted.dart` `e.seq > end` to `<`, and `Deleted.kt` the same; `SessionEnd`, or `ProgressionEvent`, dropped from the store's reload rule; `lastSeq` taken from the decoded lines only; `tryParse` back to `parse` on a session end's start | `gz` lost `squat/t1` in Dart, and in Kotlin at case 3297; `next` A1 instead of B1, or `gz` gained `squat/t1`, after a session id came back; `lastSeq` 6 instead of 7; `FormatException: Not a log time: nope` |
  | GZCLP progression and the 3-week cycle (`engine/program.dart`, `engine/cycle.dart`) | Stage stays in range; pass iff reps reach the scheme; a fail moves one stage; T1 at its last stage asks for a 5RM, T2 resets; T3 bumps iff the last set reaches 25; nothing logged changes nothing; a manual edit lands on the plates; the week stays in range and turns after three; weights never go negative; rest falls as reps rise | V: 2,200 progressions, 900 edits, 2,844 cycle steps, 480 weights, 61 rest lengths | `>=` to `>` in the pass rule; `week + 1` to `+ 2` | `['weight_increase', 105, 0, 90]` became `['stage_change', 100, 1, 90]`; week 1 became 2 |
  | Next workout (`AppState.nextDay`) | The rotation returns after four | V through the fold's `next` field | the day after advanced by 2 | `next` was A2 instead of B1 |
  | Stretch move timeline (`stretch/stretch_schedule.dart`) | The two sides split the hold and differ by at most a second; the total is ready plus holds plus the switch; spans are contiguous from 0; `spanAt` holds the moment; a paced hold has at least one rep; the count of 3, 2, 1 sits inside its hold | V: 242 moves (0 to 120 s, one- and two-sided) with spans, totals, `spanAt` at every edge and the spoken cues; 484 rep counts | countdown `>=` to `>` | the last second's "1" went missing |
  | Text and mark contrast (`ui/theme.dart`) | Every design pair meets its WCAG ratio, computed exactly over the reals | C: the 1,225 pairs equal both ways; V: each 8-bit channel's luminance lies in Lean's bounds | a gray from `0xFF65656A` to `0xFF75757A`; exponent 2.4 to 2.2 | the pair went missing from the proved set; channel 11 out of its bound |
  | Spacing, corners, type, tap targets (`ui/theme.dart`) | Spacing on a 4-point grid and rising; the corner ladder rising and matching `DESIGN.md`; the type ladder falling, weights 400, 600, 700, each line taller than its size; tap targets at least 44 | C both ways, and the corner radii against `DESIGN.md`'s table | `Space.md` 12 to 14 | the space ladder differs |
  | Meal groups and food day (`food/food_log.dart`) | Breakfast, lunch and dinner partition the hours; before 4:00 is last night's dinner and yesterday's food | V: 48 times | lunch `< 16` to `< 17` | 16:00 became lunch |
  | Notification ids (`Alarms.kt`, `Reminders.kt`) | Ids and habit codes are distinct | C both ways; every `notify` and `cancel` call goes through the table | `CARDIO(8)` to `(3)` | the table differs at CARDIO |
  | Sheets (`ui/sheets.dart`, `settings_ui/rows.dart`) | A let-go sheet closes past half or on a fast flick and never otherwise; the pulled band is monotone and bounded; the sheet host keeps showing its last sheet while it closes | V: 825 let-gos, 41 pulls, 364 host sequences | `> 0.5` to `>= 0.5`; the host's fallback swapped | false became true; the host showed the old sheet |
  | Shell tabs, the Track menu, Back and notification landings (`app/shell_nav.dart`, `main.dart`) | Back settles within two presses; an unclaimed Back from Home leaves the app; the Track menu closes before anything else; each notification lands on one tab | V: every sequence of up to four steps (1,555) and every notification action | `claimsBack` `\|\|` to `&&` | `claimsBack` false instead of true |
  | Celebrations (`ui/celebration.dart`) | One plays at a time and the rest wait their turn; a milestone key is never queued twice; a lower milestone in the same run never replays; a played milestone never plays again; only 7 × 2^k days are milestones | V: 9,362 queue sequences from two saved states; milestone steps to 1,000 days | the replay guard `<=` to `<` | a second milestone was queued |
  | Undo bar (`history/deletes.dart`) | The newest undo shows; the bar lasts 8 s from its latest show; Undo and dismiss clear it; Undo applies only what shows, and each delete's undo applies at most once | V: 3,906 timed sequences through the real `Deletes` mixin and its timer | 8 s to 9 s | the bar still showed at 8 s |
  | Water (`log/water.dart`, the cup in `water/water_screen.dart`) | The goal is whole hundreds in 500 to 8,000 ml (ADR 70's `Water.lean`); expected intake is the share of the goal to the nearest ml, half up, and equals `(2mg + 840) / 1680` in whole numbers (`expected_intake_nearest_ml`, `expected_intake_in_whole_ml`); it lies in 0 to the goal for any wake time, including a day that wraps midnight; no reminder before waking, within the 500 ml threshold, or within 90 minutes of the last; a pour under 10% logs nothing, a pour logs at most the cup, and a fuller pour logs no less | V: 216 goals, 5,426 expected intakes, 1,152 reminder checks, 268 pours (`loggedPour`); E: every minute of 14 hours at every goal from 500 to 8,000 ml in steps of 100 against the whole-number form (`water_test.dart`) | `<` to `<=` on the 90 minutes; the 2 L activity cap removed; `>= 0.10` to `> 0.10`; the half added before rounding removed | true became false; 4,500 became 4,600; a 10% pour logged nothing; 30 became 29 |
  | Reminder times (`app/reminders.dart`) | Every time is after now, never now itself; times rise; at most one a day for two weeks; a logged date is quiet; 3:59 belongs to yesterday and fires on the next date, 4:00 to today | V: 350 cases at 0:00, 3:59, 4:00, the time itself and either side, replayed in a fixed zone and across the March 2030 spring-forward | `isAfter` to `!isBefore`; `< dayStartHour` to `<=` | both zones failed |
  | Scrolling (`desktop/dashboard.dart`, `account/gym_pass_ui.dart`, `home/year_chart.dart`) | A desk key's target stays in [0, max]; Home and End reach the ends; a step inside moves exactly and Down then Up comes back; only scroll keys scroll. The pass screen opens on a page that exists, on the chosen pass, at its first match. The year chart opens on today | V: 1,080 key cases on `scrollTarget` and `deskScroll`; 600 pass lists on `passPage`. E: `year_chart_test.dart` checks the chart starts at offset 0 of a reversed scroll | Space and Shift-Space swapped; `indexWhere` to `lastIndexWhere`; `reverse: true` removed | 100 became 0; page 1 instead of 0; the scroll ran right instead of left |
  | Keeping place across tabs | Home and Exercises keep their scroll (`shell_test.dart`, "tabs.kept"); Progress keeps its page and each page its scroll, Account its scroll (`keeps_place_test.dart`); a page keeps its scroll under a pushed one (`pages_route_test.dart`) | E | tabs built only while shown; History's pages not kept alive | the scroll came back at 0 |
  | Two-up rows (`ui/components.dart` `TwoUp`, `BesideOrUnder`) | Both children stay inside the box and never overlap; halves are equal with the gap between; stacked puts the primary on top; the trail ends at the edge; beside shares a centre line, and under sits a gap below. Beside does not keep the gap: lead and trail touch when they fill the line exactly (`beside_may_touch`), as in Kotlin's `BesideOrUnder` | V: 1,728 layouts through the render object | beside's `<= w` to `< w` | the lead moved off the centre line |

- **Model only.** The cup's fill and drain (`_FillDrain`) is modeled over any easing curve that stays in [0, 1] (`Daily/Cup.lean`): the level stays between empty and full, the drain starts where the fill ends, and the cup ends empty; it has no tie. The celebration's confetti has no model. The meal sheet's `ensureVisible` and History's `animateToPage` hand the framework the item and the page index unchanged.
- **What each model leaves out.** Reminder times cover the fixed-time path (fewer than three logged weigh-ins or stretches); the learned times, the meal slots and the water checks are covered by `reminders_test.dart` and the water vectors. The stretch cues cover still holds; a dynamic move's tones are not modeled. The Kotlin replay folds through `readLog` and `AppState.fold`, the steps `Store.load` takes, not through `Store` itself. The undo bar has no extracted reducer: its replay drives the real `Deletes` mixin.
- **Out of scope.** Font metrics and text layout, frame timing, platform plugins (alarms, camera, notifications), the JSON parser (Lean models lines by shape, not bytes), and Flutter's scroll physics and `ScrollPosition` clamping are the framework's or the platform's. The proofs are over the integers, rationals and reals and the app computes in doubles, so floating-point error is outside the proofs. Most vectors use values doubles hold exactly; where they do not (a weight of 180.2 lb), the replay matched exactly. The water pace, where an exhaustive sweep found F3, now computes in whole numbers. No scrollable uses a `PageStorageKey`: each keeps its place because its widget stays alive, which the E ties above check.
- **CI.** `ci.yml` runs every Flutter test on every pull request, the replays included, and its `test` job runs the Kotlin replay whenever a change reaches past `flutter/` and `docs/`. `proofs.yml` builds the proofs when `proofs/**` changes and then regenerates the vectors and fails if they differ from the committed ones, so a model and its cases cannot drift apart.
- **Changed on purpose, pinned from Dart.** As ADR 59 does for replayed cases: `oracle/cases/water_changed.json` holds the 238 of Kotlin's 1,500 water cases whose pace F3 changes, and `a_bad_time_on_a_session_it_names_stops_the_fold.changed-digest` beside the Kotlin digest of that trap holds the fold F2 now gives (`fold_test.dart` uses a trap's changed digest when there is one).
- **Extracted for the ties, behavior unchanged.** `ShellNav` (`app/shell_nav.dart`) from `main.dart`, `showInSlot` from the sheet host in `settings_ui/rows.dart`, `scrollTarget` and `deskScroll` from `desktop/dashboard.dart`, `passPage` from `account/gym_pass_ui.dart`, and `loggedPour` from `water/water_screen.dart`.

## Consequences

- A change to any tied rule fails its replay until the Lean model, its proofs and the regenerated vectors agree, and the `Proofs` job fails if the vectors were not regenerated.
- Three claims did not hold. Each was a skipped failing test; Eric had them fixed in Dart only (2026-12-16), and each test now runs and fails on the code before the fix:
  - **F1, fixed.** Once a finished session had a set deleted, a later line naming the same session id (a restart, a set, a progression) folded one way as it was appended and another on the next launch: on the old store, 109 of the 2,689 logs that use a session id again differed in `gz` (51), `sessions` (44), `active` (19) or `next` (6), and so did 1 of the other 9,632, a quick session whose end F2 skips and whose set is then deleted. Session ids are `s` and the start's epoch second, so in the app this needs a new session to start in the same second as an earlier one. The reload is canonical: Kotlin's fold from the lines gives the reload's history on every case, the F1 cases included (`LeanFoldVectorsTest.kt`). `Store.dispatch` now reloads whenever a line it appends is a set, a clear, an end or a progression naming a session that already ended, and Lean proves the appended state is then the reload of what the app wrote. Kotlin's `Store.kt` keeps the old rule.
  - **`lastSeq`, found with F1.** The fold took `lastSeq` from the lines that survive late deletes, so after a reload in the F1 case the next line repeated a dropped line's seq, and `Backup.sendable`, which needs each line's seq to be its position, stopped the backup there. `lastSeq` is bookkeeping, not history (lead, 2026-12-16): Lean and the Dart store (`Store._load`) now take it from every line whose seq reads, dropped and skipped lines included, so on a log the app wrote the next seq is always the line count (`appended_seq_is_position`; a foreign line whose seq is not its position still breaks that). `AppState.fold` and the oracle digest still count the surviving lines, as Kotlin does. Kotlin keeps the old `lastSeq`; on these vectors it differs on 152 of 12,400 logs, and the history matches on all but the one Kotlin throws on.
  - **F2, fixed.** A line whose inner time cannot be read (a weigh-in's `at`, a cardio session's or a top or quick session end's `started_at`, a session edit's) threw from the fold. The fold now gives such a line no effect where it would have read the time (`unreadable_start_skips_the_end`, for one step), and its seq still counts. It is not dropped like an unreadable line: a session end still counts as its session's end for the deletes after it, as every `session_end` does in both apps. The skip sits in the fold, not in `decode`, because a clock session's end never reads its `started_at`, and Kotlin folds such an end; dropping it in `decode` would change the history on a log Kotlin opens. Kotlin throws there (`OffsetDateTime.parse` in `AppState.kt`), so a log the Kotlin app opens holds no such line, and the port writes each of these times with `Stamp.format`, so neither app writes one. `fold_vectors_test.dart`.
  - **F3, fixed.** The water pace divided in doubles and truncated, so a share of the goal that is a whole number could come out 1 ml low: 77 minutes after waking with a 600 ml goal gave 54, not 55, in 216 of the 63,916 minute and goal pairs. It now rounds the exact share to the nearest ml, half up, in whole numbers, as the Lean model now states (it took the floor before). That moves more than the 216 pairs: 238 of Kotlin's 1,500 water cases change, pinned in `water_changed.json`; `oracle/parity.md` marks `water.ring` and `notif.water` changed (Eric 2026-12-16). Kotlin still truncates (`Water.kt`). `water_test.dart`.
- Not proved: that two sheets on one screen are never both open. Lift, Cardio, History and the photo screens hold each sheet's visibility in its own flag, so the claim has no single place to state it.
- Not yet covered: the + menu's layout (`app/track_menu.dart`) and the photo guide, which wait on their open pull requests.

## Choices for Eric

- Kotlin keeps two of the old behaviors, since its bugs are fixed only in the Flutter port: its appending path still folds a session id used again differently from its reload (F1), and its `lastSeq` still counts only the lines that survive late deletes, so on such a log it can write a repeated seq and stop its backup. The folded history is the same in both apps on every vector; only `lastSeq` differs.

## Code paths

- `proofs/Vectors.lean`
- `proofs/vectors/`
- `proofs/RepsilonProofs/Fold/Model.lean`
- `proofs/RepsilonProofs/Fold/Append.lean`
- `proofs/RepsilonProofs/Program/Model.lean`
- `proofs/RepsilonProofs/Stretch/Schedule.lean`
- `proofs/RepsilonProofs/Design/Contrast.lean`
- `proofs/RepsilonProofs/Design/Tokens.lean`
- `proofs/RepsilonProofs/Design/TwoUp.lean`
- `proofs/RepsilonProofs/Daily/Meals.lean`
- `proofs/RepsilonProofs/Daily/Notices.lean`
- `proofs/RepsilonProofs/Daily/Water.lean`
- `proofs/RepsilonProofs/Daily/Reminders.lean`
- `proofs/RepsilonProofs/Overlay/Sheets.lean`
- `proofs/RepsilonProofs/Overlay/Celebrations.lean`
- `proofs/RepsilonProofs/Overlay/Undo.lean`
- `proofs/RepsilonProofs/Nav/Shell.lean`
- `proofs/RepsilonProofs/Scroll/Desk.lean`
- `proofs/RepsilonProofs/Scroll/Pages.lean`
- `proofs/RepsilonProofs/Daily/Cup.lean`
- `flutter/lib/log/app_state.dart`
- `flutter/lib/log/deleted.dart`
- `flutter/lib/engine/program.dart`
- `flutter/lib/engine/cycle.dart`
- `flutter/lib/stretch/stretch_schedule.dart`
- `flutter/lib/ui/theme.dart`
- `flutter/lib/ui/sheets.dart`
- `flutter/lib/ui/celebration.dart`
- `flutter/lib/ui/components.dart`
- `flutter/lib/settings_ui/rows.dart`
- `flutter/lib/app/shell_nav.dart`
- `flutter/lib/main.dart`
- `flutter/lib/history/deletes.dart`
- `flutter/lib/history/history_screen.dart`
- `flutter/lib/food/food_log.dart`
- `flutter/lib/log/water.dart`
- `flutter/lib/app/reminders.dart`
- `flutter/lib/desktop/dashboard.dart`
- `flutter/lib/account/gym_pass_ui.dart`
- `flutter/lib/water/water_screen.dart`
- `flutter/lib/home/year_chart.dart`
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Alarms.kt`
- `flutter/test/proofs/`
- `flutter/test/app/keeps_place_test.dart`
- `app/src/test/java/dev/gzclp/tracker/log/LeanFoldVectorsTest.kt`
- `.github/workflows/proofs.yml`
