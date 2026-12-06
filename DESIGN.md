# Design rules

Rules for anyone, person or agent, who adds or changes a screen in Repsilon. Each one records a choice the owner made during the December 2026 design audit (#142 to #148, #181). The app's own tokens and components (`ui/Theme.kt`, `ui/Components.kt`, `ui/Sheets.kt`) stay the only source of color, type, spacing and controls.

## Rules

1. **Colors are picked by swatch, never from a list of names.** A color choice shows the colors themselves. Appearance is one mode control (Light, Dark, System) and one row of swatches.
   Why: the owner asked to "include colors to pick from instead of names" and chose mode plus tint over named themes (#151).

2. **A rare or advanced feature moves behind Advanced. It is not deleted.** The main lists hold what most people use each week.
   Why: asked whether to remove the sync folder once accounts existed, the owner chose "keep it, hide it" (#153).

3. **Anything seen many times a day moves for about 210 ms with no overshoot.** Use `spring(dampingRatio = 1f, stiffness = 800f)` for a highlight or a thumb that follows a tap. Performance mode carries no decorative motion.
   Why: the owner accepted the motion pass's values in #147. The current-set highlight and the tab and segmented thumbs follow it (`ui/StepPill.kt`, `ui/Thumb.kt`).

4. **Two controls that swap in one place fade. They never cut.** In over 120 ms, out over 80 ms, as the rest bar and "End workout" do.
   Why: the owner asked for the fade when it was offered in #147.

5. **One term per thing.** Use the term in the table and no other for it, in text, labels and notifications.
   Why: the owner chose "workout" over "session" for lifting in #147, and the wording sweep (#146) set the rest.

| Thing | Term |
|---|---|
| A lifting entry | workout ("Open workout", "Finish workout") |
| A cardio entry, and the sign-in session | session |
| Estimated max | Estimated 1RM ("est. 1RM" only in a compact row that cannot hold it) |
| Five-rep max | 5RM (spoken labels say "5-rep max") |
| The plan | program |
| The style page | Appearance |
| An empty value | "Not set" for a setting, "No X yet" for data |
| Contractions | the full form ("does not", "cannot") |

## When a label does not fit

Render it at 320 dp and 200% text before choosing the wording. If the better wording is cut there, fix the layout so it fits (stack, wrap at a word) before falling back to a shorter word. #181 tracks the places where the shorter word was kept.
