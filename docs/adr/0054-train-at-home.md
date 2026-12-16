# 54. Train at home: three bodyweight moves for untrained, recovered muscles

Status: Accepted. Adds to the Flutter port's Home on purpose (Eric, 2026-12-14); the Kotlin app has no Home tab.

## Context

Eric asked for one-off suggestions on the Muscles card's Untrained view: the top three muscles that are untrained and recovered, each with a bodyweight move people commonly use for it, so he can do three quick moves at home. The Untrained view shades each muscle by days since it was last trained and the Recovery view by modeled fatigue (`docs/formulas.md`, sections 6 and 7), but neither has a yes or no rule for "untrained".

## Decision

- **Where.** Under the body map and its three rows on Untrained, a "Train at home" heading and up to three rows (`flutter/lib/home/muscles_card.dart`). The list hides when the log has no set or the program has not started (`Commands.quickLog` writes nothing before it starts). When no muscle qualifies, nothing shows: the map above already says every muscle was trained lately, and a line explaining an absent list reads as noise.
- **Which muscles** (`flutter/lib/home/train_at_home.dart`, `trainAtHome`).
  - Untrained: last trained `untrainedAfter` = 2 days ago or more, or never (the lead's call). One named constant, so a later change is one line.
  - Recovered: the Recovery view's own rule, `hoursUntilBack(m, fatigue) == 0`, that is at least 90% recovered. Not rewritten here, so a change to the recovery model from the formula audit carries over.
  - Order: the Untrained view's order, now one function both use (`byDaysSince`): never trained first, then most days since, ties in the body map's order (`Muscle.index`).
  - A muscle with no move is passed over and the next one taken.
- **Which move.** `homeMoves` holds, for each muscle, an ordered list of catalog ids with a suggested sets × reps (seconds for a hold). The first id the catalog still holds with that muscle as a primary muscle and Bodyweight equipment wins (`homeMove`), so a log that defined one of these ids itself (ADR 46) falls through to the next.
  - Only moves that need nothing but the floor, a wall, a chair or a couch to hook the feet under: push-up (chest), pike push-up (front and side delts), diamond push-up, then bench dip (triceps), crunch, then plank (abs), side plank, then bicycle crunch (obliques), superman hold, then bird dog (lower back), glute bridge, then single-leg glute bridge (glutes), bodyweight squat, then wall sit (quads), Nordic curl, then reverse plank (hamstrings), Cossack squat, then Copenhagen side plank (adductors).
  - Calves: the catalog has no bodyweight calf move. Single-leg calf raise (Dumbbell equipment) is the one named exception (`homeGearException`), logged with no weight. No catalog change.
  - Skipped: rear delts and traps (no bodyweight move), and lats and upper back, biceps and forearms (only bar moves: pull-up, chin-up, dead hang, inverted row). These never appear in the list.
- **Sets × reps.** 3 × 10 to 15 for rep moves (3 × 8 for the harder pike and diamond push-ups), 3 × 30 s for holds (Quick log's own default for a hold, `quickDefaults`), 2 × 6 for the Nordic curl. A one-sided move logs its count a side.
- **The row** (Eric, 2026-12-14, after #290). Two lines, the move's name and the muscle it is listed for in fg2, with a primary Log pill on the same line at any width and text size: the name wraps within its column, and the pill keeps its size, centered on the two lines. The row shows no sets, reps or seconds; the suggestion shows where it is logged.
- **How to.** A tap on the name and muscle opens the move's lift page, the page Exercises opens, with its figure and steps; they press like a tappable row and read "Crunch, how to". Only Log logs.
- **Log** (Eric, 2026-12-15: "the log button should still bring up the options to choose time per side or sets and reps, give greyed out default options which are overwriteable"). Log opens a sheet (`flutter/lib/home/home_log.dart`) titled with the move and its muscle, holding the fields that fit the move: Sets, then Reps, or Seconds for a hold; a one-sided move has an L and an R field for each side. Every field starts empty with the suggestion greyed in it, as a `NumberField` placeholder. Typing replaces it; a field left empty logs its suggestion, and an empty R logs what L logs, as Quick log's R does. A count out of Quick log's ranges dims Log until it is fixed or cleared. Log writes through `Commands.quickLog`, the one-off sets of #230, with no weight, and its label says what it writes ("Log 3 × 15"). The undo bar confirms it ("Saved Crunch · 3 × 15", with Undo). Log ignores a second tap within `Motion.once`, as every button that writes does.
  - No switch between time and reps. The log reads a set's count as seconds or reps by its exercise, not its line: a hold's count is always seconds (`asHold` in both apps) and every reader keys that off `Builtins.hold`. Reps on a hold has no shape, and seconds on a rep move would need a timed-set shape that both apps read, so each move shows only the fields its log holds (the lead's call, 2026-12-15).
  - No weight field: a weight goes through Quick log on the move's page, as before.
- **The hold timer** (any id the catalog marks as a hold, `Builtins.hold`). A hold's sheet has Timer beside Log, which turns the sheet into a hold timer (`flutter/lib/home/hold_timer.dart`) starting from the seconds in the L (or only) field:
  - The seconds on a `Stepper`, 5 s a tap, each side's for a one-sided hold, until Start.
  - Start runs the stretch player (`StretchPlayerState`, ADR 15) over one move built from the hold: its get-ready, the hold, and for a one-sided hold the switch and the second side, with its `CountdownRing` and its cues (the move's name, Start, 3, 2, 1, Switch) through the stretch coach, so the voice and taps follow the Stretching settings. Not a second timer.
  - The end writes one set: `Commands.quickLog` with one set of the seconds held on the left (or only) side, and on the right. One hold is one set; Log again for the next.
  - Stop logs what was held so far. On a one-sided hold's first side it reads Next side and ends that side, so both sides are held before Stop logs; `quickLog` takes no 0 for a side. Stop is dimmed while getting ready, switching sides, and the first half second of a side, so each side logs at least 1 s, and it hands on once.
  - Cancel stops the timer and logs nothing, and comes back to the fields as they were typed. Dismissing the sheet, or Back, stops it and closes the sheet.
  - The screen stays on from Start until the timer ends, stops or leaves, through `keepOn` on the screen channel (`flutter/lib/platform/screen.dart`, `Screen.kt`), the hold the stretch player takes too, as the Kotlin player's `keepScreenOn` does. The gym pass's brightness and this hold are separate: the screen stays on while either holds it. A paused app keeps the hold, as Kotlin's does; the window's flag does nothing while it is out of sight.
  - No new event shape: what a hold writes is a quick log's one-off sets, as a Quick log of the same seconds writes.

## Sources

Each abstract was read on 2026-12-14 through Europe PMC, linked after each PubMed page; PubMed refused automated fetches.

- **Sets × reps.** American College of Sports Medicine. Progression models in resistance training for healthy adults. *Med Sci Sports Exerc* 2009;41(3):687-708. <https://pubmed.ncbi.nlm.nih.gov/19204579/> (abstract read at <https://www.ebi.ac.uk/europepmc/webservices/rest/article/MED/19204579?resultType=core&format=json>), <https://doi.org/10.1249/mss.0b013e3181915670>: for novices "loads correspond to a repetition range of an 8-12 repetition maximum (RM)", and "for local muscular endurance training, it is recommended that light to moderate loads (40-60% of 1 RM) be performed for high repetitions (>15) using short rest periods (<90 s)". Body weight is a light load for most of these moves, so 10 to 15 reps sits between the two.
- **Nordic curl volume.** Mjølsnes R et al. A 10-week randomized trial comparing eccentric vs. concentric hamstring strength training in well-trained soccer players. *Scand J Med Sci Sports* 2004;14(5):311-317. <https://pubmed.ncbi.nlm.nih.gov/15387805/> (abstract read at <https://www.ebi.ac.uk/europepmc/webservices/rest/article/MED/15387805?resultType=core&format=json>): the programs rose "from two sets of six reps to three sets of eight to 12 reps over 4 weeks". The suggestion is the first week, 2 × 6.
- **Side plank for the obliques, bridges for the glutes.** Ekstrom RA, Donatelli RA, Carp KC. Electromyographic analysis of core trunk, hip, and thigh muscles during 9 rehabilitation exercises. *J Orthop Sports Phys Ther* 2007;37(12):754-762. <https://pubmed.ncbi.nlm.nih.gov/18560185/> (abstract read at <https://www.ebi.ac.uk/europepmc/webservices/rest/article/MED/18560185?resultType=core&format=json>): the exercises are "active exercises using body weight for resistance"; "The side-bridge exercise could be used for strengthening the gluteus medius and the external oblique abdominis muscles, and the quadruped arm/lower extremity lift exercise may help strengthen the gluteus maximus muscle"; the bridge and the others were under 45% MVIC, "more beneficial for training endurance or stabilization".
- **Side bridge and back extensor holds.** McGill SM, Childs A, Liebenson C. Endurance times for low back stabilization exercises: clinical targets for testing and training from a normal database. *Arch Phys Med Rehabil* 1999;80(8):941-944. <https://pubmed.ncbi.nlm.nih.gov/10453772/> (abstract read at <https://www.ebi.ac.uk/europepmc/webservices/rest/article/MED/10453772?resultType=core&format=json>): timed holds of the torso extensors, flexors and the "side bridge" in healthy adults, reliable (">.97") and "useful ... for providing clinical training targets".
- **Crunch for the abs.** Escamilla RF et al. Electromyographic analysis of traditional and nontraditional abdominal exercises. *Phys Ther* 2006;86(5):656-671. <https://pubmed.ncbi.nlm.nih.gov/16649890/> (abstract read at <https://www.ebi.ac.uk/europepmc/webservices/rest/article/MED/16649890?resultType=core&format=json>): the crunch and bent-knee sit-up are the "more traditional abdominal exercises". The moves it found strongest need a device, straps or an incline, so the list keeps the crunch.
- **Diamond push-up for the triceps.** Cogley RM et al. Comparison of muscle activation using various hand positions during the push-up exercise. *J Strength Cond Res* 2005;19(3):628-633. <https://pubmed.ncbi.nlm.nih.gov/16095413/> (abstract read at <https://www.ebi.ac.uk/europepmc/webservices/rest/article/MED/16095413?resultType=core&format=json>): "EMG activity was greater in both muscle groups [pectoralis major and triceps brachii] during push-ups performed from the narrow base hand position compared with the wide base position".
- **Single-leg calf raise for the calves.** Hébert-Losier K et al. Raising the standards of the calf-raise test: a systematic review. *J Sci Med Sport* 2009;12(6):594-602. <https://pubmed.ncbi.nlm.nih.gov/19231286/> (abstract read at <https://www.ebi.ac.uk/europepmc/webservices/rest/article/MED/19231286?resultType=core&format=json>): the calf raise "generally involves repetitive concentric-eccentric muscle action of the plantar-flexors in unipedal stance" and "is commonly used for medical assessment and rehabilitation"; it found no normative counts, so 15 a side follows the ACSM range above.

The rest of the list (push-up, pike push-up, glute bridge, bodyweight squat, superman, Cossack squat) are the standard bodyweight moves for their muscle; no source above ranks them against alternatives.

## Consequences

- The untrained threshold and the recovery rule are both the app's own, without a source (`docs/formulas.md` section 7); the list inherits whatever the formula audit changes in `recovery.dart`.
- Five muscles never get a suggestion. A move for them needs a bar, a band or a new catalog id.
- The calf raise is the only move with Dumbbell equipment in the list; Log writes it with no weight, and a weight goes through Quick log on its page.

## Code paths

- `flutter/lib/home/train_at_home.dart`
- `flutter/lib/home/muscles_card.dart`
- `flutter/lib/home/home_screen.dart`
- `flutter/lib/home/home_log.dart`
- `flutter/lib/home/hold_timer.dart`
- `flutter/lib/platform/screen.dart`
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Screen.kt`
- `flutter/lib/stretch/stretch_player.dart` (`StretchPlayerState`)
- `flutter/lib/stretch_ui/player_screen.dart` (`CountdownRing`)
- `flutter/lib/main.dart`
- `flutter/test/home/train_at_home_test.dart`
- `flutter/test/home/train_at_home_ui_test.dart`
- `flutter/test/home/home_golden_test.dart`
