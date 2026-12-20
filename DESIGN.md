# Design rules

Rules for anyone, person or agent, who adds or changes a screen in Repsilon. Each one records a choice the owner made during the December 2026 design audit (#142 to #148, #181) or in the feedback after 3.5 (#187). The app's own tokens and components (`flutter/lib/ui/theme.dart`, `flutter/lib/ui/components.dart` with `components/`, `flutter/lib/ui/sheets.dart`) stay the only source of color, type, spacing and controls.

## Rules

1. **Colors are picked by swatch, never from a list of names.** A color choice shows the colors themselves. Appearance is one mode control (Light, Dark, System) and one row of swatches.
   Why: the owner asked to "include colors to pick from instead of names" and chose mode plus tint over named themes (#151).

2. **A rare or advanced feature moves behind Advanced. It is not deleted.** The main lists hold what most people use each week.
   Why: asked whether to remove the sync folder once accounts existed, the owner chose "keep it, hide it" (#153).

3. **Anything seen many times a day moves with no overshoot: 98% of the way in about 210 ms, settled in about 450 ms.** Use `Motion.highlight` (`flutter/lib/ui/theme.dart`: damping ratio 1, stiffness 800) for a highlight or a thumb that follows a tap. The app carries no decorative motion.
   Why: the owner accepted the motion pass's values in #147. The current-set highlight and the tab and segmented thumbs follow it (`flutter/lib/ui/step_pill.dart`, `flutter/lib/ui/thumb.dart`). A thumb moved by a finger (a drag, or a swipe of the pages it switches) follows on a stiffer spring with a small overshoot and stretches with its speed (`ThumbMotion`), as it did in the Kotlin app; with Remove animations it does neither (ADR 43).

4. **Two controls that swap in one place fade. They never cut.** In over 120 ms, out over 80 ms, as the rest bar and "End workout" do. A page that replaces itself in place is not two controls, and it cuts: tapping a step under "Learn in this order" swaps the figure and the text where they are, and the row that was tapped stays where it was on screen.
   Why: the owner asked for the fade when it was offered in #147, and for the ladder step said "the ladder step should keep the ladder and animation in the same place" (#187, item 4).

5. **One term per thing.** Use the term in the table and no other for it, in text, labels and notifications.
   Why: the owner chose "workout" over "session" for lifting in #147, and the wording sweep (#146) set the rest.

| Thing | Term |
|---|---|
| A lifting entry | workout ("Start workout", "Finish workout") |
| A cardio entry, and the sign-in session | session |
| Estimated max | Estimated 1RM ("est. 1RM" only in a compact row that cannot hold it) |
| Five-rep max | 5RM (spoken labels say "5-rep max") |
| The plan | program |
| The style page | Appearance |
| An empty value | "Not set" for a setting, "No X yet" for data |
| Contractions | the full form ("does not", "cannot") |

6. **Screens slide; nothing zooms from the tap.** A pushed screen slides in from the side, and a sheet or a selector rises from the bottom. Nothing zooms in from the tap and nothing ripples.
   Why: the owner's feedback after 3.5 (#187, items 1 to 3; built in #194).

7. **Back returns to the same place.** A screen keeps its scroll position and its state while another screen is pushed over it. `Pages` (`flutter/lib/app/pages.dart`) pushes each screen as a route over the one below, which stays mounted, so a screen keeps what must survive in its `State` or a `PageStorage` bucket (as `PageFrame` does), never in a value rebuilt when it returns.
   Why: History's Week and All came back at the top after a lift was opened from them, and the owner asked for them to be where they were (#187, items 6 and 7; built in #190).

8. **A filter chip is solid with a small radius. It is never a pill and never glass.** Use `FilterChip` (`flutter/lib/ui/components/chips.dart`, `Radii.md`, a solid fill), as the Stretching move chips do (`flutter/lib/stretch_ui/stretch_screen.dart`). Liquid Glass stays on cards, buttons, controls and the bars.
   Why: the owner asked for those chips to get a lower corner radius and to lose their frost, then chose to leave the rest of Liquid Glass as it is (#187, items 8, 9 and 11; built in #189). In the Flutter app the chip is `FilterChip` (`Radii.md`), and the only glass left is the muted tab bar (rule 10).

9. **Corners come from the ladder, by role, as they did in the Kotlin app.** They are `Radii` in `flutter/lib/ui/theme.dart`, the Kotlin app's `Radius` names and values plus `xs` for chart marks. `flutter/test/ui/radii_test.dart` fails on a number anywhere else. Only what the Kotlin app drew with `CircleShape` is fully round (`StadiumBorder`): pills, progress tracks, the tab bar, the Track button and its bubbles, the one-line undo bar. A row or a group is never a capsule (`flutter/test/ui/group_corners_test.dart`). A surface inside another takes the outer radius minus the padding when that lands on the ladder; where the Kotlin app had the surface, its radius wins.
   Why: the owner found the 26 dp GymMane-like corners of ADR 42 made single rows into pills and asked for the Kotlin app's corners back (2026-12-14, ADR 68).

| Token | dp | Used for |
|---|---|---|
| `Radii.xl` | 20 | sheets' top corners, the celebration card, the stacked undo bar |
| `Radii.lg` | 14 | cards and grouped lists, a card over a scrim, a dropdown's menu, tiles: the 3D view, the stretch player's figure, photos, the Account tiles |
| `Radii.md` | 10 | controls: inputs, chips, the current-set highlight; figure wells, the next-move box, a figure on a sheet or a card |
| `Radii.sm` | 6 | area tags and small figure thumbnails in rows, the picture inside a tile |
| `Radii.xs` | 3 | chart bars and other data marks |

10. **The tab bar is calm glass.** In the Flutter app it is the page blurred under the page color at 80% or more, edged by a hairline, with a low shadow; no sheen, no bright rim, no lens. The pinned Week, Month, All switch on Progress sits on the page color like any pinned control (ADR 43). The Track button and its menu are solid. A label on the bar reads at 4.5:1 over the page and over cards in every palette (`Palette.bar`).
   Why: the owner found the Liquid Glass "may be too tacky, I think I outgrew it" (2026-12-13, ADR 42).

11. **A page is one surface.** Rows scroll under a page's top and bottom controls with no hairline and no hard edge: bottom controls float (`OverBottom`, `BottomBar`) on a fade of the page color, pinned top controls fade out below themselves (`ScrollEdge`), and a page pads its end by the height of what floats over it.
   Why: the owner asked that every page "read as one surface that fills the screen", top and bottom (2026-12-13, ADR 43).

12. **A short choice made in place is a dropdown.** Use `Dropdown` in `flutter/lib/ui/components.dart` (its parts live in `flutter/lib/ui/components/`): a filter chip with a chevron, and a menu that drops from the chip itself, below it or above where there is no room, the current choice checked; a pick or a tap outside closes it. The menu is solid like the Track menu: the elevated surface, `Radii.lg`, a callout shadow. A screen reader hears the chip as "LABEL: CHOICE" with its expanded state and the list as a menu of menu items. A long list, or one with a search or a description per choice, stays a sheet that rises from the bottom (rule 6), as the exercise library's filters do.
   Why: the owner asked that the progress photo camera's self-timer "should be a dropdown", and a sheet was not one (2026-12-15, ADR 71).

13. **No line under a label explains it.** A subtitle, helper line, caption or footer stays only to warn before data is lost, show a value the label cannot, meet a permission, privacy or source need, or be an empty state's one short line; `flutter/test/ui/no_explainers_test.dart` fails on any other not listed with its reason in `flutter/test/ui/kept_lines.txt` (ADR 85).

## When a label does not fit

Render it at 320 dp and 200% text before choosing the wording. If the better wording is cut there, fix the layout so it fits (stack, wrap at a word) before falling back to a shorter word. #181 tracks the places where the shorter word was kept.

The shared controls already fall back, in this order: `fitLabels` and `FitTxt` shrink text to its box, never below its 100% size; a `Segmented` label too wide for its segment wraps at a word to two lines; `BottomBar` shares its width by each label and its padding where a label would wrap in an equal half but both fit side by side (ADR 97; the proofs model only its stacking, `flutter/test/onboarding/plan_bar_test.dart` checks the rest); `BesideOrUnder`, `TwoUp` and `BottomBar` stack their halves where they would not fit side by side; a `Segmented` with glyphs drops its words. A name the user typed ends in an ellipsis on one line. `proofs/RepsilonProofs/Font/` proves each of these at 320 dp (ADR 74). A `FilterChip` label too wide for its row wraps at a word to two lines (ADR 88); the proofs do not model chips, whose labels come from the catalog, so `flutter/test/workout/golden_test.dart` renders Swap's at 320 dp and 200%.
