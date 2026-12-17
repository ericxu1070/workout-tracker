# 85. No line under a label explains it

Status: Accepted (Eric, 2026-12-16). Flutter port only.

## Context

Eric, after the Wave 10 build: "get rid of the expalainer text everywhere, so like the start from scratch button has some stuff beneath but the start from scratch is explainable enough, they see the options whenthey make the plan."

Most screens carried a second line under a heading, a row, an option or a button that only said again what the label said: "Counts toward your stats, never your program." under Quick log, "For this workout only" under Swap, a hint under each Start or log option, a line under each Account link, and footers on most Settings pages. Onboarding had the most ("What you train for.", "Two good places to start.").

## Decision

- **The rule.** A subtitle, helper line, caption or footer stays only when it does one of four things: it warns before data is lost or cannot be undone; it shows a number, date or state the label cannot ("Your body weight, 180.0 lb, counts as the load"); it is required for a permission, a privacy statement or a source citation; or it is the only line of an empty state, shortened to "No X yet". Every other such line is gone. `DESIGN.md` rule 13.
- **The components.** `EmptyState.body` is optional. The Start or log menu's options and the Account tab's links have no line under them. Where a line went, the spacing tokens close the gap.
- **The check.** `flutter/test/ui/no_explainers_test.dart` reads every file in `flutter/lib` and collects each string literal set as a second line: a `GroupFooter`, a `SheetTitle` or `EmptyState` `body`, a `StepFrame` `why`, a `CheckRow` `detail`, the Account rows' detail lines, and a `Txt` in footnote, subhead or caption type or in the secondary colors. A literal that is not in `flutter/test/ui/kept_lines.txt`, beside the test with its reason (`warn`, `value`, `required`, `empty`, or `label` for a heading or unit the scan also meets), fails it. It failed on the base for each example above.
- **What the check cannot catch.** A line built away from the widget (a const, a map, a function such as `backupLine`); a `Txt` literal with an interpolation in it (most are values); a line set in body type and the primary color; text painted on a canvas. A reviewer still reads those.
- **Behavior is unchanged.** No log line, setting or command changed; only strings and the layout around them.
- **The program builder is W11-A's.** Its lines (`settings_ui/program_builder.dart` and the New program sheet's Start from scratch row) are listed in `kept_lines.txt` as `W11-A` until that change applies the same rule there.
- **Onboarding is W11-E's.** W11-E rewrites `onboarding/` and `settings_ui/setup_screen.dart` and applies the rule there itself, so their lines are listed as `W11-E` and this change leaves them as they were. The Account step's sign-in rows are shared with Settings (`AccountStepRows`), so they lose their Google line and their "backed up" footer here.

## Consequences

- A new second line fails CI until it is either deleted or listed with a reason, so the reason is written down where the next change reads it.
- Wording the Kotlin app still shows is marked "changed (Eric 2026-12-16)" in `oracle/parity.md`.
- `proofs/tools/font_data.py` no longer fits "Your lifts among lifters like you", which the app no longer shows; `Font/Data.lean` is regenerated from it.

## Code paths

- `DESIGN.md` (rule 13)
- `flutter/test/ui/no_explainers_test.dart`, `flutter/test/ui/kept_lines.txt`
- `flutter/lib/ui/components.dart` (`EmptyState`), `flutter/lib/workout/lifting.dart` (`StartOption`), `flutter/lib/account/account_tab.dart` (`_Link`), `flutter/lib/account/account_rows.dart` (`AccountStepRows`)
- `proofs/tools/font_data.py`, `proofs/RepsilonProofs/Font/Data.lean`
