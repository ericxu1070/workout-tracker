# 86. The setup's steps and the back stack are proved in Lean and replayed against the code

Status: Accepted. Flutter port (W11-E, Eric 2026-12-16). Extends ADR 73's `Nav` area; amends its note that no scrollable uses a `PageStorageKey`. Amended by W12-B (Eric, 2026-12-17): six steps, the names Your plan took in, a back mark, and Leave as a pause that Home's card reopens or dismisses.

## Context

W11-E made the first-run setup one question a screen (ADR 78), with a step that can hold several screens (Your days). Eric asked that Back keep every answer, that a kill resume where it stood (ADR 29), and that the navigation be proved as ADRs 73 and 76 prove theirs: "back after push restores the previous screen and its state", "Back never skips a step", "Leave keeps every answer", and "`next(from)` moves once".

## Decision

W12-B (Eric, 2026-12-17) changed the model with the flow (ADR 78): the steps are Account, Level, Goals, Time, Place, Program; `moved` (`Days`, `StartingWeights`, `Finish`) resume on Program; Back appends a `back` mark for the step it leaves; Leave keeps the step it left as `paused`, which `reopen` (Home's "Finish setup") opens at its first screen and `dismiss` (its "Not now") forgets; the last step's `next` ends the setup and clears `paused`. Place holds two screens at home, so the walks run over the layouts one screen a step and two on Place. Change workouts, Starting weights and Build your own are pushed screens over Your plan, which the `Stack` model's theorems cover.

- **Model.** `proofs/RepsilonProofs/Nav/Onboarding.lean` (namespace `Repsilon.Nav.Setup`) states the steps, the names a kill resumes as done (`cut`) and on Your plan (`moved`), a position (step and screen), the step log's marks, the step left (`paused`), and `next`, `back`, `leave`, `reopen`, `dismiss`, `answer` and `resume` as `Onboarding` in `flutter/lib/onboarding/onboarding.dart` runs them. A second model, `Frame` (screen, scroll, filter, typed text) and `Stack`, states the app's back stack. 26 theorems (20 before W12-B), no `sorry`, no axiom beyond `propext`, `Classical.choice` and `Quot.sound`, no `native_decide`:
  - `next_moves_once`, `next_moves_one_screen`: a `next` from the step shown moves one screen; one from any other step (a second tap on a button already sliding away) changes nothing.
  - `back_never_skips`, `back_on_the_first_screen_stays`, `back_after_next_returns`: Back goes to the screen before, the last screen of the step before, or stays on the first screen; Back after a `next` returns to where it was.
  - `leave_keeps_every_answer`, `next_keeps_every_answer`, `back_keeps_every_answer`, `reopen_keeps_every_answer`, `dismiss_keeps_every_answer`, `leave_ends_setup`: no move changes an answer; Leave ends the setup.
  - `back_is_marked` (W12-B): a Back that moves leaves a `back` mark for the step it left.
  - `reopen_after_leave_returns`, `dismiss_then_reopen_stays` (W12-B): Home's "Finish setup" opens the setup on the step it was left on; after "Not now" it opens nothing.
  - `resume_lands_on_its_step`, `cut_steps_resume_done`, `moved_steps_resume_on_the_plan`, `resume_restarts_unknown`: a saved step resumes on it, a cut step (`Look`, `Body`, `BodyWeight`, `Reminders`) resumes as done, a step Your plan took in (`Days`, `StartingWeights`, `Finish`) resumes on Your plan, any other name restarts (ADR 29).
  - `back_after_push_restores`, `back_twice_after_two_pushes`, `edits_above_keep_the_screen_below`, `back_keeps_the_root`, `back_drops_one_screen`: Back after a push restores the screen below with its scroll, filter and typed text, also after two pushes and after edits on the screen above.
  - `one_le_scr`, `go_pos`, `go_answers`: lemmas.
- **Ties** (ADR 73's kinds), each in `flutter/test/proofs/setup_test.dart` unless named:

  | Claim | Tie | Flipped | The tie's failure |
  |---|---|---|---|
  | The step list, the cut names and the moved names | C: `Onboarding.steps` names, `Onboarding.cut` and `Onboarding.moved` against `proofs/vectors/setup.json`, both ways | | |
  | Resume | V: 15 saved names through `Onboarding.resume` | | |
  | Next, a stale next, skip, Back, Leave, resume, reopen, dismiss, the step log's marks and the step left | V: 7,020 walks (two screen layouts, one screen a step and two screens on Place, from each of the 6 steps, every word of up to 3 moves) through the real `Onboarding` and `StepLog` | W11-E: `back()` to land on the step before's first screen, not its last. W12-B: `back()` writing no `back` mark | W11-E: `at location ['at'][1] is <0> instead of <2>`. W12-B: `at location ['log'][3][0] is 'Account' instead of 'Level'` |
  | Back after push restores scroll, filter and typed text | E: `flutter/test/app/back_stack_test.dart` (nav.back-stack): Exercises with a muscle filter, a search and a scroll, then a lift and its Strength page pushed, then Back twice | | |
  | Back at every setup step keeps its answers and its scroll | E: `flutter/test/onboarding/onboarding_test.dart` (onboarding.back, onboarding.leave, the resume test) | | |
  | Leave, Finish setup and Not now | E: `flutter/test/onboarding/onboarding_test.dart` (onboarding.leave: the card after a relaunch, reopened on the step left, put away) | | |

- **Each setup screen keeps its scroll by key.** The setup shows one step at a time, so a step's scrollable leaves the tree when the next one slides in. Its page carries `PageStorageKey((step, screen))`, and Back restores the scroll the step had. This is the one `PageStorageKey` in the app; every other scrollable still keeps its place by staying alive (ADR 73).
- **Model only.** The slide between steps, the account step's network calls and what Your days' screens hold are not modeled: the model counts a step's screens, and the app counts Your days' as `DayPlanner.screens`, which grows and shrinks as muscles are picked (W11-E; since W12-B Change workouts is a pushed screen with its own count). Change workouts' edits not yet kept when the app is killed are lost; once kept they are in the setup's own log (ADR 78).

## Consequences

- A change to the step order, the cut names, Back's landing or the step log's marks fails `setup_test.dart` until `Onboarding.lean`, its proofs and the regenerated `proofs/vectors/setup.json` agree.
- `proofs.yml` builds the module and regenerates the vectors as for ADR 73.

## Code paths

- `proofs/RepsilonProofs/Nav/Onboarding.lean`
- `proofs/RepsilonProofs.lean`
- `proofs/Vectors.lean`
- `proofs/vectors/setup.json`
- `flutter/lib/onboarding/onboarding.dart`
- `flutter/lib/onboarding/onboarding_screen.dart`
- `flutter/test/proofs/setup_test.dart`
- `flutter/test/app/back_stack_test.dart`
- `flutter/test/onboarding/onboarding_test.dart`
