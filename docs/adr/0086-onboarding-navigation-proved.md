# 86. The setup's steps and the back stack are proved in Lean and replayed against the code

Status: Accepted. Flutter port (W11-E, Eric 2026-12-16). Extends ADR 73's `Nav` area; amends its note that no scrollable uses a `PageStorageKey`.

## Context

W11-E made the first-run setup one question a screen (ADR 78), with a step that can hold several screens (Your days). Eric asked that Back keep every answer, that a kill resume where it stood (ADR 29), and that the navigation be proved as ADRs 73 and 76 prove theirs: "back after push restores the previous screen and its state", "Back never skips a step", "Leave keeps every answer", and "`next(from)` moves once".

## Decision

- **Model.** `proofs/RepsilonProofs/Nav/Onboarding.lean` (namespace `Repsilon.Nav.Setup`) states the steps, the names a kill resumes as done (`cut`), a position (step and screen), the step log's marks, and `next`, `back`, `leave`, `answer` and `resume` as `Onboarding` in `flutter/lib/onboarding/onboarding.dart` runs them. A second model, `Frame` (screen, scroll, filter, typed text) and `Stack`, states the app's back stack. 20 theorems, no `sorry`, no axiom beyond `propext`, `Classical.choice` and `Quot.sound`, no `native_decide`:
  - `next_moves_once`, `next_moves_one_screen`: a `next` from the step shown moves one screen; one from any other step (a second tap on a button already sliding away) changes nothing.
  - `back_never_skips`, `back_on_the_first_screen_stays`, `back_after_next_returns`: Back goes to the screen before, the last screen of the step before, or stays on the first screen; Back after a `next` returns to where it was.
  - `leave_keeps_every_answer`, `next_keeps_every_answer`, `back_keeps_every_answer`, `leave_ends_setup`: no move changes an answer; Leave ends the setup.
  - `resume_lands_on_its_step`, `cut_steps_resume_done`, `resume_restarts_unknown`: a saved step resumes on it, a cut step (`Look`, `Body`, `BodyWeight`, `Reminders`) resumes as done, any other name restarts (ADR 29).
  - `back_after_push_restores`, `back_twice_after_two_pushes`, `edits_above_keep_the_screen_below`, `back_keeps_the_root`, `back_drops_one_screen`: Back after a push restores the screen below with its scroll, filter and typed text, also after two pushes and after edits on the screen above.
  - `one_le_scr`, `go_pos`, `go_answers`: lemmas.
- **Ties** (ADR 73's kinds), each in `flutter/test/proofs/setup_test.dart` unless named:

  | Claim | Tie | Flipped | The tie's failure |
  |---|---|---|---|
  | The step list and the cut names | C: `Onboarding.steps` names and `Onboarding.cut` against `proofs/vectors/setup.json`, both ways | | |
  | Resume | V: 14 saved names through `Onboarding.resume` | | |
  | Next, a stale next, skip, Back, Leave, resume and the step log's marks | V: 4,144 walks (two screen layouts, one screen a step and three screens on Your days, from each of the 8 steps, every word of up to 3 moves) through the real `Onboarding` and `StepLog` | `back()` to land on the step before's first screen, not its last | `at location ['at'][1] is <0> instead of <2>` |
  | Back after push restores scroll, filter and typed text | E: `flutter/test/app/back_stack_test.dart` (nav.back-stack): Exercises with a muscle filter, a search and a scroll, then a lift and its Strength page pushed, then Back twice | | |
  | Back at every setup step keeps its answers and its scroll | E: `flutter/test/onboarding/onboarding_test.dart` (onboarding.back, onboarding.leave, the resume test) | | |

- **Each setup screen keeps its scroll by key.** The setup shows one step at a time, so a step's scrollable leaves the tree when the next one slides in. Its page carries `PageStorageKey((step, screen))`, and Back restores the scroll the step had. This is the one `PageStorageKey` in the app; every other scrollable still keeps its place by staying alive (ADR 73).
- **Model only.** The slide between steps, the account step's network calls and what Your days' screens hold are not modeled: the model counts a step's screens, and the app counts Your days' as `DayPlanner.screens`, which grows and shrinks as muscles are picked. Your days' edits made before a kill are lost: the setup resumes on its first screen.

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
