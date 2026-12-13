# Parity inventory of the Kotlin app

Everything a user can see, touch or get from the Kotlin app (`app/`), so the Flutter port (`flutter/`) can be checked against it item by item (ADR 37). Each row is one item:

- **ID**: a short, stable `screen.item` name. Rows keep their ID when their wording changes.
- **Item**: one sentence in the term-table words of `DESIGN.md` and `README.md`. Quoted strings are the app's exact words; NAME, N, TIME, UNIT and the like stand for values. "..." marks words left out of a quote; "…" is the app's own ellipsis.
- **Kind**: screen, control, sheet, empty state, error, notification, setting, gesture, animation, haptic, accessibility or background.
- **Where in Kotlin**: the file under `app/src/main/java/dev/gzclp/tracker/` and the composable or function.
- **Check**: how the Flutter side proves it. **widget**: a Flutter widget test. **golden**: a golden compared with the Roborazzi still of the same screen. **phone**: only a run on a real phone shows it (system UI, alarms, sensors, the camera). **oracle**: the Kotlin code's output is the expected value (the log digest, or the same pure function on the same inputs).

Groups follow the order a user meets them. Group 2b holds what every screen shares. A screen's sheets are listed with the screen; group 10 holds the rest.

## Summary

| Group | Rows | widget | golden | phone | oracle |
|---|---|---|---|---|---|
| 1. Onboarding (first-run setup) | 27 | 16 | 10 | 1 | 0 |
| 2. The tab bar | 10 | 6 | 4 | 0 | 0 |
| 2b. Shared controls and screen shell (every screen) | 45 | 28 | 9 | 7 | 1 |
| 3. Workout tab and its three parts | 54 | 34 | 15 | 5 | 0 |
| 4. Workout in progress | 23 | 17 | 5 | 0 | 1 |
| 5. History | 26 | 15 | 11 | 0 | 0 |
| 6. Exercises, a lift's page, body weight and Strength | 33 | 22 | 11 | 0 | 0 |
| 7. Food and water | 29 | 18 | 5 | 5 | 1 |
| 8. Social | 29 | 22 | 3 | 1 | 3 |
| 9. Settings and every sub-page | 52 | 42 | 6 | 4 | 0 |
| 10. Sheets | 33 | 30 | 1 | 2 | 0 |
| 11. Menus | 2 | 1 | 0 | 0 | 1 |
| 12. Notifications | 12 | 0 | 0 | 10 | 2 |
| 13. Launch animation | 3 | 0 | 1 | 2 | 0 |
| 14. Widgets | 1 | 0 | 0 | 0 | 1 |
| 15. Background behavior | 16 | 1 | 0 | 4 | 11 |
| **All** | **395** | **252** | **81** | **41** | **21** |

| Kind | screen | control | sheet | empty state | error | notification | setting | gesture | animation | haptic | accessibility | background |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Rows | 45 | 143 | 44 | 11 | 10 | 12 | 28 | 19 | 19 | 7 | 21 | 36 |

### Dead weight, for Eric to decide

Nothing here was removed. Each item is code a user never reaches, a second path to the same thing, or a leftover of a removed feature.

1. **Liquid Glass palette and every `p.glass` branch.** Since Loaded motion was cut (#227), `Palettes.resolve` never applies `Palette.glassed`, so the glass sheets, glass bottom bars and scroll edges, the glass Start or log pane, glass segmented tracks, `glassEdge` on pills, `Palette.withGlass` and `Palettes.glass` run only in screenshot tests. `rememberBackdrop` returns null for every theme a user can pick, so `MainActivity.kt`, `Pages.kt` and `ScreenFrame` record nothing. The tab bar is the one glass surface left: `TabFrame` records its own backdrop and the bar draws `glassPane`, `glassLens` and `halo` on it. (`ui/Theme.kt`, `ui/Glass.kt`, `ui/Components.kt`, `ui/StartMenu.kt`)
2. **README screenshots "in Liquid Glass with Loaded motion".** They describe the mode #227 cut. (`README.md`)
3. **`Figure.on` false paths.** `Figure.on` is always true in the app; only the debug `FormBench` and tests set it false. The `if (Figure.on)` guards around Build (`ui/Onboarding.kt`, `ui/Settings.kt`), the "pieces" figure renderer (`ui/FormView.kt` `!Figure.on` branches) and the `Figure.on` branches in `form/` never run for a user.
4. **Save meal photos' second path.** `SettingsScreen` reads and writes `Prefs.saveToGallery` itself when `saveToGallery` or `onSaveToGallery` is null; `MainActivity.kt` always passes both, so the fallback runs only in previews and tests. (`ui/Settings.kt`)
5. **`remind/WeighIn.kt`.** `WeighIn.schedule` and `WeighIn.dismiss` are one-line wrappers over `HabitAlarm`, "kept for backward compatibility", and `WeighInReceiver` now receives every reminder kind and the boot broadcasts, not just the weigh-in. The manifest comment names only the weigh-in reminder.

### Conflicts and drift

1. **DESIGN rule 6 against ADR 22.** DESIGN.md says "nothing zooms from the tap", but the exercise list's rows still zoom into a lift's page (`ui/Library.kt` `FigureRow` calls `zoomSource` and `zoom?.arm`; `ui/BackStack.kt`), as ADR 22 decided. Row `exercises.row-zoom`. The port needs one answer.
2. **DESIGN rule 8 against the Exercises filters.** "A filter chip is ... never a pill", but the Exercises tab's "All muscles" / "All equipment" filters are `CircleShape` pills (`ui/Library.kt` `FilterPills`). They open a sheet rather than toggle, which may be why. Row `exercises.filters`.
3. **README volume groups.** The README lists Chest, Back, Quads, Hamstrings, Shoulders, Arms, Core; the code groups Chest, Pull, Shoulders, Legs, Arms, Core.

### Believed Kotlin bugs

1. **"Allow notifications" can do nothing.** The row only launches the `POST_NOTIFICATIONS` request. On Android 12 (the app's minSdk is 31), or once the user refused it for good on 13 and later, nothing happens and the row stays; there is no fallback to the app's notification settings. (`MainActivity.kt` `allowNotifications`) Row `settings.allow-notifications`.
2. **A rest running across a reboot is lost.** The rest alarm is an elapsed-time alarm and the boot receiver re-arms only reminders, so a phone restarted mid-rest never gets "Rest over" or its vibration; the bottom bar's rest still ends on time, since it reads the saved end. Minor. (`rest/RestAlarm.kt`, `remind/HabitAlarm.kt` `onReceive`) Row `bg.reboot`.

### Coverage

- **Composables.** Every one of the 226 `@Composable` functions in `ui/*.kt` and `MainActivity.kt` is named, with its own file, in at least one row's "Where in Kotlin" cell. None is left out. The only ones a user cannot reach are the glass and `Figure.on` false branches inside them (dead weight 1 and 3), not whole composables.
- **Screenshot tests.** The 31 `*Shots.kt` files under `app/src/test` and `app/src/testDebug` render 66 of those composables and 118 named stills. Every still and every test maps to rows ("Screenshot stills", near the end), and every row marked golden has a still behind it.
- **Settings.** Every settings row has its values and its default (group 9), with the keys and defaults from `Prefs.kt`.
- **Rules.** The 320 dp / 200% text rule (`design.label-fit`), the motion rules in DESIGN.md (`design.*`, `shell.push`, `shell.sheet`, `shell.reduce-motion`), every "No X yet" empty state, every confirmation sheet and undo bar, every notification with its action, every permission prompt, every gesture, and the TalkBack labels of icon buttons have rows.

## 1. Onboarding (first-run setup)

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| onboarding.shown-when | Onboarding shows only on an install whose log has no program start; an existing log skips it for good, and a killed app resumes at the stored step (`Prefs.onboarding`, `"done"` once over). | background | `ui/Onboarding.kt` `Onboarding.resume` | widget |
| onboarding.step-order | Eight steps in order: Account, Program, Starting weights, Your body, Body weight, Goals, Reminders, Appearance. | screen | `ui/Onboarding.kt` `OnboardingStep` | widget |
| onboarding.step-meter | Top bar meter: one short 4 dp pill per step, done and current in the accent, the rest a track. | control | `ui/Onboarding.kt` `StepMeter` | golden |
| onboarding.step-meter.label | The meter reads as one node, "Step N of 8"; each step title is a heading; icon buttons "Back" and "Leave setup". | accessibility | `ui/Onboarding.kt` `StepMeter`, `StepFrame` | widget |
| onboarding.back | Chevron "Back" button (hidden on the first step) and the system Back go to the previous step with its answer kept. | control | `ui/Onboarding.kt` `OnboardingScreen` (BackHandler, IconButton "Back") | widget |
| onboarding.leave | "Leave setup" (x) button ends the setup for good, keeping every answer given, and lands on the Workout tab. | control | `ui/Onboarding.kt` `OnboardingScreen` `leave` | widget (lands on Home until the Wave 5 shell) |
| onboarding.slide | Steps slide 300 ms with ease (0.32, 0.72, 0, 1): forward from the right, back from the left (outgoing moves a third); no motion when animations are off. | animation | `ui/Onboarding.kt` `AnimatedContent` `StepEase` | widget |
| onboarding.step-frame | Each step: large title as a heading, one grey "why" line, controls, and its actions in the bottom bar. | screen | `ui/Onboarding.kt` `StepFrame`, `Continue` | golden |
| onboarding.account | Account step "Have a log already?": signed out shows Skip and Sign in, with "Uses your Google account. You can skip this and sign in later in Settings." | screen | `ui/Onboarding.kt` `OnboardingStep.Account` | golden |
| onboarding.account.signed-in | Signed in: a row with the name (or email) and the email under it, a check mark, and the footer "Your log is backed up as you train."; bottom shows Continue ("Looking for a backup…" while it checks). | screen | `ui/Onboarding.kt` `OnboardingStep.Account` | widget |
| onboarding.account.offer-restore | Signed in with a backup that differs from the empty phone: Start fresh and Restore backup, with the backup line as footer; a finished restore ends the setup. | control | `ui/Onboarding.kt` `OnboardingStep.Account` (`offer`) | widget |
| onboarding.account.notice | An account error shows in red under the rows. | error | `ui/Onboarding.kt` `OnboardingStep.Account` (`ui.notice`) | widget |
| onboarding.account.restore-folder | "Restore from a sync folder" link opens the folder picker (or reads the saved folder), shows "Restoring from FOLDER." while reading, then the result (red when it failed); a restored log ends the setup. | control | `ui/Onboarding.kt` `OnboardingStep.Account`; `MainActivity.kt` `restore` | phone (Flutter names the folder only once its name is known) |
| onboarding.program | Program step: the program picker list; footer "You can build your own split once you have started." | screen | `ui/Onboarding.kt` `OnboardingStep.Program`; `ui/Screens.kt` `ProgramPicker` | golden |
| onboarding.starting-weights | Starting weights: a 5RM field per lift; Continue enabled only when every field parses, Skip leaves them for the first workout ("Skip, and the app asks for them before your first workout."). | screen | `ui/Onboarding.kt` `OnboardingStep.StartingWeights`; `ui/Screens.kt` `FiveRmRows` | widget |
| onboarding.starting-weights.started | Once the log has started (restored), the step lists each lift's 5RM read-only with "Change a lift's weight from the Workout tab." | screen | `ui/Onboarding.kt` `OnboardingStep.StartingWeights` | widget |
| onboarding.body | Your body: the squat figure playing (still when animations are off), Gender segmented (Male, Female), Build segmented (Athletic, Bodybuilder, Normal) when the 3D figure is on, and Birth year rows ("Optional: compares your lifts with lifters your age."). | screen | `ui/Onboarding.kt` `OnboardingStep.Body`; `ui/Standing.kt` `BirthYearRows` | golden (a blank card stands in for the form figure until it is ported) |
| onboarding.body-weight | Body weight: big number with Lighter and Heavier steppers, "lb", a step slider; Skip, or "Save N lb" logs a weigh-in (edits today's if one exists). | screen | `ui/Onboarding.kt` `OnboardingStep.BodyWeight`; `ui/Water.kt` `StepSlider` | widget |
| onboarding.goals | Goals: weekly cardio goal and daily water goal rows; footer "The water goal follows your body weight and activity until you change it." | screen | `ui/Onboarding.kt` `OnboardingStep.Goals`; `ui/Settings.kt` `GoalRows` | golden |
| onboarding.reminders | Reminders: the same reminder rows as Settings; footer "Turning one on asks to allow notifications." | screen | `ui/Onboarding.kt` `OnboardingStep.Reminders`; `ui/Settings.kt` `ReminderRows` | golden |
| onboarding.look | Appearance step: mode and swatches, each choice applied at once; button "Finish setup". | screen | `ui/Onboarding.kt` `OnboardingStep.Look`; `ui/Settings.kt` `ThemeControls` | golden |
| onboarding.writes-through | Every step writes through the same code as its Settings control the moment it is answered. | background | `ui/Onboarding.kt` `OnboardingScreen` | widget |
| setup.screen | Starting weights screen shown after onboarding while the log has no program start (Starting weights skipped or setup left): title "Starting weights", "Enter a recent 5RM for each lift.", the 5RM rows, then a Program header and picker. | screen | `ui/Screens.kt` `SetupScreen` | golden |
| setup.five-rm-rows | Each lift row: name, a 5RM field (digits only, 4 max, placeholder "5RM", spoken "LIFT 5-rep max"), " lb", and under the name what it starts at: "T1 N lb · T2 N lb" for GZCLP, "Week 1 at N lb" otherwise. A value counts only from 20 to 1500. | control | `ui/Screens.kt` `FiveRmRows`, `parseFiveRms` | widget |
| setup.footer | Footer "Enter all four 5RMs to start." until all parse; a restore message replaces it in red. | error | `ui/Screens.kt` `SetupScreen` | widget |
| setup.buttons | Bottom bar: "Restore log" (sync folder restore) and "Start program" (enabled when all four parse). | control | `ui/Screens.kt` `SetupScreen` | widget |
| setup.program-picker | Program list: each program's name, "N days · T1, T2, T3 progression" or "N days · 3-week cycle", a check on the chosen one. | control | `ui/Screens.kt` `ProgramPicker` | golden |

## 2. The tab bar

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| tabs.order | Five tabs in order: Workout (dumbbell), History (clock), Exercises (line chart), Social (people), Food (utensils). | screen | `ui/Components.kt` `Tab`, `Tab.icon` | golden |
| tabs.home | The app opens on Exercises, or on Workout while a workout or cardio session runs; Back from another tab returns there before leaving the app. | background | `ui/Components.kt` `homeTab`; `MainActivity.kt` `back` | widget |
| tabs.bar | A floating Liquid Glass capsule 60 dp high, 16 dp from the sides above the navigation bar, with a shadow; the current tab sits on a neutral pill, icon and label in fg (others fg2, 24 dp icons, 10 sp labels, 600 weight on the current). | control | `ui/Components.kt` `TabBar`, `GlassTabBar`, `tabBarHeight`, `TabFrame` (its own `Backdrop`); `ui/Glass.kt` `glassPane`, `halo`; `ui/Lens.kt` `glassLens` | golden |
| tabs.select | A tab is chosen as the finger lands; each tab is a Tab role, selected for TalkBack. | control | `ui/Components.kt` `ThumbRow` (`onDown`) | widget |
| tabs.drag-pill | Hold the pill and the bar swells to 1.04 (long press); drag it along the bar, it lifts and squashes with its speed and springs after the finger; let go over a tab to choose it. Only a finger landing on the pill drags it. | gesture | `ui/Components.kt` `ThumbRow`; `ui/Thumb.kt` `ThumbMotion`, `thumbPill` | widget |
| tabs.label-fit | Labels shrink together (never below their 100% size) until the widest fits; a label that still does not fit ends in an ellipsis and TalkBack reads it whole; "Exercises" fits whole at 320 dp and 100% text. | accessibility | `ui/Components.kt` `tabLabel`, `TabLabelInset` | golden |
| tabs.keyboard-hides | The tab bar steps aside while the keyboard is up, and screens lose its inset. | background | `ui/Components.kt` `TabFrame`, `TabBarSpace` | widget |
| tabs.kept | Every tab stays composed once opened (the rest compose one a frame 400 ms after launch), so switching finds each tab as it was left; hidden tabs leave the accessibility tree. | background | `ui/Components.kt` `TabScreens`, `KeptTab`, `LocalTabShown` | widget |
| tabs.scroll-edge | A soft scroll edge fades the content under the floating bar. | animation | `ui/Components.kt` `TabFrame`; `ui/Glass.kt` `Modifier.scrollEdge` | golden |
| tabs.pushed-hide | Pushed screens (Settings, a lift's page, a workout's page, and the rest) cover the tab bar. | screen | `MainActivity.kt` `App`; `ui/BackStack.kt` `BackStack`; `ui/Components.kt` `TabHost` | widget |

## 2b. Shared controls and screen shell (every screen)

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| shell.screen-frame | Every screen scrolls under the status bar with 16 dp sides, an optional bottom bar, and the keyboard pushing content up. | screen | `ui/Screens.kt` `ScreenFrame`, `LazyScreenFrame`, `Frame`; `ui/Glass.kt` `Modifier.page`, `rememberBackdrop` (null outside Liquid Glass) | golden |
| shell.inline-title | Once the large title scrolls under the top, a 44 dp bar fades in with the title small and centered (and Back when the page has one); a hairline under it. A page returned to keeps its bar state from the first frame. | animation | `ui/Screens.kt` `Frame`, `LargeTitle.inBar`, `TitleAbove`, `titleSaver`; `ui/Components.kt` `LargeTitle`, `Txt` | widget |
| shell.nav-row | Top row of a pushed page: a 44 dp chevron "Back" and trailing actions; while the inline bar shows Back, the row's Back leaves the accessibility tree. | control | `ui/Screens.kt` `NavRow` | widget |
| shell.bottom-bar | Bottom bar: two equal pills over a hairline; above 130% text the pills stack one a row. | control | `ui/Components.kt` `BottomBar` | golden |
| shell.press | Every tappable thing gives to 0.97 (0.92 for controls under 48 dp) in 80 ms and eases back in 200 ms, steps its fill, has no ripple, and shows a 2 dp accent ring on keyboard focus; disabled is 40% opacity. | animation | `ui/Components.kt` `Pressable`, `SMALL_PRESS` | widget |
| shell.once | A control that writes to the log drops a second tap within 400 ms. | control | `ui/Components.kt` `once`, `ONCE_MS` | widget |
| shell.repeat | Steppers marked repeat fire again every 70 ms after a 400 ms hold. | gesture | `ui/Components.kt` `Pressable` (`repeat`) | widget |
| shell.pill-button | Pill button 52 dp tall: primary (accent stain, white text), plain (card or thumb fill), danger (red text), destructive (red fill), optional leading icon; label up to two lines. | control | `ui/Components.kt` `PillButton` | golden |
| shell.small-pill | Small pill 44 dp tall for in-place actions (Swap, Use N lb, Skip rest). | control | `ui/Components.kt` `SmallPill` | golden |
| shell.icon-button | Icon button 44 dp, round, always with a spoken label. | accessibility | `ui/Components.kt` `IconButton`, `Icon` | widget |
| shell.group | Grouped rows: a rounded card; rows 52 dp minimum with hairlines inset under the text; header and footer in footnote grey; split groups in lazy lists keep the end corners. | control | `ui/Components.kt` `Group`, `GroupRow`, `GroupSlice`, `GroupHeader`, `GroupFooter`, `Hairline`, `groupFill` | golden |
| shell.beside-or-under | A row's value sits beside its label when the label fits whole, else on its own line under it at the end. | accessibility | `ui/Components.kt` `BesideOrUnder` | widget |
| shell.disclosed | Show more / Show less opens rows in place (260 ms expand and fade in, 180 ms shrink, 120 ms fade out) and turns its chevron 90 degrees in 220 ms. | animation | `ui/Components.kt` `Disclosed`, `ShowMoreRow` | widget |
| shell.stepper | Big value between 64 dp minus and plus buttons ("Decrease LABEL", "Increase LABEL"); display digits stay one size at any text scale. | control | `ui/Components.kt` `Stepper`, `TextStyle.fixed` | widget |
| shell.segmented | Segmented control: neutral thumb with a 3:1 ring sliding under labels that cross-fade; tap or drag the thumb; labels shrink together to fit. | control | `ui/Components.kt` `Segmented`, `fitLabels`, `Palette.thumbRing` | widget |
| shell.toggle | Switch 51 by 31 dp: accent track when on, the white knob slides in 200 ms; switch role with its on/off state and label. | control | `ui/Components.kt` `Toggle` | widget |
| shell.mini-step | 44 dp round minus/plus with a label (Lighter, Heavier, Previous month). | control | `ui/Components.kt` `MiniStep` | widget |
| shell.slider-thumb | 28 dp white slider knob with a shadow, ringed in fg3 where white cannot reach 3:1. | control | `ui/Components.kt` `SliderThumb`, `thumbRinged` | golden |
| shell.sheet | Bottom sheet over a scrim: rises in 300 ms (ease 0.32, 0.72, 0, 1), scrim fades in 240 ms and out 160 ms, slides out in 200 ms; a grabber at the top; a tap on the scrim or Back closes it; the pages under it hold still. | sheet | `ui/Components.kt` `Sheet`, `SheetPane` | widget |
| shell.sheet-drag | Drag a sheet down 1:1 (up gives a third as much), the scrim lightening as it goes; let go and it closes when its momentum would carry it past halfway, else springs back, critically damped. | gesture | `ui/Components.kt` `SheetPane`, `sheetCloses`, `sheetBand` | widget |
| shell.undo-bar | Floating "TEXT · Undo" bar for 8 s after a save, delete or cleared set; rises in 300 ms, leaves in 200 ms; covers the bottom bar's pill and swallows taps; announced politely. | control | `ui/Components.kt` `UndoBar`; `MainActivity.kt` `Undo` | widget |
| shell.number-field | Number field: right-aligned tabular digits on a filled 44 dp box that widens for large text; placeholder in fg3; optional L or R mark; Next or Done on the keyboard; scrolls itself above the keyboard; commits on focus loss. | control | `ui/Screens.kt` `NumberField`, `textWidth`, `markWidth` | widget |
| shell.toggle-labels | Every switch and icon button has a spoken name; every set field names its exercise, set and column. | accessibility | `ui/Components.kt` `Toggle`, `IconButton`; `ui/Screens.kt` `SetRow` | widget |
| shell.push | A pushed screen slides in from the right in 300 ms (ease 0.32, 0.72, 0, 1) while the one under it fades out in 200 ms; Back fades it in over 200 ms as the top slides out in 200 ms; a screen swapped at its own depth cuts. | animation | `ui/BackStack.kt` `BackStack` | widget |
| shell.back-swipe | The system back swipe (predictive back) drags the screen out under the finger, linear in progress; letting go finishes the pop, cancelling puts it back. | gesture | `ui/BackStack.kt` `PopHandler`, `swipeTween` | phone |
| shell.back-keeps-place | A screen keeps its scroll and saved state while another is pushed over it, and starts fresh once popped or replaced. | background | `ui/BackStack.kt` `forgetLeft`; `MainActivity.kt` `screenOf`, `originsAfterPush`, `backTo` | widget |
| shell.back-routes | Back from a settings sub-page goes to its parent (Days and a split to Program, a split day to its split, a sub-page to Settings) whatever opened it; other screens go back to where they were opened from; Back with a sheet open closes the sheet. | background | `MainActivity.kt` `parentOf`, `backTo`, `pop`, `back`, `Route`, `LazyBackHandler` | widget |
| shell.pages-spring | Swipeable pages settle on a spring (stiffness 1500, damping 0.9, about 180 ms), stepping from the first frame after a tap; only pages within one of the current one draw. | animation | `ui/Pages.kt` `springTo`, `SegmentSpring`, `Pages`, `settledHere` | widget |
| shell.pages-hold | An open overlay (sheet, menu, swiped row, preview) holds the pages still and dims the fixed header; a tap on the dimmed header closes an overlay that a tap outside closes. | gesture | `ui/Pages.kt` `HoldPages`, `LocalPageHolds`, `LocalHeaderTap` | widget |
| shell.swipe-delete | Swipe a row left to show a 76 dp red trash action; past half the row, letting go deletes (a GestureThresholdActivate haptic as it crosses half, Confirm when it asks); a tap on the action asks too; the row stays open while the confirmation shows and springs closed after; a rightward drag on a closed row goes to the pages; TalkBack gets a custom delete action. | gesture | `ui/Swipe.kt` `SwipeToDelete` | widget |
| shell.reduce-motion | With Remove animations on, motion stops: onboarding steps, the rest bar fade and Start or log cut, celebrations show still, the splash drops at once, the pages jump. | accessibility | `ui/Motion.kt` `animatorsEnabled`; `AppModel.animatorsOn`; `ui/Celebration.kt` `CelebrationOverlay` | widget |
| shell.tap-origin | The app notes where each finger lands, without taking it, so a record's confetti starts from the tapped check. | background | `ui/Motion.kt` `Modifier.watchTaps`, `Motion` | widget |
| haptics.set-check | Logging a set (check) gives a Confirm haptic, clearing a logged set a Reject haptic, editing a logged set's numbers a Confirm haptic; the same in top sets. | haptic | `ui/Screens.kt` `SetRow`; `ui/TopSets.kt` | phone |
| haptics.long-press | A LongPress haptic marks a save: logging water (pill, cup tap or pour), saving a weigh-in, and a hold timer reaching its target. | haptic | `ui/Water.kt` `InteractiveCup`, `WaterScreen`; `ui/Sheets.kt` (`BodyWeight`); `ui/Screens.kt` | phone |
| haptics.slider-tick | Sliders give a TextHandleMove haptic per stop: weigh-in, top sets duration, the water pour each 50 ml. | haptic | `ui/Sheets.kt`; `ui/Water.kt` `InteractiveCup` | phone |
| haptics.chart-pick | A chart point tap gives SegmentTick, scrubbing across points SegmentFrequentTick. | haptic | `ui/ChartPick.kt` `chartPick` | phone |
| haptics.swipe | Swipe to delete: GestureThresholdActivate on crossing half the row, Confirm when it asks. | haptic | `ui/Swipe.kt` | phone |
| haptics.rest-stretch | Outside Compose: the rest-over vibration (450-200-450-200-450 ms, alarm usage) and the stretch coach's 30 ms or 50 ms pulses when Stretch haptics is on. | haptic | `rest/RestAlarm.kt` `fire`; `stretch/StretchCoach.kt` | phone |
| design.highlight-spring | DESIGN rule 3: anything seen many times a day moves about 210 ms with no overshoot, `spring(dampingRatio = 1, stiffness = 800)`: the current-set step pill, the tab bar's and segmented controls' thumbs following a tap; no decorative motion. | animation | `ui/StepPill.kt` `PillSpring`; `ui/Thumb.kt` `TAP_STIFFNESS`; `DESIGN.md` rule 3 | widget |
| design.swap-fade | DESIGN rule 4: two controls that swap in one place fade, in over 120 ms and out over 80 ms (the rest bar and "End workout"); a page replacing itself in place cuts. | animation | `ui/Screens.kt` `RestOr`; `DESIGN.md` rule 4 | widget |
| design.slide | DESIGN rule 6: screens slide in from the side and sheets and selectors rise from the bottom; nothing ripples. The exercise list's zoom into a lift's page breaks "nothing zooms" (see the summary's conflicts). | animation | `ui/BackStack.kt` `BackStack`, `zoomSource`; `DESIGN.md` rule 6 | golden |
| design.back | DESIGN rule 7: Back returns to the same place, scroll and state kept (rows `shell.back-keeps-place`, `shell.back-routes`). | gesture | `MainActivity.kt` `back`, `parentOf`; `DESIGN.md` rule 7 | widget |
| design.chips | DESIGN rule 8: a filter chip is solid with `Radius.md`, never a pill and never glass (the Stretching area chips). | control | `ui/Stretch.kt` `AreaChip`; `DESIGN.md` rule 8 | golden |
| design.label-fit | Every label fits at 320 dp wide and 200% text: layouts stack or wrap at a word before a shorter word is chosen; checked by `LabelFitShots` and `SetRowCheckTest` (320 to 440 dp, six text sizes, two densities). | accessibility | `ui/Components.kt` `fitLabels`; `ui/Sheets.kt` `PillPair`; `ui/Screens.kt` `rpeTucked`, `rightTucked`; `DESIGN.md` | golden |
| design.terms | One term per thing: workout (lifting), session (cardio and sign-in), "Estimated 1RM" ("est. 1RM" only in compact rows), 5RM (spoken "5-rep max"), program, Appearance, "Not set" and "No X yet", full forms with no contractions. | accessibility | `DESIGN.md` term table; every `Txt` call | oracle |

## 3. Workout tab and its three parts

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| workout.pages | The Workout tab is three pages, Lifting, Cardio and Stretching, under one fixed header; swipe the pages or tap or drag the segmented switch; the chosen part is kept (`Prefs.workoutMode`, default 0 Lifting, falling back to the old `cardio_mode` flag). | screen | `ui/Cardio.kt` `WorkoutPages`; `ui/Pages.kt` `Pages`, `rememberPages` | widget (waits for Wave 5 shell) |
| workout.header.settings | Gear icon button "Settings" in the header pushes Settings. | control | `ui/Cardio.kt` `WorkoutPages` (`NavRow`, `IconButton`) | widget (waits for Wave 5 shell) |
| workout.header.switch | Segmented "Lifting", "Cardio", "Stretching"; its thumb springs (damping 1, stiffness 800) and can be dragged. | control | `ui/Cardio.kt` `WorkoutPages`; `ui/Components.kt` `Segmented`; `ui/Thumb.kt` | widget (waits for Wave 5 shell) |
| workout.lifting.title | Lifting, no workout open: the next workout's day title as a large title. | screen | `ui/Screens.kt` `HomeScreen` | golden |
| workout.lifting.streak | Streak line under the title with a flame (accent when the streak is alive): "N day streak", "Streak ended at N days" (one day only), or "No streak yet", then " · Today counts, workout done", " · Today counts" or " · Needs X, Y"; re-read at midnight; read as one node "COUNT. NEEDS.". | control | `ui/Celebration.kt` `StreakRow` | widget |
| workout.milestone | A streak reaching 7, 14, 28, 56 ... days (doubling) plays once, over everything: a dimmed screen with accent flashes, rings and confetti that grow with the step, and a card that springs in with a flame, the day count and "day streak"; TalkBack hears "N day streak". Reached while closed, it plays on the next open; a shortened run never replays a lower one. | animation | `ui/Celebration.kt` `CelebrationOverlay`, `Play`, `MilestoneBadge`, `Celebrations.streak`; `log/Streak.kt` `milestoneStep` | golden |
| workout.milestone.still | With animations off a milestone shows still for 3.2 s (a record pill 1.6 s), no confetti. | accessibility | `ui/Celebration.kt` `Play` (`STILL_MILESTONE_MS`, `STILL_RECORD_MS`) | widget |
| workout.lifting.exercises | One row per exercise of the next day: name (2 lines max), "T1 · 5×3+" or "Week 2 of 3 · 3×10", and the weight in the accent ("Set weight" when none); tapping a row opens the weight sheet. | control | `ui/Screens.kt` `HomeScreen`, `Exercise.detail` | golden |
| workout.lifting.suggestion | Under a row whose recent sets beat the plan: "Recent sets were easy." and a "Use N lb" pill that sets that weight; stacks under the sentence above 130% text. | control | `ui/Screens.kt` `StrengthSuggestion` | widget |
| workout.lifting.upcoming-row | "Upcoming" row under the list: "Then DAY · WHEN" with a chevron; pushes Upcoming. Shown only while no workout runs. | control | `ui/Upcoming.kt` `UpcomingRow` | widget |
| workout.start-menu | Bottom bar "Start or log" pill with an up chevron (state "Collapsed"); opens a pane that grows out of the button (260 ms ease-out-quart open, 180 ms close, settles from 0.97 scale over 200 ms), the page dims (240 ms in, 160 ms out) and holds still. | control | `ui/StartMenu.kt` `StartMenuButton`, `StartMenuOptions`, `Pane`, `Pill`, `ClosedLabel` | widget |
| workout.start-menu.options | Pane rows top to bottom: "Quick log" ("Counts toward your stats, never your program."), "Log top sets" ("Your best set of each exercise, no clock."), then the "Start workout" pill where the button was. Picking a row closes the pane into its button as the sheet rises, the page dark throughout. | control | `ui/Screens.kt` `HomeScreen` (`StartOption`); `ui/StartMenu.kt` `Pane` | golden |
| workout.start-menu.dismiss | A tap on the dimmed page, the header, Back, or leaving the tab closes the pane; focus returns to the button for keyboard users; pane title "Start or log" for TalkBack with a dismiss action. | gesture | `ui/StartMenu.kt` `StartMenuOptions`, `Pane` | widget |
| workout.start-flow | Start workout first asks each missing starting weight in turn (weight sheet), applies weight suggestions when Auto-adapt weights is on, asks for notifications, then opens the workout. | background | `MainActivity.kt` `startFlow` | widget |
| workout.quick-log | Quick log sheet: opens on the exercise list ("Quick log"), then "Quick log" title with "Counts toward your stats, never your program.", rows Exercise (Choose), Sets (placeholder 3), Reps or Seconds (10 or 30; L and R fields for a one-sided move), "Weight, lb" (None) or "Added weight, lb" (0) for a bodyweight move; button "Log N × R" enabled when valid. Defaults come from the last logged sets. | sheet | `ui/QuickLog.kt` `QuickLogSheet`, `QuickField`, `quickDefaults` | widget |
| workout.quick-log.sides | A one-sided move gets L and R fields read "Left reps" / "Right reps" (or seconds), R prefilled from L. | accessibility | `ui/QuickLog.kt` `QuickLogSheet` | widget |
| workout.quick-log.bodyweight-footer | For a bodyweight move (not a hold): "Your body weight, N lb, counts as the load, plus anything added." or "Log a weigh-in and your body weight counts as the load." | control | `ui/QuickLog.kt` `QuickLogSheet` | widget |
| workout.quick-log.new-exercise | Typing a name not in the list offers to create it; it starts at 3 × 10 with no weight. | control | `ui/QuickLog.kt` `QuickLogSheet` (`onCreate`); `ui/AddExercise.kt` `AddExerciseSheet` | widget |
| upcoming.screen | Upcoming: Back, large title, the next workout's title, "In progress" or its likely day, every exercise with its scheme, weight ("No weight yet") and a suggestion; then "After that" with up to 7 more days, each with its lead lift and weight and likely day. | screen | `ui/Upcoming.kt` `UpcomingScreen`, `likelyDays` | golden |
| upcoming.likely-days | Likely days come from the median gap of the last nine lifting days (2 days with fewer than two), never before today. | background | `ui/Upcoming.kt` `likelyDays` | widget |
| cardio.screen | Cardio part: this week's cardio minutes "of GOAL" over an 8 dp progress bar (full, not past full, once over the goal), and the week's estimated calories ("about N kcal") when a weigh-in allows. | screen | `ui/Cardio.kt` `CardioScreen`; `log/CardioKcal.kt` `kcalText` | golden |
| cardio.week-bars | Last four weeks as bars ("This week" in the accent, older dated), a dashed goal line labeled "Goal", gridlines a multiple of 15 min (hours past two hours); touch and drag reads a week's minutes; TalkBack reads one summary sentence. | control | `ui/Cardio.kt` `WeekBars`; `ui/ChartPick.kt` `chartPick`, `readoutBand` | golden |
| cardio.empty | No cardio ever: "Log your first session to see your weeks add up." | empty state | `ui/Cardio.kt` `CardioScreen` | widget |
| cardio.quick-start | "Quick start": up to three recent activities with a play glyph; a tap starts that activity. Hidden while a lifting workout is open. | control | `ui/Cardio.kt` `CardioScreen` | widget |
| cardio.sessions | "Sessions": this week's sessions, each with name, "DATE, TIME · distance · pace or speed" and kcal, and its minutes; a tap opens the edit sheet; ends with "Log past session". With no session this week only "Log past session" shows. | control | `ui/Cardio.kt` `CardioScreen`, `cardioPace`, `distanceText` | widget |
| cardio.start | Bottom "Start cardio" pushes the activity picker; while a lifting workout is open it reads "Back to workout" and switches to Lifting, and the quick starts are hidden. | control | `ui/Cardio.kt` `CardioScreen` | widget |
| cardio.activities | Activity picker ("Start cardio", "Log past session" or "Activity"): Back, search field ("Search"), "Recent" (5) and "All" lists; a search lists matches including past custom ones and "Add “TEXT”" for a new one. | screen | `ui/Cardio.kt` `ActivitiesScreen`, `ActivityList` | widget |
| cardio.run | Cardio in progress replaces the Lifting page: settings gear, activity name, a big clock counting up from the logged start (96 sp, 72 sp past 10 hours), "Started TIME", and "Discard cardio" (danger) and "Stop cardio". The clock freezes at the Stop tap while the stop sheet is open. | screen | `ui/Cardio.kt` `CardioRunScreen`, `cardioClock` | golden |
| cardio.start-notifications | Starting cardio asks for notification permission (Android 13+) and switches to the Workout tab. | background | `MainActivity.kt` `startCardio`, `requestNotifications` | phone |
| cardio.stop-sheet | Stop, log-past and edit sheet: duration stepper (one minute steps, repeats while held) with start – end; distance row ("Not set", tap to type, slider 0 to max in the activity's unit: 0.1 mi, 25 yd or 100 m steps); RPE slider ("Not set" to 10 in halves); "Notes (optional)"; "Save cardio". | sheet | `ui/Cardio.kt` `CardioStopSheet`, `distanceMax`, `distanceValue` | widget |
| cardio.stop-sheet.a11y | The activity name reads "Change activity"; the distance reads "Type the distance" until typed, then the field and slider read "Distance in UNIT". | accessibility | `ui/Cardio.kt` `CardioStopSheet` | widget |
| cardio.stop-sheet.past | Logging a past session or editing one adds "Activity" (tap to change, back to this sheet) and a day row with "Day before" / "Day after" (not past today), and the start time becomes tappable; a past log starts as 30 minutes ending now. | sheet | `ui/Cardio.kt` `CardioStopSheet`, `cardioPast`, `cardioEdit`, `withActivity` | widget |
| cardio.stop-sheet.time-pickers | Tapping the start or end time opens the system time picker (12 or 24 hour per the phone); an end before the start means the next day. | control | `MainActivity.kt` `pickCardioEnd`, `pickCardioStart`; `ui/Cardio.kt` `durationEndingAt` | phone |
| cardio.stop-sheet.delete | Editing a finished session shows "Delete cardio" beside "Save cardio", which asks the discard confirmation. | control | `ui/Cardio.kt` `CardioStopSheet` | widget |
| cardio.delete-undo | Deleting a session shows "Deleted session" with Undo for 8 s. | control | `MainActivity.kt` (`SheetState.Delete`, `Deletion.Cardio`) | widget |
| cardio.notice-stop | The ongoing notification's Stop action opens the app on the Workout tab with the stop sheet. | notification | `MainActivity.kt` `onNewIntent` (`CardioNotice.ACTION_STOP`) | phone |
| stretch.screen | Stretching part: "Your routines" (each custom routine, then "New routine"), "Routines" (After workout, the popular five, the rest behind Show more), then "Moves" with area chips and every move; bottom "Start routine" (disabled for an empty routine). | screen | `ui/Stretch.kt` `StretchScreen` | golden |
| stretch.routine-row | Routine row: name, "Default" for the one set in Settings, "N min · N moves", a check on the selected one (a tap selects it), and a chevron "Open NAME" that pushes its page. | control | `ui/Stretch.kt` `StretchScreen` (`RoutineRow`), `routineMeta` | widget |
| stretch.show-more | "Show more" / "Show less" row reveals the rest of the built-in routines; open when the default is among them. | control | `ui/Stretch.kt` `StretchScreen`; `ui/Components.kt` `ShowMoreRow`, `Disclosed` | widget |
| stretch.after-workout | The "After workout" routine is built from the day's workout and always comes first. | background | `stretch/StretchRoutine.kt` `StretchRoutines.all`, `afterWorkout` | widget |
| stretch.area-chips | Moves filter: "All" and one chip per body area, solid with a small radius (never a pill, never glass), accent when selected; tapping the selected one clears it; scrolls sideways. | control | `ui/Stretch.kt` `AreaChip` | golden |
| stretch.move-row | Move row: still figure thumbnail, name, "AREA · N sec", chevron; a tap opens the move preview. | control | `ui/Stretch.kt` `StretchScreen`, `MoveThumb` | golden |
| stretch.move-preview | Move preview dialog over a scrim: area tag, "Close" (x), name, "Hold N sec", the move playing, its cue, and "Close"; a tap on the scrim closes it; holds the pages still. | sheet | `ui/Stretch.kt` `MovePreviewDialog` | golden |
| stretch.new-routine | "New routine" asks a name (StretchName sheet) and opens the new routine's page. | control | `MainActivity.kt` (`SheetState.StretchName`); `ui/Sheets.kt` `SheetContent` | widget |
| stretch.routine-page | Routine page: Back, name (2 lines), "N min · N moves", for a built-in routine its description with "Goal" and "When"; its moves with thumbnail, area and hold; "Start routine". A built-in move opens the preview; "Duplicate routine" copies it as "My NAME" and opens the copy. | screen | `ui/Stretch.kt` `StretchRoutineScreen`, `RoutineAbout` | golden |
| stretch.routine-page.custom | A custom routine: a move's hold in the accent opens the hold sheet; "Add move" opens the move picker; Edit mode shows Name (rename sheet), reorderable removable move rows and "Delete routine" (red, asks to confirm). | control | `ui/Stretch.kt` `StretchRoutineScreen`; `ui/Splits.kt` `EditButton`, `EditRows` | widget |
| stretch.player | Guided player: Back, routine name and "Move N of M", a 4 dp progress bar, the move's figure (mirrored on side 2, paced for dynamic moves), area tag and "Side 1" / "Side 2", move name, cue, the countdown ring, and a "Next" card (or "Last move"). | screen | `ui/Stretch.kt` `GuidedStretchPlayerScreen` | golden |
| stretch.player.controls | Bottom controls: "Previous move" (dimmed on the first), a 56 dp "Pause" / "Resume" button, "Next move"; each cuts off speech. | control | `ui/Stretch.kt` `GuidedStretchPlayerScreen` | widget |
| stretch.player.ring | Countdown ring: grey while getting ready or switching sides ("Get ready", "Switch"), accent during the hold ("sec"); a dynamic move adds an inner ring per phase, the phase name, and "Rep N of M". | animation | `ui/Stretch.kt` `CountdownRing` | golden |
| stretch.player.rolling-number | The countdown digits roll down to the next value (260 ms slide, 180 ms fade in, 120 ms out); read as plain text. | animation | `ui/Stretch.kt` `RollingNumber` | widget |
| stretch.player.screen-on | The screen stays on while the player runs. | background | `ui/Stretch.kt` `GuidedStretchPlayerScreen` (`keepScreenOn`) | phone |
| stretch.player.cues | At each cue the phone taps (30 ms for a tone cue, 50 ms for words) when Haptics is on, and when Sound is on speaks the words with the on-device voice, or beeps, at media volume, ducking music. | haptic | `stretch/StretchCoach.kt` `StretchCoach.play` | phone |
| stretch.player.leave | Leaving mid-routine (Back, the back button or a swipe) logs the moves already held, if any. | background | `ui/Stretch.kt` `GuidedStretchPlayerScreen` (`onLeave`) | widget |
| stretch.complete | "Routine done": "NAME · TIME · N of M moves held", and "Log routine" (or "Close" when none was held). | screen | `ui/Stretch.kt` `RoutineCompleteView` | widget |

## 4. Workout in progress

A lifting workout once started, in either mode: sets and reps, or top sets. Cardio in progress is with the Cardio part (`cardio.run`).

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| top-sets.screen | Log top sets: day title, "Top sets", header lb, Reps, Sets, and one row per exercise (best set weight, reps, set count, check); the current row carries the step pill. A hold's name gets "Seconds" under it. | screen | `ui/TopSets.kt` `TopSetsScreen`, `TopRow`, `topCols` | golden |
| top-sets.row-stack | A name with a word too wide for the room beside the fields, or longer than two lines there, takes its own line above them; a one-sided move's R field sits on the line under L. | accessibility | `ui/TopSets.kt` `TopRow` | golden |
| top-sets.add-exercise | "Add exercise" pill (plus icon) opens the exercise picker without the lines already shown; an added exercise starts from its last top set or a suggested weight. | control | `ui/TopSets.kt` `TopSetsScreen`, `topLines` | widget |
| top-sets.finish | Bottom "Cancel" (no line logged, discards the workout) or "Finish" (opens the duration sheet, with "NAME is not logged" or "N exercises are not logged" when lines are unchecked). | control | `ui/TopSets.kt` `TopSetsScreen`, `AppState.topUnlogged`; `MainActivity.kt` `finishTopFlow` | widget |
| top-sets.check | The check logs the line (Confirm haptic) or clears it (Reject haptic); an empty weight focuses the weight field; labels "Log NAME top set" and "Clear NAME top set"; red when short of the target reps. | control | `ui/TopSets.kt` `TopRow` | widget |
| in-progress.screen | A workout in progress: day title (2 lines max), elapsed minutes, and one block per exercise under a step pill host. | screen | `ui/Screens.kt` `WorkoutScreen` | golden |
| in-progress.exercise-header | Exercise block header: name, "T1 · 5×3+" detail, "In place of NAME" after a swap, plate line for a barbell lift; on the right a "Swap" pill (until a set is logged) and the weight in the accent ("Change NAME weight", opens the weight sheet; grey and not tappable after a swap). Beside or under depending on width. | control | `ui/Screens.kt` `ExerciseBlock`; `ui/Exercises.kt` `BesideOrUnder` | golden |
| in-progress.form-toggle | Per exercise toggle that shows or hides its form figure. | control | `ui/FormView.kt` `FormToggle` | widget |
| in-progress.columns | Column headers "Set", "lb", "Reps" (or "Sec" for a hold) and "RPE"; columns grow to hold their widest number and header at large text. | control | `ui/Screens.kt` `ExerciseBlock`, `setCols`, `fieldCol` | golden |
| in-progress.rpe-toggle | When the row is too narrow (or text above 130%) the RPE column leaves the row and an "Add RPE" / "Hide RPE" toggle ("LABEL for NAME") shows the RPE line under each set; it takes its own row if the header cannot hold it. | control | `ui/Screens.kt` `RpeToggle`, `rpeTucked`, `rowPx` | widget |
| in-progress.warmups | Warm-up rows "W", weight, reps and plate line before a T1 lift (and a split's barbell lift at 6 reps or fewer) when Warm-up sets is on; their check ("Done NAME warm-up N" / "Undo ...") is never logged. | control | `ui/Screens.kt` `WarmupRow`, `Exercise.warmsUp` | widget |
| in-progress.set-row | Set row: number ("3+" for AMRAP), weight field, reps field (placeholder target, "5+" for AMRAP), optional RPE (1 to 9 in halves, or 10), and a 44 dp check; prefilled from the prescription. Labels "NAME set N weight", "NAME set N reps", "NAME set N RPE". | control | `ui/Screens.kt` `SetRow` | widget |
| in-progress.set-check | The check logs the set (Confirm haptic), clears a logged one (Reject haptic), or focuses an empty weight; fill accent when hit, red tint when short; current row's check has an accent ring; "Log NAME set N" / "Clear NAME set N". Editing a logged set's fields re-logs it on focus loss (Confirm haptic on change). | control | `ui/Screens.kt` `SetRow` | widget |
| in-progress.one-sided | A one-sided move: L and R reps fields (R starts from L), the R field on its own line when the row is too narrow. | control | `ui/Screens.kt` `SetRow`, `rightTucked` | widget |
| in-progress.hold-timer | A hold: the reps are seconds with a play/pause timer beside them ("Start timer, NAME set N" / "Stop timer, ..."); it counts up, gives a LongPress haptic at the target, and fills the seconds when stopped. A side plank has one timer per side, one running at a time, tucked under the field when narrow. | control | `ui/Screens.kt` `SetRow`, `timerTucked` | widget |
| in-progress.plate-line | Plates per side under a barbell exercise and under a set whose weight differs, or "Not loadable with your plates"; hidden when Show plates is off. | control | `ui/Screens.kt` `PlateLine` | widget |
| in-progress.step-pill | An accent-tinted pill sits behind the next unlogged set and springs to the next one (damping 1, stiffness 800, about 200 ms, no overshoot); it fades out when none is current; the current row is marked selected for TalkBack. | animation | `ui/StepPill.kt` `StepPillHost`, `Modifier.stepPill`, `pillFill` | widget |
| in-progress.record | A set that beats the lift's best (or a hold no earlier one matched) plays the record celebration from the check, "New record: NAME N lb". | animation | `ui/Screens.kt` `SetRow`; `ui/Celebration.kt` `RecordPill` | widget |
| in-progress.rest-bar | While resting the bottom bar shows the time left, the rest label ("Rest after squat set 2" / "last set"), a draining 4 dp bar and "Skip rest"; above 130% text the label moves under the time. It cross-fades with "End workout" (in 120 ms, out 80 ms; a cut when animations are off). | control | `ui/Screens.kt` `RestOr`, `RestBar`, `restLabel` | widget |
| in-progress.rest-start | Logging a set that is not the last unlogged one starts the rest for its tier (rest times from Settings); clearing it cancels that rest. | background | `MainActivity.kt` `onLog`/`onClear`; `ui/Screens.kt` `startsRest` | oracle |
| in-progress.clear-undo | Clearing a logged set shows the undo bar "Cleared NAME set N" ("Cleared NAME" in top sets) for 8 s; Undo restores it at its original time. | control | `MainActivity.kt` `onClear`, `Undo` | widget |
| in-progress.end | "End workout": with unlogged sets asks the End confirm sheet; then asks for a new 5RM when a GZCLP reset is pending; then finishes and cancels any rest. | control | `MainActivity.kt` `endFlow`, `finishWorkout`; `ui/Screens.kt` `unloggedSets` | widget |
| in-progress.still-lifting | A workout with no set for 3 hours raises "Still lifting?": "Last set: WHEN." or "Started, no sets logged: WHEN.", "Finish the workout there, or keep going."; Keep going leaves it open for this workout, Finish workout ends it at that time. | sheet | `ui/StillLifting.kt` `StillLiftingSheet`, `stillLifting`; `MainActivity.kt` | widget |

## 5. History

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| history.screen | History: large title over a fixed header with the Week, Month, All switch; three swipeable pages; the chosen view and week survive leaving the tab. | screen | `ui/History.kt` `HistoryScreen`; `MainActivity.kt` (`historyView`, `historyWeek`) | widget (pushed from Home's Progress tab until the Wave 5 shell) |
| history.week.nav | Week header: "Week before" (disabled before the first logged day) and "Week after" (disabled on this week) around "This week", "Last week" or "Nov 2–8" / "Oct 26–Nov 1". | control | `ui/Week.kt` `WeekView`, `weekLabel` | widget |
| history.week.empty | A week with nothing: "Nothing logged this week", "Workouts, cardio, stretches, weigh-ins and meals show up here, totaled for the week.", and "Go to this week" for a past week. | empty state | `ui/Week.kt` `WeekView` | widget |
| history.week.totals | Time by kind: an 8 dp split bar in the three kind colors, then Lifting, Cardio and Stretching rows with a colored dot, "N workouts / sessions / stretches", minutes, and the change ("+25 min", "−1 hr 6 min", "0 min"); footer "Change from the week before". | control | `ui/Week.kt` `WeekView`, `signedMinutes` | golden |
| history.week.calendar | The week's seven days, Monday first: weekday headers (short names, or letters with the full name spoken when they do not fit), day numbers, today on a foreground circle, future days grey, one 4 dp dot per kind trained. Each day reads "Today, Lifting 52 min, cardio 30 min on Nov 3". | control | `ui/Week.kt` `WeekView`; `ui/DayMarker.kt` `WeekdayRow`, `Weekday`, `DayCell`, `dayLabel` | golden |
| history.week.kind-colors | Kind colors at fixed blue, orange and pink hues, each tuned so the mark clears 3:1 on page and card and the day number reads 4.5:1; falls back to the foreground. | accessibility | `ui/DayMarker.kt` `kindColors`, `KindColors` | widget |
| history.week.volume | "Sets by muscle group": Chest, Pull, Shoulders, Legs, Arms, Core with sets "N of 10" and a 6 dp bar with a 2 dp target tick on one shared scale; groups at 0 left out, section hidden when all are 0. | control | `ui/AddExercise.kt` `WeeklyVolumeSection`, `volumeBars`, `weeklyMuscleGroupSets` | golden |
| history.week.cardio | "Cardio": per activity "N sessions · 6.2 mi" and time. | control | `ui/Week.kt` `ActivityTotals` | golden |
| history.week.lifts | "Lifts": each lift with "NAME · T1 5×3" and "W × R vs W × R, DATE", the change in est. 1RM ("+5 lb", seconds for a hold) or "First time"; a tap opens the lift's page. | control | `ui/Week.kt` `WeekView` | widget |
| history.week.body-meals | Body weight average with "+0.4 lb" change, and Meals count with change. | control | `ui/Week.kt` `WeekView`, `ValueRow` | golden |
| history.month.grid | Month: "MONTH YYYY" with "Previous month" / "Next month", weekday headers, and day cells whose dots are sized by minutes (4, 7, 9 dp for under 30, 30 to 59, 60 or more); a day with training opens its workout, or its cardio when that is all. | control | `ui/Upcoming.kt` `MonthGrid`; `ui/DayMarker.kt` `DayCell`, `dotSize` | golden |
| history.month.stats | Month numbers: Sessions, Per week (one decimal), and "Average session" for Lifting, Cardio and Stretching ("None" when there were none). | control | `ui/Upcoming.kt` `MonthGrid` | golden |
| history.all.empty | All with nothing: "No workouts yet", "Workouts and cardio show up here once you finish them." | empty state | `ui/History.kt` `AllHistory` | widget |
| history.all.average | The average workout ("average workout" or "average of the last 16 workouts") over a bar chart of the last 16 workouts' minutes with a dashed average line, the newest bar in the accent. | control | `ui/History.kt` `AllHistory`, `BarChart`, `barSummary` | golden |
| history.all.search | "Search workouts" matches a workout's title or any exercise in it, and a cardio session's name or activity; "No workouts match “TEXT”" when none does. | control | `ui/History.kt` `AllHistory`; `ui/Library.kt` `SearchField` | widget |
| history.all.list | Header "N workouts", "N cardio sessions" or "N lifting · N cardio"; rows newest first: a workout (title, "DATE · exercises", quick logs "Push-up · 2 × 20", minutes except for a one-off) opens its page; a cardio session (name, date, time, distance, pace, kcal, minutes) opens its edit sheet. | control | `ui/History.kt` `AllHistory`, `setsLine` | widget |
| history.all.swipe-delete | Swipe a row left to delete it ("Delete"), with the delete confirmation. | gesture | `ui/History.kt` `AllHistory`; `ui/Swipe.kt` `SwipeToDelete` | widget |
| session.screen | A workout's page: Back, title, date, then a "Duration" row with its start to end span and minutes (not for a one-off); a tap opens the workout time sheet. | screen | `ui/History.kt` `SessionScreen` | golden |
| session.left-running | "Left running" with the time after the last set, red at 15 minutes or more (not for top sets or quick logs). | control | `ui/History.kt` `SessionScreen`, `LONG_AFTER_LAST_SEC` | widget |
| session.sets | Each exercise under "NAME · T1 5×3" (quick log: just the name): rows "Set N", "4:48 rest", "W lb × R" (short reps in red, "+" for AMRAP), "RPE N". Matching sets fold into "4 × 3 at 270 lb", opening on a tap with a turning chevron. | control | `ui/History.kt` `SetList` | widget |
| session.top-sets | A top-sets workout lists one row per exercise ("W lb × R", short in red); a tap opens the lift's page. | control | `ui/History.kt` `SessionScreen` | widget |
| session.swipe-delete | Swipe an exercise's card (or top-set row) left to delete it ("Delete NAME"); deleting a workout's only exercise leaves the page. | gesture | `ui/History.kt` `SessionScreen`; `MainActivity.kt` (`Deletion.Exercise`) | widget |
| charts.pick | Every chart: tap pins the nearest point (within 24 dp; SegmentTick haptic), tap again or on empty plot clears; a sideways drag scrubs with a SegmentFrequentTick haptic per point and clears on release; a vertical drag scrolls the page. | gesture | `ui/ChartPick.kt` `chartPick`, `nearestPoint` | widget |
| charts.readout | The picked point's readout sits in a band above the plot (never over the data), centered on the point and kept inside: date and note, then each value after a dot in its series' color. | control | `ui/ChartPick.kt` `readoutBand`, `callout`, `ReadoutText` | golden |
| charts.a11y | A chart reads as one sentence ("Body weight, 140 points, Jun 1 to Nov 30. ..."), its picked point as its state, with "Next point" and "Previous point" actions. | accessibility | `ui/ChartPick.kt` `chartPick`, `stepPick`; `ui/History.kt` `lineSummary`, `barSummary` | widget |
| charts.line | Line chart: points at their dates, axis as wide as its widest label (48 dp minimum) on a 1, 2, 2.5 or 5 step, dots when 20 points or fewer, rings for top-sets days, end labels with name and value (stacked when tight), first and last dates under the ends. | control | `ui/History.kt` `LineChart`, `EndLabels`, `niceStep`, `decimals` | golden |

## 6. Exercises, a lift's page, body weight and Strength

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| exercises.screen | Exercises tab: large title, a pinned search and filter header, the muscle map, Body weight and Strength rows, then "Lifts" (logged, newest first, with Estimated 1RM) and "More exercises" ("All exercises" with none logged) A to Z; bottom "Log weight" (plus icon). Scroll, query and filters survive opening a lift. | screen | `ui/Exercises.kt` `ExercisesScreen`; `MainActivity.kt` (`exercisesList`, `exercisesQuery`, `exercisesFilter`) | golden (pushed from Home's Exercises tab until the Wave 5 shell) |
| exercises.pinned-find | The search field and filter pills stick under the small bar once scrolled, on the page color. | control | `ui/Exercises.kt` `ExercisesScreen` (`stickyHeader`), `TitleAbove` | widget |
| exercises.search | "Search exercises": a magnifier, placeholder, "Clear search" (x) once typed; matching forgives case, accents, spaces, hyphens and a plural s; punctuation alone finds nothing; typing hides the map and rows. | control | `ui/Library.kt` `SearchField`, `matches`, `fold` | widget |
| exercises.filters | Two filter pills "All muscles" / "All equipment" (accent fill once set, chevron down, spoken "Muscle: X", "Choose muscle") and "Clear" ("Clear filters") once either is set; each opens a sheet listing "All ..." then the choices, the set one checked and selected. | control | `ui/Library.kt` `FilterPills`, `FilterPill`, `FilterSheet`, `LibraryFilter`, `filterChoices` | widget |
| exercises.no-match | No result: "No exercises match “TEXT”" or "No exercises match these filters", then "Clear the filters to search every exercise." / "Clear them to see every exercise." with "Clear filters", or "Check the spelling, or try part of the name.". | empty state | `ui/Exercises.kt` `ExercisesScreen` | widget |
| exercises.muscle-map | Muscle map, front and back of the chosen body, shaded by the span's sets (Day, Week, Month segmented); switching span cross-fades with a blur (200 ms in, 130 ms out); key "0 to N sets" or "No sets"; reads "Muscles worked: ...". | control | `ui/MuscleMap.kt` `MuscleChart`, `MuscleScale`; `ui/Exercises.kt` | golden |
| exercises.muscle-tap | Tap a muscle: it outlines and a callout beside it shows its name and sets; a tap elsewhere hides it. | gesture | `ui/MuscleMap.kt` `MuscleChart`, `Callout`, `muscleAt` | widget |
| exercises.body-weight-row | "Body weight" row: "7-day average N lb" or "No weigh-ins yet", the latest weight and its date; pushes Body weight. | control | `ui/Exercises.kt` `ExercisesScreen` | widget |
| exercises.strength-row | "Strength" row (once squat, bench or deadlift is logged): "Total N lb among lifters like you" with its percentile ("72nd"), or "Your lifts among lifters like you"; pushes Strength. | control | `ui/Exercises.kt` `ExercisesScreen`; `ui/Standing.kt` `ordinal` | widget |
| exercises.row | Exercise row: a 56 dp still figure, name, "Best W lb × R, DATE" (or primary muscles for an unlogged one), est. 1RM, chevron. | control | `ui/Library.kt` `FigureRow`, `FigureWell`, `Still`, `primaryMuscles` | golden |
| exercises.row-zoom | Opening a lift from its row grows the page out of the row (spring damping 1, stiffness 300, page fades in over the first 30%, tabs dim 20%) and Back shrinks it into the row, following the finger in a back swipe; the figure rides along as a shared element. Pages opened from elsewhere slide. | animation | `ui/BackStack.kt` `Zoom`, `zoomSource`, `zoomFrom`, `zoomFrame`; `ui/Library.kt` `FigureRow`, `Modifier.sharedFigure`; `ui/Motion.kt` `zoomSpring` | widget |
| lift.screen | A lift's page: Back, name as a heading, its figure in a 16:10 well playing and slowly circling ("Show NAME in 3D"; a dumbbell for a custom exercise), "How to do it", the muscles it works, and "Add to split" and "Quick log" (disabled before the program starts). The parts from the log (Progress, Next time, Last workout) follow only once it is logged. | screen | `ui/Exercises.kt` `ExerciseScreen`; `ui/Library.kt` `FigureWell`, `Play` | golden |
| lift.3d-sheet | The 3D sheet: name, "Drag to turn it, double-tap to reset.", the figure 380 dp tall in step with the page, "Close". | sheet | `ui/Exercises.kt` `ExerciseScreen` (`viewing`) | widget |
| lift.figure-gestures | On a live figure: drag turns it around, double-tap resets the angle; reads "3D exercise form. Drag to look around it, double-tap to reset."; the worked muscles glow brighter at the rep's far end. | gesture | `ui/FormView.kt` `FormView`, `Orbit` | widget |
| lift.ladder | "Learn in this order": the ladder's steps numbered, the current one bold with "This one" (or "Without weight" / "Without help"), "Master first" before it and "Next" after; another step opens its page in place, keeping the ladder and figure where they were on screen. | control | `ui/Exercises.kt` `Ladder`, `LadderTap`, `Tallest` | widget |
| lift.muscles | "Muscles worked": the map with what it trains shaded and what helps outlined, a key "Trains" / "Helps"; a tapped muscle says "Trains", "Helps" or "Not worked". | control | `ui/Exercises.kt` `ExerciseScreen`; `ui/Library.kt` `TargetKey`, `targetWork`, `targetSay` | golden |
| lift.add-to-split | "Add to split" sheet: "Pick the day NAME goes on." and each split's days ("N exercises" or "No exercises"; "Added" with a check where it already is); with no split, "Make a split first, then add NAME to one of its days." and "New split". After adding, "Added to DAY in SPLIT." shows under the buttons. | sheet | `ui/Library.kt` `AddToSplitSheet`; `ui/Exercises.kt` | widget |
| lift.quick-log | "Quick log" on the page opens the quick log sheet on this exercise. | control | `ui/Exercises.kt` `ExerciseScreen` (`logging`) | widget |
| lift.progress | "Progress" with a Weight / Per body weight / Percentile switch (Percentile for squat, bench and deadlift); opened from Strength it starts on Percentile and scrolls to the numbers. | control | `ui/Exercises.kt` `Logged` | widget |
| lift.weight-view | Weight view: "N lb estimated 1RM, up N lb since DATE" (or "down", "same as"), or with a tested max two stats "Estimated 1RM" and "Tested 1RM" ("Heaviest single, DATE"), read as one each; the chart of Est., Top and Tested lines with rings for top-sets days and "That workout: Est. N lb, Top N lb"; footer "Each point is your best of the two weeks up to it, so a light day does not pull it down." | control | `ui/Exercises.kt` `Logged`, `MaxStat`, `testedMax`, `testedMaxes` | golden |
| lift.record-max | "Record a max" (not for bodyweight moves) opens a quick log of one single; footer "Log a single: your heaviest is your tested 1RM." | control | `ui/Exercises.kt` `Logged` | widget |
| lift.relative-view | Per body weight: "1.45×" "body weight, up 0.12 since DATE", its chart, "Estimated 1RM N lb at N lb body weight", "N earlier workouts before your first weigh-in"; without a weigh-in "No body weight yet" with "All before your first weigh-in on DATE" or "Log your body weight to see this lift per body weight." and "Log weight". | control | `ui/Exercises.kt` `RelativeStrength` | widget |
| lift.percentile-view | Percentile view: "72nd percentile", "Estimated 1RM N lb, more than 72% of PEERS", the peers' curve (tap or drag reads any percentile's weight and body-weight multiple; 10th, median, 90th marked; "You N lb"), a Strength row ("Set your birth year, and see all three lifts" / "All three lifts and your total") and the OpenPowerlifting source footer; without body weight "Log your body weight to see percentiles." | control | `ui/Standing.kt` `LiftStanding`, `StandingBlock`, `StandingCurve`, `normsSource` | golden |
| lift.hold-progress | A hold: "45 s" "longest hold last workout, at N lb" and a chart of the longest hold per workout ("Held"). | control | `ui/Exercises.kt` `HoldProgress` | golden |
| lift.hold-legacy | A hold logged before the move was a hold (reps and no seconds, such as an old plank) shows its reps as seconds in History, the lift's page and the Exercises list; only sets with seconds count toward the longest hold. | background | `log/Stats.kt` `SetLogged.count`, `longestHold` | golden |
| lift.bodyweight-factor | A bodyweight move (not a hold): "Bodyweight factor N%" row; tapping edits "Factor (%)" ("Default N%") with "Save factor". | setting | `ui/Exercises.kt` `Logged` (`editingFactor`) | widget |
| lift.next-time | "Next time": GZCLP T1, T2, T3 "5×3+ at N lb", a split's wave or the cycle's "Week N of 3, 3×10 at N lb", and for a bodyweight move "Progression". | control | `ui/Exercises.kt` `nextTime` | widget |
| lift.last-workout | "Last workout · TITLE, DATE" with its sets (folded when alike), or "Top set" and "Sets" for a top-sets day. | control | `ui/Exercises.kt` `Logged`; `ui/History.kt` `SetList` | widget |
| body-weight.screen | Body weight page: Back, "Body weight", "N lb" "7-day average, up N lb since DATE", the chart of Day (thin) and Avg lines, "Weigh-ins" newest first ("Later that day, not counted" for a second one); bottom "Log weight". | screen | `ui/Exercises.kt` `BodyWeightScreen` | golden |
| body-weight.empty | No weigh-ins: "No weigh-ins yet", "Log your first weigh-in to see your trend." | empty state | `ui/Exercises.kt` `BodyWeightScreen` | widget |
| body-weight.edit-delete | Tap a weigh-in to edit it in the weigh-in sheet; swipe left to delete ("Delete"), then "Deleted weigh-in" with Undo. | gesture | `ui/Exercises.kt` `BodyWeightScreen`; `MainActivity.kt` `deleteWeighIn` | widget |
| strength.screen | Strength page: the total's percentile and curve ("Total N lb"), or "No total yet" "Log X and Y to rank your total"; "Lifts" with each lift's rated number ("Tested 1RM 315 lb" / "Not logged yet") and percentile, opening its Percentile view; "Compared as" Gender, Body weight ("None"), Birth year rows; footer "Gender is under Settings, Appearance. Body weight is your latest 7-day average. Height is not used: no meet records it."; without body weight "No body weight yet" and "Log weight". | screen | `ui/Standing.kt` `StrengthScreen` | golden (pushed from Exercises and from Settings, Account) |
| strength.birth-year | Birth year row: "Earlier birth year" / "Later birth year" (90 to 13 years back) around the year or "Not set" (first tap sets the default), and "Clear birth year" once set. | setting | `ui/Standing.kt` `BirthYearRows` | widget |

## 7. Food and water

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| food.screen | Food tab: large title, "Day before" / "Day after" (not past today) around "Today" or the date, then Water, Packaged food, and the day's meals; bottom "Take photo" (camera icon, primary) and "Choose photo" (image icon). A past day stays chosen until a meal lands on today. | screen | `ui/Food.kt` `FoodScreen`; `MainActivity.kt` (`foodDay`) | golden |
| food.error | A red line under the day: "No camera app found.", "Meal not saved: REASON" or "Photo not added: REASON". | error | `ui/Food.kt` `FoodScreen`; `MainActivity.kt` `launchCamera`; `AppModel.kt` (`mealError`) | widget |
| food.water-row | "Water" row: a 24 dp ring of the day's intake against its goal, "Water intake", "N / GOAL ml", a "+CUP ml" pill ("Log CUP ml of water", cup size default 250) that logs a cup and shows "Logged CUP ml" with Undo; the pill goes under the labels above 130% text; a tap opens the water tracker. | control | `ui/Food.kt` `FoodScreen` | widget |
| food.packaged | "Packaged food": each scanned food that day (name, "TIME · BRAND · N kcal"), opening its sheet, then "Scan barcode". Scans live in the log, so they show after a restore without photos. | control | `ui/Food.kt` `FoodScreen` | widget |
| food.meals-empty | No meal: "No meals yet today" (today) or "No meals logged". | empty state | `ui/Food.kt` `FoodScreen` | widget |
| food.meal-rows | "N meals" ("1 meal"): one row per meal of that day: a 72 dp photo ("Meal at TIME"), the confirmed foods (or the time), "TIME · N photos · LOW–HIGH kcal". | control | `ui/Food.kt` `FoodScreen`, `MealPhoto`, `mealKcal` | golden |
| food.take-photo | "Take photo" opens the system camera through a FileProvider URI into the app's cache; a confirmed shot opens the new meal sheet (or joins the meal being added to). | control | `MainActivity.kt` `launchCamera`, `camera` (`TakePicture`) | phone |
| food.choose-photo | "Choose photo" opens the system photo picker for several images; the meal takes the earliest usable capture time (within a week, not in the future), else now with a note: "This photo does not say when it was taken. Set when you ate it.", "This photo's time is in the future. ..." or "This photo was taken DATE, over a week ago. ...". | control | `MainActivity.kt` `gallery` (`PickMultipleVisualMedia`); `ui/Food.kt` `pickedTime`, `photoTimeNote` | phone |
| food.add-meal | New meal sheet: one photo 180 dp tall or a sideways row of them, "Day before" / "Day after", the time as a pill (system time picker), "Add another photo", and "Save meal" ("Choose an earlier time", disabled, when in the future). | sheet | `ui/Food.kt` `AddMealSheet`; `MainActivity.kt` `pickMealTime` | widget |
| food.meal-sheet | Meal sheet: time title, "N photos · LOW–HIGH kcal" for several, each photo up to 320 dp tall with its estimates (paged with "Previous photo" / "Photo N of M" / "Next photo" when several), "Take photo" / "Choose photo" to add one, and pinned "Delete meal" (danger) and "Save meal"; a hairline over them while the list scrolls. | sheet | `ui/Food.kt` `MealSheet`, `MealPhotoMax` | widget |
| food.estimates | Per photo: "Confirmed estimate" with its label, "LOW–HIGH kcal" and "Edit"; "Top estimates" (or "Other suggestions") with three guesses (label, why such as "Logged N times", range), a tap confirming one (check on the confirmed); "Custom estimate"; "Remove photo" (red) when the meal has several. | control | `ui/Food.kt` `PhotoEstimates` | widget |
| food.estimate-edit | "Edit estimate": "Food name" field, Low and High kcal rows (25 kcal steps, typed values; High stays above Low), "Cancel" and "Save" (blank name saves as "Meal"); leaving with an open changed edit saves it. | control | `ui/Food.kt` `PhotoEstimates`, `KcalRow`, `editedRange` | widget |
| food.delete-meal | "Delete meal" (and "Remove photo") asks to confirm, then removes the meal or photo and its gallery copy. | sheet | `MainActivity.kt` (`SheetState.Meal`); `ui/Sheets.kt` `SheetContent` | widget |
| food.scan.notice | First scan only: "Before you scan", "To find the product, the app sends its barcode, and nothing else, to Open Food Facts.", Cancel or "Scan barcode". | sheet | `ui/Food.kt` `ScanSheet` (`ScanStage.Notice`); `Prefs.scanNoticeSeen` | widget |
| food.scan.looking | "Looking up barcode", "Asking Open Food Facts about DIGITS.", Cancel; a result after the sheet closed is dropped. | sheet | `ui/Food.kt` `ScanSheet` (`Looking`); `MainActivity.kt` `scanBarcode` | widget |
| food.scan.found | Found: product name, "BRAND · Open Food Facts", "N kcal per serving", a servings stepper (0.5 to 20 in halves, "serving"/"servings"), "Add N kcal" which logs it on the chosen day. | sheet | `ui/Food.kt` `ScanSheet` (`Found`), `servingsText` | widget |
| food.scan.problems | Problems with "Take photo" and "Scan again": "Scanner unavailable", "Product not found", "No calories listed", "No connection", "Lookup failed", each with its sentence. | error | `ui/Sheets.kt` `ScanStage`; `ui/Food.kt` `ScanSheet` | widget |
| food.scanned-sheet | A scanned food: name, source, Calories, Servings, Time, Barcode rows, "Remove food" (danger) and "Done"; Remove asks "Remove this food?" "It comes off this day's food. Scan it again to add it back." | sheet | `ui/Food.kt` `ScannedSheet` | widget |
| food.classifier | Each photo gets the on-device LiteRT classifier's top three of 312 food labels with calorie ranges, ranked first by foods confirmed on similar photos ("guesses that learn"). | background | `food/Classifier.kt` `Classifier.guesses`; `food/FoodMemory.kt` | phone |
| food.gallery-copy | With Save to gallery on, each meal photo is copied to Pictures/Food; deleting the meal deletes the copy. | background | `food/GalleryExport.kt`; `Prefs.saveToGallery` | phone |
| water.screen | Water tracker: opened from the Water row (Back or the nav row returns to Food), "Water" large title, the cup size slider, the cup, the day's ring, and the day's log; bottom "Log CUP ml" logs one cup with a long-press haptic. | screen | `ui/Water.kt` `WaterScreen`; `ui/Food.kt` `FoodScreen` (`showWaterTracker`, BackHandler) | golden |
| water.goal | The goal is the override from Settings or else the recommended goal from the latest weigh-in (2,500 ml with no weigh-in). | setting | `log/Water.kt` `WaterLog.goalMl`, `recommendedMl`; `AppModel.kt` `waterGoalMl` | oracle |
| water.cup-slider | Cup size slider: 100 to 1,000 ml in 50 ml stops, labeled with the vessel ("Espresso cup", "Tumbler", "Tall glass", "Bottle", "Jug") and "N ml"; while pouring the label reads "+ N ml"; the size saves as the cup size setting. | control | `ui/Water.kt` `CupSizeSlider`, `vesselName`; `AppModel.kt` `chooseWaterCup` | widget |
| water.step-slider | Step slider: a press on the track jumps there, a drag from the thumb keeps its grab offset; a two-way value shows a tick at its origin and fills from it; TalkBack sets the stop. | gesture | `ui/Water.kt` `StepSlider` | widget |
| water.cup-morph | The cup's outline morphs between five keyframe vessels by size, the espresso handle folding flat by halfway to the tumbler. | animation | `ui/Water.kt` `MorphingCup`, `interpolatePoints`, `KEYFRAMES` | golden |
| water.cup-tap | A tap on the cup logs one full cup (long-press haptic); TalkBack names it "Log one cup" with the custom action "Log CUP ml". | gesture | `ui/Water.kt` `InteractiveCup` | widget |
| water.cup-pour | Dragging up on the cup fills it to the finger with a moving wave, a text-handle haptic each 50 ml; letting go at 10% or more logs that share of the cup (long-press haptic), less springs back over 320 ms. | gesture | `ui/Water.kt` `InteractiveCup` | phone |
| water.ring | Day ring card: percent in a 68 dp ring (200 ms fill), the day label, "N / GOAL ml", and today only when the water reminder is on, "N ml behind pace" (red over 500 ml) or "On pace"; TalkBack reads it as one sentence. | control | `ui/Water.kt` `WaterDailyRing`, `ringAmount`, `paceText` | golden |
| water.log | "Log (N)": the day's entries newest first (time, "N ml"), then "Undo N ml" which removes the newest; with no entries the group is absent. | control | `ui/Water.kt` `WaterScreen` | widget |

## 8. Social

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| social.signed-out | Social tab signed out: "Social", "Add friends by code to see each other's lifts and compare your best sets." and "Sign in with Google" ("Signing in…" while it runs), with the sign-in notice under it. | screen | `ui/Social.kt` `SocialTab`, `SocialScreen` | golden (Social is pushed from Settings, Account until the Wave 5 shell) |
| social.reads-when-shown | Social reads the server only while its tab is on screen and the user is signed in. | background | `ui/Social.kt` `SocialScreen` (`LocalTabShown`) | widget |
| social.loading | Before the first read finishes: "Loading friends…", never an empty friends list. | empty state | `ui/Social.kt` `SocialScreen` | widget |
| social.problem | A failed read shows a row "Try again" (or "Sign in again" when the server signed the user out) over its reason: "No connection, so friends could not load.", "The server did not answer, so friends could not load.", the "may be out of date" forms when an older circle shows, or "Signed out on the server. Sign in again to see friends." | error | `ui/Social.kt` `Problem`, `problemLine` | widget |
| social.name-step | First visit after sign-in: "Choose the name friends see beside your lifts. Saving it gives you a friend code to share.", a name field ("Your name", 1 to 40 characters, prefilled from the Google name), the failure in red, and "Save name" ("Saving…"). | screen | `ui/Social.kt` `NameStep`, `displayName` | widget |
| social.notice | The last action's failure in red over the groups (or in the open sheet): "No one has that code. Check it with your friend.", "That is your own code.", "You have 20 requests no one has answered. Cancel one to send another.", "Too many codes were not found in the last hour. Try again later.", or "No connection, so ..." / "The server did not answer, so ..." / "Sign in again first, so ..." / "Could not finish, so ... Try again in a minute." | error | `ui/Social.kt` `Circle` (`SocialUi.notice`); `account/SocialModel.kt` `failed` | widget |
| social.requests | "Requests": each sender's name with "Decline" and "Accept" (or "Accepting…" / "Removing…" on that row only), footer "A name is what its sender typed, not proof of who they are."; absent with none. | control | `ui/Social.kt` `Circle`, `Beside` | widget |
| social.friends | "Friends": one row per friend (name breaking at hyphens, busy label under it) opening their page, 50 at a time with "Show more", then "Add a friend" (plus icon). | control | `ui/Social.kt` `Circle`, `FRIENDS_PAGE`, `wrapping` | widget |
| social.friends-empty | No friends: only "Add a friend", with the footer "Friends see when you train and for how long, and for each exercise your best set, how many sets you did and your estimated 1RM. Never your food, water or body weight." | empty state | `ui/Social.kt` `Circle` | widget |
| social.sent | "Sent requests": each code sent from this phone as "XXXX-XXXX" (or "Sent from another phone") with "Cancel", footer "Nothing is shared until they accept."; absent with none. | control | `ui/Social.kt` `Circle`, `showCode` | widget |
| social.you | "You": "Friend code" over the code (or "No code yet") with "Share", and "Name" with the current name opening the rename sheet; footer "Give your code to a friend so they can send you a request." | control | `ui/Social.kt` `Circle` | widget |
| social.share-code | "Share" opens the system share sheet with "Add me as a friend in Repsilon with my friend code XXXX-XXXX." | control | `ui/Social.kt` `share` | phone (Flutter gap: Share does nothing until a share channel lands) |
| social.sharing-line | Why friends may not see new workouts: backup deleted, logs diverged, backup full, backup stuck, or 10,000 lifts shared; one footer, or none. | error | `ui/Social.kt` `sharingLine` | widget |
| social.beside-wrap | A row's trailing pills sit beside its text while the widest word fits, else on their own line under it at the trailing edge (320 dp, 200% text). | accessibility | `ui/Social.kt` `Beside` | widget |
| social.bidi | Other people's names are isolated (U+2068/U+2069) inside every sentence so a right-to-left name cannot reorder it. | accessibility | `ui/Social.kt` `iso` | oracle |
| social.friend-code-parse | A typed code ignores case, spaces and dashes and reads O, I and L as 0, 1 and 1; it is 8 characters of Crockford base 32. | control | `ui/Social.kt` `friendCode` | oracle |
| friend.screen | Friend page: nav row, the friend's name, score "N–M", "You lead NAME." / "NAME leads you." / "You and NAME are even.", "Closest: LIFT, you lead by N lb" (or trail, or even), "Best estimated 1RM, lb", the lead bars, and "Remove friend" (red) with "You stop seeing each other's lifts at once." | screen | `ui/Social.kt` `FriendPage`, `FriendScreen`, `Friend`, `score`, `leadSentence`, `closest` | golden |
| friend.loading | While their lifts load: "Loading lifts…"; a failed read shows the Social problem row. | empty state | `ui/Social.kt` `FriendScreen` | widget |
| friend.not-friends | Signed out, or no longer friends: "Not friends", "You no longer share lifts with this person.", "Back to Social". | empty state | `ui/Social.kt` `FriendScreen` | widget |
| friend.no-common | No shared lifts: "You and NAME have no lifts in common yet. Lifts pair up when you both log the same exercise." | empty state | `ui/Social.kt` `Friend` | widget |
| friend.matchups | Matchups pair exercises both logged by id (holds excluded), each side's best estimated 1RM of all time; squat, bench press, deadlift first, then by name. | control | `ui/Social.kt` `matchups` | oracle |
| friend.lead-bars | Lead bars: header "You", friend's name, "Lead"; per lift its name, the user's value, a split bar (leader strong, trailer pale, a tick at even; each side keeps at least 4% so a 1 lb lead still shows both), the friend's value and the signed lead; assisted lifts use a minus sign and invert the share. | control | `ui/Social.kt` `LeadBars`, `SplitBar`, `Matchup.share`, `num` | golden |
| friend.lead-bars.a11y | Each split bar reads "You lead by N lb", "NAME leads by N lb" or "Even". | accessibility | `ui/Social.kt` `SplitBar` | widget |
| friend.trend | Tapping a lift row opens under it (chevron turns 90 degrees) a two-line chart "You" vs the friend's name (cut to 12 characters) of each side's weekly best over at most 52 weeks, with "Each point is the best of a week, over the last 52 weeks at most." | control | `ui/Social.kt` `LeadBars`, `trend`, `short`; `ui/Components.kt` `Disclosed` | widget |
| social.sheet.add | "Add a friend": the consent sentence "The person with this code will see when you train ...", a "Friend code, e.g. 7K3M-9QAZ" field (capitals, no autocorrect, up to 16 characters), the failure in red, Cancel and "Send request" ("Sending…") enabled once the code parses; it stays open on failure. | sheet | `ui/Social.kt` `SocialSheet`, `SocialSheetContent`, `CodeField`, `Confirm` | widget |
| social.sheet.rename | "Change your name", "Friends see this name beside your lifts.", name field, Cancel and "Save name" ("Saving…"); stays open on failure. | sheet | `ui/Social.kt` `SocialSheetContent` | widget |
| social.sheet.accept | "Accept the request from NAME?" with the consent sentence naming them, Cancel or "Accept". | sheet | `ui/Social.kt` `SocialSheetContent` | widget |
| social.sheet.remove | "Remove NAME?" "You stop seeing each other's lifts at once. NAME can send you a request again with your code." Cancel or "Remove friend" (destructive); from the friend page it also goes back. | sheet | `ui/Social.kt` `SocialSheet`, `SocialSheetContent` | widget |
| social.sheet.decline | "Decline NAME's request?" "Nothing is shared. NAME can send you a request again with your code." Cancel or "Decline" (destructive). | sheet | `ui/Social.kt` `SocialSheetContent` | widget |

## 9. Settings and every sub-page

Defaults are a fresh install's, from `Prefs.kt` unless the row says otherwise.

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| settings.open | The gear button ("Settings") on the Workout tab's nav row pushes Settings; Back returns to the Workout tab where it was. | control | `ui/Cardio.kt` (`Icons.settings`); `MainActivity.kt` (`Route.Settings`) | widget |
| settings.root | Settings root: "Settings" large title and short groups, each row opening a page with its value at the end: Account; Program (only once started); Lifting, Goals, Stretching, Reminders; Save meal photos; Appearance; Allow notifications (only while not allowed); Advanced. | screen | `ui/Settings.kt` `SettingsScreen` (`page == null`), `PageRow` | golden |
| settings.root.account-value | Account row value: "Signed out", "Sign in again" (server signed out), "Check backup" in red (a backup problem), else the email or name. | setting | `ui/Settings.kt` `SettingsScreen` | widget |
| settings.root.program-value | Program row value: the current program's or split's name (default GZCLP). | setting | `ui/Settings.kt` `SettingsScreen`; `engine/Programs.kt` | widget |
| settings.root.stretching-value | Stretching row value: the default routine's name (default "After workout"). | setting | `ui/Settings.kt` `SettingsScreen`; `Prefs.stretchRoutine` | widget |
| settings.root.reminders-value | Reminders row value: "Off" or "N on" over weigh-in, meals, stretching and water pace (default "2 on": weigh-in and meals). | setting | `ui/Settings.kt` `SettingsScreen` | widget |
| settings.save-photos | "Save meal photos", "Pictures/Food", a switch ("Save meal photos to Pictures/Food"); default on for a fresh install, off for an install from before the setting. | setting | `ui/Settings.kt` `SettingsScreen`; `Prefs.saveToGallery` | widget |
| settings.root.appearance-value | Appearance row value: the theme as "Dark · Blue" (default). | setting | `ui/Settings.kt` `SettingsScreen`; `ui/Theme.kt` `Theme.label` | widget |
| settings.allow-notifications | "Allow notifications" (accent) shows while notifications are off and asks for them with the Android 13+ permission prompt (the only path: on Android 12, or after the prompt is refused for good, the row does nothing). | control | `ui/Settings.kt` `SettingsScreen`; `MainActivity.kt` `allowNotifications` (`POST_NOTIFICATIONS`); `AppModel.kt` `notificationsAllowed` (`areNotificationsEnabled`) | phone |
| settings.root.advanced-value | Advanced row value: empty, or "Sync failed" in red when a folder is set and its last sync failed. | setting | `ui/Settings.kt` `SettingsScreen` | widget |
| settings.page-back | Every page has a nav row and its title as the large title; Back from a page returns to the Settings root, from the root to the Workout tab. | gesture | `ui/Settings.kt` `SettingsScreen`; `MainActivity.kt` `parentOf` (`Route.SettingsPage`) | widget |
| account.signed-out | Account signed out: "Sign in with Google" ("Signing in…"), footer "Optional: signing in backs up your log and lets you add friends. Everything else works the same without it.", and the sign-in notice. | setting | `ui/Account.kt` `AccountRows` | golden |
| account.sign-in | Sign-in runs Google sign-in through Credential Manager; a cancel is silent, a failure shows as the notice. | control | `account/GoogleSignIn.kt` (`CredentialManager`, `GetSignInWithGoogleOption`); `account/AccountModel.kt` (`SignInCancelled`); `account/Account.kt` `signIn` | phone |
| account.who | Signed in: a row with the name (or email, or "Signed in") over the email. | setting | `ui/Account.kt` `AccountRows` | widget |
| account.backup | "Backup": "Back up now" (or "Backing up…", or "Sign in again" when expired; inert while it waits) over the backup line: "Last backed up WHEN." / "Not backed up yet." / waiting for a connection / waiting for the server / server short of room / full (100,000 entries or 20 MB) / signed out on the server / stopped at entry N / off since deleted; problems in red. | setting | `ui/Account.kt` `AccountRows`, `backupLine`, `BackupState.problem` | widget |
| account.restore | "Restore from backup" ("Restoring…"), "Replaces everything logged on this phone.", opens the Restore sheet; hidden while backup is off. | control | `ui/Account.kt` `AccountRows`, `ActionRow` | widget |
| account.diverged | Logs differ: the line "This phone's log and your backup of N entries differ. Choose which to keep." (or "You have a backup of N entries. Restore it to use it on this phone." before starting), then "Use the backup" and, once started, "Keep this phone's log". | error | `ui/Account.kt` `AccountRows`, `backupLine` | widget |
| account.notice | The last action's result as a footer under its own group: "Restored N log entries from your backup.", "Your backup is empty, so nothing changed.", "Your backup holds no program, so nothing changed.", "Your account was deleted. Your log stays on this phone.", sign-in failures ("No connection, so you are not signed in.", "Could not sign in. Try again in a minute."), and the "No connection, so ..." family for the other actions. | error | `ui/Account.kt` `AccountRows` (`noticeFrom`) | widget |
| account.sign-out | "Sign out", footer "Signing out keeps your backup and your log on this phone." | control | `ui/Account.kt` `AccountRows` | widget |
| account.deletes | "Delete backup" ("Deleting…") and "Delete account" in red, each asking first. | control | `ui/Account.kt` `AccountRows` | widget |
| account.busy-fade | While one account action runs, the others keep their colors at 40% and are disabled for TalkBack. | accessibility | `ui/Account.kt` `AccountRows`, `ActionRow` | widget |
| program.splits | Program page: "Your splits" with each split's name, "N days · 3-week cycle", a check on the current one, and a chevron button "Edit NAME" opening it; a tap makes it current; then "New split". | setting | `ui/Settings.kt` `SettingsScreen` (`SettingsPage.Program`); `ui/Exercises.kt` `AddRow` | widget |
| program.presets | "Presets": GZCLP ("4 days · T1, T2, T3 progression"), Bro split, Push, pull, legs, Upper, lower, Full body, Chest, back, legs, Chest and back, arms, legs (each "N days · 3-week cycle"), check on the current; default GZCLP. | setting | `ui/Screens.kt` `ProgramPicker`; `engine/Programs.kt` `Programs.all` | widget |
| program.exercises-per-workout | "Exercises per workout" opens the preset's days page. | control | `ui/Settings.kt` `SettingsScreen`; `MainActivity.kt` (`Route.Days`) | widget |
| program.cycle-steps | "Cycle steps": Upper body +5 lb, Lower body +10 lb, Next cycle +5 lb (defaults), steppers of 5 lb from 0 to 50 ("Smaller step for LABEL" / "Larger step for LABEL"). | setting | `ui/Settings.kt` `StepRow`; `engine/Cycle.kt` `Increments` | widget |
| lifting.plates | Lifting page, "Bar and plates": "Show plates" (default on); Bar 45 lb (5 to 100 in 5 lb, "Lighter bar" / "Heavier bar"); pairs of 55, 45, 35, 25, 15, 10, 5 and 2.5 lb plates (defaults 0, 4, 1, 1, 0, 2, 1, 1; 0 to 20; "1 pair" / "N pairs"; "One less pair of N lb plates" / "One more pair ..."). | setting | `ui/Settings.kt` `SettingsScreen` (`Lifting`); `engine/Plates.kt` `Plates.DEFAULT`, `SIZES` | widget |
| lifting.rest | "Rest timer": T1 3:00, T2 2:00, T3 1:00, Cycle 1:30 (defaults), 15 s steps from 0:15 to 10:00 ("Shorter T1 rest" / "Longer T1 rest"). | setting | `ui/Settings.kt` `SettingsScreen`; `engine/Program.kt` `Tier.defaultRestSec`; `Prefs` (`rest_<tier>`) | widget |
| lifting.warmups | "Warm-up sets" switch, default on. | setting | `ui/Settings.kt` `ToggleRow`; `Prefs.warmups` | widget |
| lifting.auto-adapt | "Auto-adapt weights" switch, default off. | setting | `ui/Settings.kt` `ToggleRow`; `Prefs.autoAdaptWeights` | widget |
| goals.rows | Goals page (also the setup's Goals step): "Cardio each week" 150 min default (15 min steps, 15 min to 20 h) and "Water each day" in 100 ml steps from 500 to 8,000 ml, starting at the recommended goal until changed. | setting | `ui/Settings.kt` `GoalRows`; `log/Water.kt` `GOAL_RANGE`; `Prefs.cardioGoalMin`, `Prefs.waterGoalOverrideMl` | widget |
| stretching.guidance | Stretching page, "Guidance": "Sound" (default off, "Stretch sound") and "Haptics" (default on, "Stretch haptics"). | setting | `ui/Settings.kt` `SettingsScreen` (`Stretching`); `Prefs.stretchSound`, `stretchHaptics` | widget |
| stretching.default-routine | "Default routine": "After workout" (default) and the popular routines, "Show more" disclosing the rest ("Flexibility" among them), then the user's own routines; a check on the current; "Show more" starts open when the current one is in it. | setting | `ui/Settings.kt` `SettingsScreen`, `RoutineRow`; `ui/Components.kt` `ShowMoreRow`, `Disclosed`; `stretch/StretchRoutine.kt` `StretchRoutines` | widget |
| reminders.rows | Reminders page (also the setup's Reminders step): "Weigh-in" (default on) with "Weigh-in time" 7:00 AM under it while on, "Meals" (default on), "Stretching" (default off) with "Stretch time" 8:00 PM while on, "Water pace" (default off); switches read "Weigh-in reminder", "Meal reminder", "Stretch reminder", "Water pace reminder". | setting | `ui/Settings.kt` `ReminderRows`, `Reminders` | widget |
| reminders.time | A time row opens the system time picker (12 or 24 hour as the phone is set). | control | `ui/Settings.kt` `TimeRow` | phone |
| reminders.permission | Turning a reminder on asks for notifications; "Allow notifications" shows under the rows while any reminder is on and notifications are off. | control | `ui/Settings.kt` `ReminderRows`; `MainActivity.kt` (`POST_NOTIFICATIONS`) | phone |
| appearance.theme | Appearance page, "Theme": a Light / Dark / System segmented control (default Dark) and a swatch per tint (Graphite, Blue, Purple, Pink, Orange, Green, Teal; default Blue), the current one ringed; each swatch is the page color with its accent dot. | setting | `ui/Settings.kt` `ThemeControls`, `Swatch`; `ui/Theme.kt` `Mode`, `Tint`, `Palettes.resolve`, `GzTheme` | golden |
| appearance.swatch-rows | The seven swatches share one row, or two when one row gives each less than 48 dp; each reads its tint name and selected state. | accessibility | `ui/Settings.kt` `ThemeControls` | widget |
| appearance.gender | "Gender": Male (default) / Female, a check on the current; sets the body figure. | setting | `ui/Settings.kt` `SettingsScreen` (`Appearance`); `Prefs.bodyFemale` | widget |
| appearance.build | "Build": Athletic (default) / Bodybuilder / Normal, shown when the figure is on (always, for users). | setting | `ui/Settings.kt` `SettingsScreen` (`Figure.on`); `Prefs.bodyBuild` | widget |
| advanced.folder | Advanced page, "Sync folder": "Folder" with "Choose" (or the folder's name) and its status: "Last synced WHEN", "Not synced yet", "Last sync failed: REASON" in red; footer "Copies the log to a folder you share with Syncthing, for the desktop app." A tap opens the system folder picker. | setting | `ui/Settings.kt` `SettingsScreen` (`Advanced`); `MainActivity.kt` (`OpenDocumentTree`) | widget |
| advanced.restore-folder | Before starting: "Restore from folder" with its result under it: "Restored N log entries", "No gzclp-log.jsonl in that folder", "No program found in that log", or the error. | control | `ui/Settings.kt` `SettingsScreen`; `AppModel.kt` `restore`; `log/Store.kt` | widget |
| advanced.not-here | A folder holding a log not on this phone: "This folder holds a log that is not on this phone, so nothing was written to it. Restore from it, or choose another folder." in red, "Restore from this folder" ("Replaces everything logged on this phone.") and "Choose another folder". | error | `ui/Settings.kt` `SettingsScreen`; `sync/Mirror.kt` `NOT_HERE` | widget |
| settings.step-row | A setting stepper: label (2 lines), minus and plus mini buttons with their own labels, the value centered at a fixed minimum width. | control | `ui/Settings.kt` `StepRow`; `ui/Components.kt` `MiniStep` | widget |
| days.screen | Days page (preset): the program's name, "T3 lifts per workout" (GZCLP) or "Exercises per workout", then a group per day headed "A1, Squat T1, Bench press T2" with its exercises and weights ("No weight yet") and "Add exercise". | screen | `ui/Settings.kt` `DaysScreen` | golden |
| days.edit | "Edit" / "Done" in the nav row: each row gets a red remove button and asks again with "Delete"; presets keep their order (no grip). | control | `ui/Settings.kt` `DaysScreen`; `ui/Splits.kt` `EditButton`, `EditRows` | widget |
| split.screen | A split's page: its name, "Name" opening the rename sheet, "Every exercise" with "Set all" opening the sets and reps sheet for all, then "Days" with each day's exercises ("No exercises") and "Add day". | screen | `ui/Splits.kt` `SplitScreen` | golden |
| split.edit | Edit mode: days get remove buttons (not when only one is left) and drag grips; "Delete split" in red under them. | control | `ui/Splits.kt` `SplitScreen`, `EditRows` | widget |
| split-day.screen | A split day: its title, each exercise with its weight ("No weight yet") and sets × reps (plus " s" for holds) opening the sets and reps sheet, and "Add exercise". | screen | `ui/Splits.kt` `SplitDayScreen` | golden |
| split-day.edit | Edit mode: exercises get remove buttons and grips, then "Rename day" and "Delete day" (not when it is the only day). | control | `ui/Splits.kt` `SplitDayScreen` | widget |
| edit-rows.drag | Dragging a row's grip lifts it (shadow, raised surface), shifts the others and drops it at its new place. | gesture | `ui/Splits.kt` `EditRows` | widget |
| edit-rows.a11y | Each edit row's remove button reads "Remove NAME", its Delete "Delete NAME", its grip "Reorder NAME" with "Move up" / "Move down" actions. | accessibility | `ui/Splits.kt` `EditRows` | widget |
| edit-rows.snug | Small icons in rows keep a 44 dp touch target inside the row's standard height. | accessibility | `ui/Splits.kt` `Snug` | widget |

## 10. Sheets

Sheets already listed with their screens: Quick log, Still lifting, Stop cardio, Add to split, the move preview, the meal, scan and scanned food sheets, and the Social sheets. One sheet shows at a time; the sheet frame is `shell.sheet`.

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| sheets.title | Every sheet starts with a title (title 2) and an optional line under it in fg2. | control | `ui/Sheets.kt` `SheetTitle` | golden |
| sheets.cancel-or | Confirm steps end with "Cancel" beside the action (red when destructive), half width each while both labels fit on one line, else stacked full width with the action on top. | control | `ui/Sheets.kt` `CancelOr`, `PillPair` | widget |
| sheets.name-field | Name field: a filled 52 dp box, placeholder ("Name, e.g. Face pull" by default), sentence capitals, one line, cut at 40 characters. | control | `ui/Sheets.kt` `NameField` | widget |
| sheets.suggestions | Under a name or search field, up to four matching exercises as rows with a chevron; a tap picks one. | control | `ui/Sheets.kt` `Suggestions` | widget |
| sheets.weight | Weight sheet: "NAME weight" with the exercise's detail, a stepper in 5 lb steps ("NAME weight"), "Save N lb" enabled once changed. | sheet | `ui/Sheets.kt` `SheetContent` (`SheetState.Weight`) | widget |
| sheets.starting-weight | Before a workout with a missing weight: "Starting weight for NAME", the stepper, and "Save and continue" which moves to the next missing one or starts the workout. | sheet | `ui/Sheets.kt` `SheetContent` (`Weight.starting`); `MainActivity.kt` `startFlow` | widget |
| sheets.five-rm | New 5RM after a missed T1 10×1+: "New 5RM for NAME", "NAME missed 10×1+. It restarts at 5×3+ with 85% of this 5RM: N lb.", a 5 lb stepper (5RM, from 5), "End workout". | sheet | `ui/Sheets.kt` `SheetContent` (`FiveRm`); `MainActivity.kt` `finishWorkout` | widget |
| sheets.end-confirm | "End workout?" "N sets not logged" with "Resume workout" and "End workout". | sheet | `ui/Sheets.kt` `SheetContent` (`EndConfirm`); `MainActivity.kt` `endFlow` | widget |
| sheets.weigh-in | Weigh-in sheet: "Log weight" or "Edit weigh-in"; a big number "N.N lb" ("Weight in pounds") that a tap selects for typing (Done sets it; outside 50 to 1,000 lb it turns red); a slider ("Weight", text-handle haptic per stop) centered on the last weigh-in with the tick label "Last N.N" ("Was N.N" when editing); "Day before" / "Day after" around the date; "Save N lb" (long-press haptic), or "Delete weigh-in" (red) beside it when editing. | sheet | `ui/Sheets.kt` `SheetContent` (`BodyWeight`), `WeighInNumber`, `SliderTickLabel`; `ui/Water.kt` `StepSlider` | widget |
| sheets.weigh-in.undo | Saving a weigh-in shows "Saved N lb" with Undo for 8 s, and asks for notifications when the weigh-in reminder is on. | control | `MainActivity.kt` (`SheetState.BodyWeight`) | widget |
| sheets.weigh-in.open | The weigh-in sheet opens from Body weight's "Log weight", from a weigh-in row, and from a tap on the weigh-in reminder (which switches to the Exercises tab first). | control | `MainActivity.kt` (`WeighIn.ACTION_LOG`); `ui/Exercises.kt` `BodyWeightScreen` | widget |
| sheets.session-time | Workout time: "Duration" with "N min" under it, "Start" and "End" times in the accent ("Change start time" / "Change end time") opening the system time picker, the end marked when it falls on the next day; moving one end keeps the other; "Save duration" enabled for 1 minute to 24 hours. | sheet | `ui/Sheets.kt` `SheetContent` (`SessionTime`); `MainActivity.kt` `pickSessionStart`, `pickSessionEnd` | widget |
| sheets.top-finish | Finishing top sets: "How long?" with the unlogged rows named under it, the minutes large, a two-way slider ("Duration") in 5 minute steps from 5 minutes to twice the estimate (at least an hour) with its origin at the estimate and its ends labeled, text-handle haptic per stop, "Save workout". | sheet | `ui/Sheets.kt` `SheetContent` (`TopFinish`) | widget |
| sheets.cardio-discard | "Discard this session?" with "Discard session", or for a finished one "Delete this session?" with "Delete session" (destructive). | sheet | `ui/Sheets.kt` `SheetContent` (`CardioDiscard`) | widget |
| sheets.delete | Swipe-delete confirm: "Delete this workout?" / "Delete NAME from this workout?" / "Delete this session?" / "Delete this weigh-in?" with Cancel and the red action; the swiped row stays open until it closes; deleting a workout's only exercise returns to History. | sheet | `ui/Sheets.kt` `SheetContent` (`Delete`); `MainActivity.kt` (`SheetState.Delete`) | widget |
| sheets.delete.no-undo | Deleting a workout or an exercise from it has no undo; weigh-ins and cardio sessions do. | control | `MainActivity.kt` (`SheetState.Delete`) | widget |
| sheets.add-exercise | "Add to DAY": name field, suggestions, "Add exercise" (disabled while blank) or "Add NAME"; adds to the preset or split day. | sheet | `ui/Sheets.kt` `SheetContent` (`AddExercise`) | widget |
| sheets.new-split | "Start from": each non-GZCLP preset with "N days", and Cancel; a pick copies it as "My NAME" and opens the new split. | sheet | `ui/Sheets.kt` `SheetContent` (`NewSplit`); `MainActivity.kt` | widget |
| sheets.split-name | "Add day" / "Rename day" / "Rename split": name field ("Name, e.g. Push A" or "Name, e.g. My PPL", 40 characters), "Add day" or "Save name" enabled once not blank. | sheet | `ui/Sheets.kt` `SheetContent` (`SplitName`) | widget |
| sheets.split-wave | Sets and reps: the exercise's name (or "Every exercise"), "Sets" 1 to 10 (default 3) and "Week 1" to "Week 3" reps 1 to 50 (default 12, 10, 8; seconds for a hold) with "Fewer/More ..." mini steppers, then "Save reps" / "Save seconds" or "Apply to all exercises". | sheet | `ui/Sheets.kt` `SheetContent` (`SplitWave`); `engine/Cycle.kt` `Wave` | widget |
| sheets.delete-split | "Delete NAME?" for a split (with "PRESET takes over." when it is current) or a day, "Delete split" / "Delete day" (destructive); then Program or the split. | sheet | `ui/Sheets.kt` `SheetContent` (`DeleteSplit`) | widget |
| sheets.stretch-name | "New routine" / "Rename routine": name field ("Name, e.g. Morning"), "Create routine" or "Save name". | sheet | `ui/Sheets.kt` `SheetContent` (`StretchName`) | widget |
| sheets.stretch-hold | Hold time: the move's name, the move posed still in a 180 dp well, a repeating stepper of 5 s from 5 to 300 ("hold time", "sec"), "Save hold". | sheet | `ui/Sheets.kt` `SheetContent` (`StretchHold`) | widget |
| sheets.add-move | "Add move": every move with its thumbnail, name, area and "N sec" in a list up to 440 dp tall that scrolls, then Cancel. | sheet | `ui/Sheets.kt` `SheetContent` (`AddStretchMove`); `ui/Stretch.kt` `MoveThumb` | widget |
| sheets.delete-routine | "Delete NAME?" with "Delete routine" (destructive); goes back to Workout. | sheet | `ui/Sheets.kt` `SheetContent` (`DeleteStretchRoutine`) | widget |
| sheets.swap | "Swap NAME" "For this workout only": a search field (40 characters), "Back to ORIGINAL" when already swapped, up to four matches, then "Swap exercise" (disabled), "Swap for NAME", or "Create "NAME"". | sheet | `ui/Sheets.kt` `SheetContent` (`Swap`) | widget |
| sheets.swap-create | Creating a new exercise asks "Create "NAME"?" "Adds it as a new exercise and swaps it in for this workout." with Cancel (back to the search) and "Create". | sheet | `ui/Sheets.kt` `SheetContent` (`Swap.create`) | widget |
| sheets.photo-remove | "Remove this photo?" "It is deleted from this phone and cannot be recovered. The meal keeps its other photos." with "Remove photo" (destructive), returning to the meal. | sheet | `ui/Sheets.kt` `SheetContent` (`Meal.remove`) | widget |
| sheets.meal-delete | "Delete this meal?" "Its photo is deleted from this phone and cannot be recovered." (or "Its N photos ...") with "Delete meal" (destructive); Cancel returns to the meal. | sheet | `ui/Sheets.kt` `SheetContent` (`Meal.delete`) | widget |
| sheets.cardio-title | Stop cardio sheet title: "Save ACTIVITY session" (lowercased unless it has inner capitals), "Log past session" or "Edit session". | sheet | `ui/Sheets.kt` `SheetContent` (`CardioStop`) | widget |
| sheets.account | Account confirms: "Restore from backup?" ("Restore backup"), "Keep this phone's log?" ("Replace backup"), "Delete your backup?" ("Delete backup"), "Delete your account?" ("Delete account"), each saying exactly what goes, with Cancel. | sheet | `ui/Account.kt` `AccountSheet`, `AccountAsk`; `MainActivity.kt` | widget |
| sheets.time-pickers | Five system time pickers: a meal's time, a cardio session's start and end, a workout's start and end. | control | `MainActivity.kt` `pickMealTime`, `pickCardioStart`, `pickCardioEnd`, `pickSessionStart`, `pickSessionEnd` | phone |
| sheets.photo-pickers | The camera (FileProvider URI, "No camera app found." when none) and the system photo picker (images only, several). | control | `MainActivity.kt` `launchCamera`, `camera`, `gallery` | phone |

## 11. Menus

The app has one menu. Chart point pickers are listed with their charts (`charts.*`).

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| menus.none-else | No other menu, dropdown or popup exists: every other choice is a sheet, a segmented control or a page. | control | `ui/StartMenu.kt` (the only menu); `ui/Components.kt` `Segmented` | oracle |
| menus.start-or-log | The Start or log menu on the Workout tab is the only menu; its rows are `workout.start-menu`, `workout.start-menu.options` and `workout.start-menu.dismiss`. | control | `ui/StartMenu.kt` `StartMenuButton`, `StartMenuOptions`, `Pane` | widget |

## 12. Notifications

Every notification posts only while the app's notifications are on (`areNotificationsEnabled`). The tap target is always the app, brought forward (`FLAG_ACTIVITY_SINGLE_TOP`).

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| notif.permission | The notification permission (Android 13+) is asked when starting a workout, starting cardio, turning a reminder on, saving a weigh-in while its reminder is on, and from "Allow notifications". Refusing changes nothing else. | notification | `MainActivity.kt` `requestNotifications`, `allowNotifications` (`POST_NOTIFICATIONS`) | phone |
| notif.rest-countdown | While resting: an ongoing, silent "Resting" notification with the set's label and a system countdown to the rest's end (channel "Rest countdown", low importance, rest icon); a tap opens the app. | notification | `rest/RestAlarm.kt` `RestAlarm.start`, `countdown` | phone |
| notif.rest-over | When rest ends, even with the screen off: "Rest over" "Start the next set." (channel "Rest over", high importance, alarm category, no sound) and a 450-200-450-200-450 ms vibration with alarm usage; it replaces the countdown and clears on tap. | notification | `rest/RestAlarm.kt` `RestAlarm.fire`; `RestAlarmReceiver` | phone |
| notif.rest-cancel | Skipping rest, ending the workout, or clearing the set that started it removes the countdown and the pending alarm. | notification | `rest/RestAlarm.kt` `cancel`, `cancelFor`; `AppModel.kt` `cancelRest`, `cancelRestFor` | oracle |
| notif.cardio | While cardio runs: an ongoing, silent notification titled with the activity, "Started TIME", a system chronometer counting up from the logged start (channel "Cardio in progress", workout category), and a "Stop" action; a tap opens the app; it clears when the session ends or is discarded. | notification | `cardio/CardioNotice.kt` `CardioNotice.sync`; `AppModel.kt` | phone |
| notif.cardio-stop | "Stop" opens the app on the Workout tab with the stop cardio sheet (only while a session still runs). | notification | `cardio/CardioNotice.kt` `ACTION_STOP`; `MainActivity.kt` `onNewIntent` (`stopCardioRequested`) | phone |
| notif.weigh-in | Weigh-in reminder: "No weigh-in today" "Weigh in before breakfast." (channel "Weigh-in reminder", weight icon), skipped when today has a weigh-in; a tap opens the Exercises tab with the weigh-in sheet (once the log has started); logging a weigh-in clears it. | notification | `remind/HabitAlarm.kt` `fire` (`WEIGH_IN`), `logIntent`; `remind/WeighIn.kt`; `MainActivity.kt` (`logWeightRequested`) | phone |
| notif.meal | Meal reminder 20 minutes after a usual meal time: "No breakfast logged" / "No lunch logged" / "No dinner logged" by the hour (4 to 10, 11 to 15, else), "Take a photo before you eat." (channel "Meal reminder"), skipped when a meal photo or scan lies within 90 minutes; a tap opens the app. | notification | `remind/HabitAlarm.kt` `fire` (`MEAL`) | phone |
| notif.stretch | Stretch reminder: "No stretch today" "Start a stretch routine." (channel "Stretch reminder"), skipped when today has a stretch; a tap opens the app. | notification | `remind/HabitAlarm.kt` `fire` (`STRETCH`) | phone |
| notif.water | Water pace reminder: "Over 500 ml behind on water" "Drink a cup and log it." (channel "Water reminder"), checked every 30 minutes over 14 hours from the predicted wake time, at most once per 90 minutes; a tap opens the app. | notification | `remind/HabitAlarm.kt` `fire` (`WATER`), `nextAlarmTime`; `log/Water.kt` `shouldRemind` | phone |
| notif.reminder-time | Weigh-in and stretch reminders fire at the set time until that habit has 3 logged events, then at the learned time; meals only at learned times. A time before 4 AM belongs to the day before. Each fires within a 10 minute window. | background | `remind/HabitAlarm.kt` `nextTime`, `learnedOrFixed`; `remind/Habit.kt` `predict` | oracle |
| notif.icons | Status bar icons: rest (also cardio), weight, meal, stretch, water. | notification | `res/drawable` (`ic_stat_rest`, `ic_stat_weight`, `ic_stat_meal`, `ic_stat_stretch`, `ic_stat_water`); `remind/Habit.kt` `HabitKind` | phone |

## 13. Launch animation

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| launch.splash | Launch: the app mark draws in as a stroke over 700 ms (fast out, slow in) on #1A1B26, through the system splash screen. | animation | `Splash.kt`; `res/drawable/splash_draw.xml`; `res/values/values.xml` | phone |
| launch.exit | On a cold start the mark scales to 1.08 while the splash fades over 250 ms (ease 0.32, 0.72, 0, 1); with animations off the splash is removed at once. | animation | `Splash.kt` | phone |
| launch.icon | The launcher icon is adaptive (background and foreground layers, shown in the middle 72 of 108 dp under the launcher's mask) with a monochrome layer for Android 13 themed icons. | screen | `res/mipmap-anydpi/ic_launcher.xml`; `AndroidManifest.xml` | golden |

## 14. Widgets

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| widgets.none | The app has no home screen widget (no app widget provider in the manifest). | screen | `AndroidManifest.xml` | oracle |

## 15. Background behavior

| ID | Item | Kind | Where in Kotlin | Check |
|---|---|---|---|---|
| bg.log-append | Every action appends lines to the local log (`gzclp-log.jsonl` in app files); the screens fold the whole log; nothing is ever rewritten in place except a restore. | background | `log/Store.kt`; `AppModel.kt` `dispatchAt` | oracle |
| bg.merge-on-open | On start and after every restore the app dispatches a merge pass over the log. | background | `AppModel.kt` `init`, `restore`, `account`; `log/Commands.kt` `merge` | oracle |
| bg.mirror | After every change and on each return to the app, the log is mirrored to the chosen folder: written only when the folder's copy is a prefix of the phone's, appending just the new tail, then checked by length; the time or the error is kept for Settings. | background | `sync/Mirror.kt` `sync`; `AppModel.kt` `syncLater`, `refresh` | oracle |
| bg.folder-restore | Restore from folder reads `gzclp-log.jsonl` from the folder, replaces the log, merges, mirrors, and reports "Restored N log entries" (or why it failed, keeping the old folder when a new pick failed). | background | `AppModel.kt` `restore`; `sync/Mirror.kt` `read` | oracle |
| bg.backup-later | Signed in, a new log line queues a backup that runs once logging pauses for 20 s, so a workout's sets go up together; returning to the app backs up anything still pending. | background | `account/AccountModel.kt` `backupLater`, `refresh`, `QUIET_MS` | oracle |
| bg.backup-retry | A backup waiting on the connection or the server tries again 2 s after a network returns; it holds off after Delete backup, for a few hours after the server is full, and while the user must choose (full, diverged, stuck). | background | `account/AccountModel.kt` `online`, `retry`, `HOLD`, `WAITS` | oracle |
| bg.lifts-share | After a backup that holds this phone's whole log, the lift rows friends see go up too (one per exercise of a finished session: best set, sets, estimated 1RM, session time), never food, water or body weight; the server keeps at most 10,000. | background | `account/Lifts.kt`; `account/AccountModel.kt` | oracle |
| bg.habits | Reminder alarms are rebuilt from the log and the meal photos on start, on every weigh-in, stretch or water entry, on each setting change, and when a reminder fires. | background | `remind/HabitAlarm.kt` `scheduleAll`, `schedule`, `rebuild`; `AppModel.kt` | oracle |
| bg.reboot | After a reboot, an app update, a clock change or a time zone change, every reminder is re-armed and the cardio notification is put back. The rest alarm is not re-armed. | background | `remind/WeighIn.kt` `WeighInReceiver`; `remind/HabitAlarm.kt` `onReceive`; `AndroidManifest.xml` | phone |
| bg.rest-alarm | Starting rest arms an exact, idle-allowed elapsed-time alarm (inexact if exact alarms are not allowed) and saves its end, total and label, so the bottom bar's rest survives the app being closed. | background | `rest/RestAlarm.kt` `start`; `Prefs` (`rest_end`, `rest_total`, `rest_label`); `AppModel.kt` `rest` | phone |
| bg.resume | Returning to the app re-reads animations on/off and notification permission, mirrors, backs up, refreshes the cardio notification and checks the streak milestone. | background | `MainActivity.kt` `onResume`; `AppModel.kt` `refresh` | widget |
| bg.food-memory | Confirming a food remembers it against the photo's embedding so later guesses for similar photos rank it first; deleting photos forgets them; confirmations made before it existed are taught to it once per run. | background | `food/FoodMemory.kt`; `AppModel.kt` `confirmFood`, `forgetFoods`, `backfillFoodMemory` | oracle |
| bg.gallery | Saving a meal copies its photos to Pictures/Food (keeping the capture time in EXIF) when Save meal photos is on; deleting the meal or photo deletes the copy it made. Flutter gap: a meal photo keeps its own EXIF capture time, not the meal's. | background | `food/GalleryExport.kt`; `AppModel.kt` `saveMeals`, `deleteMeal`, `removePhoto` | phone |
| bg.pending-photos | Camera shots for a new meal collect in a pending folder (numbered in order) until the meal is saved; starting a new meal drops any left by an add sheet closed unsaved. | background | `AppModel.kt` `pending`, `nextPending`, `keepShot`, `clearPending` | phone |
| bg.no-android-backup | Android's own backup is off (`allowBackup=false`), so account and log never move to a new phone except through the app's backup or folder. | background | `AndroidManifest.xml`; `res/xml/data_extraction_rules.xml` | oracle |
| bg.prefs-migrate | Old settings keys migrate on first read: the one-id `theme` (and `laptop_theme`) to mode and tint by a fixed table ("glass" first becomes "midnight", which is Dark · Blue; an unknown id is Dark · Blue), `cardio_mode` to `workout_mode`, `water_goal_ml` to the override (2500 to none). | background | `Prefs.kt` (the `p` initializer), `Palettes.migrate` in `ui/Theme.kt` | oracle |

## Screenshot stills

Every still the `*Shots.kt` files render, by file and still (or test) name, and the rows it shows. A row marked golden compares against these stills.

| File | Stills | Rows |
|---|---|---|
| `ScreenShots.kt` | 00-palette | appearance.theme |
| `ScreenShots.kt` | 01-setup | setup.screen, setup.five-rm-rows, setup.footer, setup.program-picker |
| `ScreenShots.kt` | 02-next-workout, 04-gzclp-next | workout.lifting.title, workout.lifting.exercises, workout.lifting.streak, shell.bottom-bar, shell.pill-button |
| `ScreenShots.kt` | 02-stretching, 02-stretching-full, 02-stretching-library | stretch.screen, stretch.routine-row, stretch.show-more, stretch.area-chips, stretch.move-row, design.chips |
| `ScreenShots.kt` | 03-top-sets | top-sets.screen, top-sets.row-stack |
| `ScreenShots.kt` | 03-top-sets-finish-sheet | sheets.top-finish |
| `ScreenShots.kt` | 03-workout-rest | in-progress.rest-bar, design.swap-fade |
| `ScreenShots.kt` | 03-workout-switch, 17-swap-sheet, 17-swap-back-sheet | sheets.swap |
| `ScreenShots.kt` | 17-swap-create-sheet | sheets.swap-create |
| `ScreenShots.kt` | 17-workout-swapped, 17-workout-new-substitute | in-progress.exercise-header |
| `ScreenShots.kt` | 04-gzclp-warmups, 04-gzclp-warmups-full, 14-workout-full | in-progress.screen, in-progress.columns, in-progress.warmups, in-progress.set-row, in-progress.plate-line, in-progress.step-pill, shell.small-pill |
| `ScreenShots.kt` | 05-starting-weight-sheet, 05-starting-weight-sheet-blur | sheets.starting-weight, shell.sheet |
| `ScreenShots.kt` | 06-upcoming-full | upcoming.screen, upcoming.likely-days |
| `ScreenShots.kt` | 08-exercises, 08-exercises-full, 33-library | exercises.screen, exercises.row, exercises.muscle-map, exercises.body-weight-row, exercises.strength-row |
| `ScreenShots.kt` | 09-exercise-detail, 27-split-exercise-detail, 34-exercise-tested | lift.screen, lift.progress, lift.weight-view, lift.record-max, lift.next-time, lift.last-workout |
| `ScreenShots.kt` | 09-exercise-top-sets | lift.last-workout |
| `ScreenShots.kt` | 09-exercise-percentile, 09-exercise-percentile-empty, 37-percentile | lift.percentile-view |
| `ScreenShots.kt` | 09-exercise-relative, 09-exercise-relative-empty | lift.relative-view |
| `ScreenShots.kt` | 10-history, 10-history-full, 10-history-empty | history.screen, history.all.list, history.all.empty, history.all.average |
| `ScreenShots.kt` | 10-history-week, 10-history-week-full, 10-history-week-empty | history.week.totals, history.week.calendar, history.week.volume, history.week.lifts, history.week.body-meals, history.week.empty |
| `ScreenShots.kt` | 10-history-month, 10-history-month-full | history.month.grid, history.month.stats |
| `ScreenShots.kt` | 10-history-cardio, 10-history-cardio-full | history.week.cardio |
| `ScreenShots.kt` | 10-strength, 10-strength-full | strength.screen, strength.birth-year |
| `ScreenShots.kt` | 11-session, 11-session-top-sets | session.screen, session.sets, session.top-sets |
| `ScreenShots.kt` | 11-session-left-running | session.left-running |
| `ScreenShots.kt` | 11-session-time-sheet | sheets.session-time |
| `ScreenShots.kt` | 12-settings | settings.root, shell.screen-frame, shell.group |
| `ScreenShots.kt` | 13-days, 13-days-edit | days.screen, days.edit |
| `ScreenShots.kt` | 15-body-weight, 15-body-weight-full, 15-body-weight-empty | body-weight.screen, body-weight.empty |
| `ScreenShots.kt` | 16-log-weight-sheet, 16-log-weight-sheet-first, 16-edit-weight-sheet | sheets.weigh-in |
| `ScreenShots.kt` | 16-weigh-in-undo, 16-weigh-in-undo-blur | sheets.weigh-in.undo, shell.undo-bar |
| `ScreenShots.kt` | 18-food, 22-food, 18-food-empty, 22-food-large-text | food.screen, food.water-row, food.packaged, food.meal-rows, food.meals-empty |
| `ScreenShots.kt` | 18-add-meal-sheet | food.add-meal |
| `ScreenShots.kt` | 18-meal-sheet, 32-meal-guesses | food.meal-sheet, food.estimates |
| `ScreenShots.kt` | 18-meal-delete-sheet | sheets.meal-delete |
| `ScreenShots.kt` | 19-cardio, 19-cardio-full, 19-cardio-over-goal, 39-cardio | cardio.screen, cardio.week-bars, cardio.quick-start, cardio.sessions |
| `ScreenShots.kt` | 19-cardio-empty | cardio.empty |
| `ScreenShots.kt` | 19-cardio-mid-lift | cardio.start |
| `ScreenShots.kt` | 20-cardio-running | cardio.run |
| `ScreenShots.kt` | 20-cardio-stop-sheet, 22-cardio-log-sheet, 22-cardio-edit-sheet | cardio.stop-sheet, cardio.stop-sheet.past, sheets.cardio-title |
| `ScreenShots.kt` | 20-cardio-discard-sheet, 22-cardio-delete-sheet | sheets.cardio-discard, sheets.delete |
| `ScreenShots.kt` | 21-activities, 21-activities-search | cardio.activities |
| `ScreenShots.kt` | 23-settings-splits | program.splits, program.presets, program.cycle-steps |
| `ScreenShots.kt` | 23-start-from-sheet | sheets.new-split |
| `ScreenShots.kt` | 24-split, 24-split-edit | split.screen, split.edit |
| `ScreenShots.kt` | 24-split-delete-sheet | sheets.delete-split |
| `ScreenShots.kt` | 25-split-day, 25-split-day-edit | split-day.screen, split-day.edit |
| `ScreenShots.kt` | 26-split-name-sheet | sheets.split-name |
| `ScreenShots.kt` | 26-split-wave-sheet | sheets.split-wave |
| `ScreenShots.kt` | 27-split-next-workout, 27-split-workout-full | workout.lifting.exercises, in-progress.screen |
| `ScreenShots.kt` | 27-appearance | appearance.theme, appearance.gender, appearance.build |
| `ScreenShots.kt` | 28-stretch-routine, 28-stretch-routine-builtin | stretch.routine-page |
| `ScreenShots.kt` | 28-stretch-routine-edit | stretch.routine-page.custom |
| `ScreenShots.kt` | 28-stretch-new-sheet | sheets.stretch-name |
| `ScreenShots.kt` | 28-stretch-hold-sheet | sheets.stretch-hold |
| `ScreenShots.kt` | 28-stretch-add-move-sheet | sheets.add-move |
| `ScreenShots.kt` | 29-water, 29-water-rest-day, 36-water | water.screen, water.cup-morph, water.ring, water.log, shell.slider-thumb |
| `ScreenShots.kt` | 30-workout-mid-swipe, 30-history-mid-swipe | shell.swipe-delete |
| `ScreenShots.kt` | 30-workout-streak | workout.lifting.streak |
| `ScreenShots.kt` | 31-history-delete, 31-exercise-delete, 31-weigh-in-delete | sheets.delete |
| `ScreenShots.kt` | 31-onboarding | onboarding.step-frame, onboarding.account, onboarding.program, onboarding.body, onboarding.goals, onboarding.reminders, onboarding.look |
| `ScreenShots.kt` | 35-exercise-muscles, 38-muscle-map | lift.muscles, exercises.muscle-map |
| `ScreenShots.kt` | 40-tabs, 42-tabs-over-cards | tabs.order, tabs.bar, tabs.scroll-edge |
| `ScreenShots.kt` | 60-stretch-player-hold, 61-stretch-player-dynamic | stretch.player, stretch.player.ring |
| `ScreenShots.kt` | 62-stretch-done | stretch.complete |
| `ScreenShots.kt` | formViewer, formGallery, formBodies, formBodyPoses, formFigure, stretchFocus | lift.screen, lift.3d-sheet, lift.figure-gestures, stretch.move-preview |
| `ScreenShots.kt` | themes, allScreensAllThemes, paletteSheets, appearance | appearance.theme |
| `ScreenShots.kt` | menuTokyo, menuGlass | workout.start-menu, workout.start-menu.options |
| `ScreenShots.kt` | quickLogTokyo, historyQuickLogTokyo | workout.quick-log |
| `ScreenShots.kt` | sidePlankTokyo, sidePlankGlass, stretchPlayerTokyo, stretchPlayerGlass | stretch.player |
| `AccountShots.kt` | page, settingsRow, signedOut, signedIn, failed | account.signed-out, account.who, account.backup, account.notice, settings.root.account-value |
| `AccountShots.kt` | questions | sheets.account |
| `AccountShots.kt` | backupFound | account.diverged, onboarding.account.offer-restore |
| `Audit7Shots.kt` | sheets, suggestion, exercisePage, social | sheets.title, workout.lifting.suggestion, lift.screen, social.signed-out |
| `Audit8Shots.kt` | exerciseButtons, exerciseButtonsMidWorkout, social, bodyWeight | lift.add-to-split, lift.quick-log, social.friends, body-weight.screen |
| `CardioKcalShots.kt` | theCardioTabAndHistoryShowTheEstimate | cardio.screen, history.week.cardio |
| `CelebrationShots.kt` | streakRow, streakRowStates | workout.lifting.streak |
| `CelebrationShots.kt` | stillMilestone, stillRecord, frames | workout.milestone, workout.milestone.still, in-progress.record |
| `CelebrationShots.kt` | emulatorLogs (writes demo logs, renders no still) | workout.milestone |
| `ChartShots.kt` | charts, line, bars, lineLargeText, finish, screens | charts.line, charts.readout, history.week.volume |
| `ChartShots.kt` | cups, pours | water.cup-morph, water.cup-pour |
| `ChartShots.kt` | foodLargeText | food.water-row |
| `ChartShots.kt` | cardio, cardioOverGoal | cardio.screen |
| `ChartShots.kt` | standing | lift.percentile-view |
| `ExerciseAuditShots.kt` | wholePage, viewer, lifts, filter, emptyRelative, emptyPercentile | lift.screen, lift.3d-sheet, exercises.filters, lift.relative-view, lift.percentile-view |
| `ExerciseAuditShots.kt` | tabBarAt320 | tabs.label-fit |
| `ExercisePageShots.kt` | orderLogged, orderNotLogged, light, dark, glass | lift.screen |
| `ExercisePageShots.kt` | fromStrengthLight, fromStrengthGlassDark | lift.progress, lift.percentile-view |
| `FigureGlowShots.kt` | all | lift.muscles, in-progress.form-toggle |
| `FindShots.kt` | tab, ladder | exercises.pinned-find, exercises.search, lift.ladder |
| `FormLookShots.kt` | variants, chosen | lift.screen |
| `HoldShots.kt` | workout, topSets, quickLog, history, exercisePage, exerciseList, week | in-progress.hold-timer, top-sets.screen, workout.quick-log, session.sets, lift.hold-progress, exercises.row, history.week.lifts |
| `HoldShots.kt` | oldHistory, oldExercisePage, oldExerciseList | lift.hold-legacy |
| `IconShots.kt` | circle, squircle, themed | launch.icon |
| `LabelFitShots.kt` | wide, narrowDoubleText | design.label-fit |
| `LibraryShots.kt` | list, opening, pages, unloggedPage, sheets, quickLog | exercises.row, exercises.row-zoom, lift.screen, lift.add-to-split, lift.quick-log |
| `MotionShots.kt` | push, sheet, backThenScroll | shell.push, shell.sheet, shell.back-keeps-place, design.slide |
| `MotionShots.kt` | roomKeptMuscleUp, roomKeptPikePushUp, ladder | lift.ladder |
| `MuscleMapShots.kt` | styles, spans | exercises.muscle-map |
| `SetLoadShots.kt` | shots | in-progress.set-row, in-progress.plate-line |
| `SetupAuditShots.kt` | appearance, firstStep, lastStep | onboarding.look, onboarding.step-meter, onboarding.account |
| `SidesShots.kt` | workout, topSets, quickLog, history, exercisePage, exerciseList, week | in-progress.one-sided, top-sets.screen, workout.quick-log.sides, session.sets, lift.progress, exercises.row, history.week.lifts |
| `SocialShots.kt` | tab, tabWhole, tabWorst, tabManyFriends, tabSharingLine | social.requests, social.friends, social.sent, social.you, social.sharing-line |
| `SocialShots.kt` | friend, friendWhole, friendWorst, friendNothingInCommon, friendTrend, charts, smallLeads | friend.screen, friend.lead-bars, friend.no-common, friend.trend |
| `SocialShots.kt` | sheets, sheetCodeTyped | social.sheet.add, social.sheet.rename, social.sheet.accept, social.sheet.remove, social.sheet.decline |
| `SocialShots.kt` | rtlNames, narrowLargeText | social.bidi, social.beside-wrap |
| `StillLiftingShots.kt` | at411, at320AndDoubleText | in-progress.still-lifting |
| `StretchPlayerShots.kt` | done, doneSkipped, stillHold, dynamicReps | stretch.complete, stretch.player, stretch.player.ring |
| `SwipeShots.kt` | all | shell.swipe-delete, history.all.swipe-delete, body-weight.edit-delete, tabs.drag-pill, tabs.scroll-edge |
| `TabBarShots.kt` | all | tabs.bar, tabs.select |
| `TapSlideShots.kt` | all | design.highlight-spring, workout.header.switch, shell.segmented, tabs.select |
| `TestedMaxShots.kt` | maxes, recordAMax, standing, strength | lift.record-max, lift.percentile-view, strength.screen |
| `WorkoutAuditShots.kt` | workout, topSets, weighIn, setupAndSheets, homeAndVolume, lowItems, undoAndSetRow | in-progress.screen, top-sets.screen, sheets.weigh-in, setup.screen, history.week.volume, shell.undo-bar, in-progress.set-row |
| `WorkoutMenuShots.kt` | all | workout.start-menu, workout.start-menu.options, workout.start-menu.dismiss |
| `ZoomShots.kt` | light, dark, glass | exercises.row-zoom |

## G5 platform list

One row per platform behavior: the Android API the Kotlin app uses (read from the code), and the Flutter plugin or channel expected for it. F0 chose no plugin yet (`flutter/pubspec.yaml` lists only `flutter` and `material_ui`), so every plugin named here is a candidate from memory, not checked against its current docs: each carries "(verify)". "unknown" means no candidate is known to match the behavior; a Kotlin method channel to the existing code is the fallback for any row.

| Behavior | Android API used (Kotlin) | Flutter plugin or channel expected |
|---|---|---|
| Exact rest alarm with the screen off | `AlarmManager.setExactAndAllowWhileIdle(ELAPSED_REALTIME_WAKEUP)` (falls back to `setAndAllowWhileIdle` without `canScheduleExactAlarms`), `USE_EXACT_ALARM` / `SCHEDULE_EXACT_ALARM` (maxSdk 32), a manifest `BroadcastReceiver` (`RestAlarmReceiver`) that vibrates through `VibratorManager` with `USAGE_ALARM` and posts the "Rest over" notification; countdown via `Notification.Builder.setUsesChronometer` + `setChronometerCountDown` (`rest/RestAlarm.kt`) | `flutter_local_notifications` `zonedSchedule` with an exact, idle-allowed schedule mode for "Rest over", and its chronometer options for the countdown (verify both); the alarm-usage vibration pattern: unknown, likely a method channel |
| Weigh-in, meal, water and stretch reminders after a reboot | `RECEIVE_BOOT_COMPLETED`; `WeighInReceiver` on `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `TIME_SET`, `TIMEZONE_CHANGED` calls `HabitAlarm.scheduleAll`; alarms are `AlarmManager.setWindow(RTC_WAKEUP, 10 min)` and the receiver decides at fire time whether to post (skips when today's weigh-in, meal or stretch is in, water pace check) (`remind/HabitAlarm.kt`) | unknown: the fire-time decision needs code to run in the background; candidates are `android_alarm_manager_plus` with reschedule on reboot (verify) or the Kotlin receiver kept behind a method channel |
| Notification permission | `ActivityResultContracts.RequestPermission(POST_NOTIFICATIONS)` on Android 13+, `NotificationManager.areNotificationsEnabled()` (`MainActivity.kt`, `AppModel.kt`) | `permission_handler` or `flutter_local_notifications`' own permission request and enabled check (verify) |
| Barcode scan | Google code scanner `GmsBarcodeScanning.getClient(...).startScan()` (`play-services-code-scanner`; Google's own UI, no `CAMERA` permission) (`food/Scanner.kt`) | unknown: the camera-preview scanners (`mobile_scanner`, `google_mlkit_barcode_scanning`, verify) need the `CAMERA` permission the app does not ask for today; keeping Google's scanner UI means a method channel to `GmsBarcodeScanning` |
| LiteRT food classifier | `org.tensorflow.lite.Interpreter` from `com.google.ai.edge.litert:litert:1.4.2`, model `assets/food/model.tflite` (uncompressed) and `food/labels.txt`, embeddings compared to 312 label rows (`food/Classifier.kt`) | `tflite_flutter` (verify that it loads the same model and gives the same top three), or a method channel to the existing classifier |
| Google sign-in | Credential Manager: `CredentialManager` with `GetSignInWithGoogleOption` / `GetGoogleIdOption` and a nonce, the ID token exchanged with Supabase auth (`account/GoogleSignIn.kt`, `account/Account.kt`) | `google_sign_in` with a nonce for Supabase (verify that it goes through Credential Manager), or a method channel to `account/GoogleSignIn.kt` |
| Supabase backup and friends | Plain `HttpURLConnection` to Supabase REST and RPC behind a `Transport` seam (PATCH needed to accept a friend); `ConnectivityManager.registerDefaultNetworkCallback` for the retry (`account/Supabase.kt`, `Backup.kt`, `Social.kt`, `Lifts.kt`, `AccountModel.kt`) | `http` for the same REST and RPC calls, or `supabase_flutter` (verify it sends nothing the server does not expect); `connectivity_plus` for the retry (verify) |
| Syncthing mirror through the document tree | `ActivityResultContracts.OpenDocumentTree` + `takePersistableUriPermission` (read and write), `DocumentFile.fromTreeUri`, `ContentResolver.openOutputStream(uri, "wa")` to append the tail (`sync/Mirror.kt`, `MainActivity.kt`) | unknown: no candidate is known to append through a SAF tree URI; `shared_storage` (verify append mode) or a method channel |
| Cardio ongoing notification | `Notification.Builder` ongoing, `setUsesChronometer`, `CATEGORY_WORKOUT`, a "Stop" action whose `PendingIntent` opens `MainActivity` with `ACTION_STOP` (`cardio/CardioNotice.kt`) | `flutter_local_notifications` with an ongoing notification, a chronometer, and an action that opens the app with a payload (verify each) |
| Gallery export | `MediaStore.Images` insert with `RELATIVE_PATH = Pictures/Food` (API 29+), EXIF capture time kept with `ExifInterface`, owned-media delete by stored content URI (`food/GalleryExport.kt`) | unknown: a saver plugin such as `gal` (verify whether it returns a URI to delete later); otherwise a method channel |
| Haptics | Compose `HapticFeedbackType` LongPress, TextHandleMove, Confirm, Reject, GestureThresholdActivate, SegmentTick, SegmentFrequentTick; `VibratorManager` waveform; `Vibrator` 30 / 50 ms pulses | `HapticFeedback` in `flutter/services` for the basic kinds (verify which map to LongPress and the ticks); Confirm, Reject, GestureThresholdActivate and the Segment ticks: unknown, likely a method channel to `HapticFeedbackConstants`; `vibration` for patterns (verify) |
| Spoken stretch cues | `TextToSpeech` with `AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE`, transient ducking audio focus, `ToneGenerator(TONE_PROP_BEEP)`; `queries` for `TTS_SERVICE` in the manifest (`stretch/StretchCoach.kt`) | `flutter_tts` (verify navigation-guidance audio attributes) with `audio_session` for ducking focus (verify); the beep: unknown (a bundled sound or a method channel) |
| Camera and photo picker | `ActivityResultContracts.TakePicture` through `FileProvider` (`${applicationId}.files`), `PickMultipleVisualMedia(ImageOnly)` (`MainActivity.kt`) | `image_picker` for the camera and several images (verify it uses the system photo picker) |
| Photo capture time | `ExifInterface` `TAG_DATETIME_ORIGINAL` / `TAG_OFFSET_TIME_ORIGINAL` (`food/FoodLog.kt` `takenAt`, `food/GalleryExport.kt`) | `exif` or another EXIF reader (verify the offset tag) |
| System time picker | `android.app.TimePickerDialog` with the phone's 12 / 24 hour setting (five sites in `MainActivity.kt`, `ui/Settings.kt` `TimeRow`) | Material `showTimePicker`, which looks different from the system dialog (a golden will show it); or a method channel to `TimePickerDialog` |
| Share friend code | `Intent.ACTION_SEND` text through `Intent.createChooser` (`ui/Social.kt` `share`) | `share_plus` (verify) |
| Animated launch | Android 12 `SplashScreen` with an animated vector icon and `SplashScreenView` exit (`Splash.kt`) | keep it native in the Flutter Android host (verify); `flutter_native_splash` (verify) draws a still image |
| Open Food Facts lookup | `HttpURLConnection` GET `world.openfoodfacts.org/api/v2/product/BARCODE.json` (`food/OpenFoodFacts.kt`) | `http` |
| Animations off | `Settings.Global.ANIMATOR_DURATION_SCALE` read on resume (`AppModel.kt` `animatorsOn`) | `MediaQuery.disableAnimations` (verify that it follows the animator duration scale) |
