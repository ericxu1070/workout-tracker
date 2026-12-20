# 99. The app learns what you eat and drink

Status: Accepted (Eric, 2026-12-18). Flutter port only.

## Context

Eric, 2026-12-17: "make all ascpects of the app dynamic and adaptive to what the user actually does, like their food logs should remmeber what they usually eat, how much they usually drink and when, when they eat, ... make the user really feel the app knows them and is learning who they are".

Before this, food and water used fixed defaults: an unknown food started at 500 to 700 kcal, every barcode waited on Open Food Facts and started at one serving, meal reminders learned only from meal photos and did nothing before the first one, the cup was 250 ml until set, and the water pace ran 14 hours from the predicted weigh-in time.

## Decision

Everything is learned on the device from the log (and the meal photos' times); nothing new is written to the log, so every line ever written folds as before.

- **Your usual** (`food/usual.dart` `usualFoods`). The meal sheet lists, before the guesses, the foods confirmed two or more times in the photo's part of the day (Breakfast, Lunch, Dinner), photos and scans alike, by label regardless of case, most first, then newest; at most three. A blank name ("Meal") is not a food. A tap confirms the photo as last time: the same label and calories. A guess with the same label is not listed again.
- **Your kcal** (`usualKcal`). After 5 confirmed meal photos in a part of the day, "Custom estimate" starts at their middle Low and middle High. Before that it starts at the first guess, else 500 to 700, as before. `kcalDefault` (400 to 650) is unchanged: every label in `calories.json` has its own range, so it is never reached.
- **A barcode scanned before** (`scansOf`, `productOf`). The scan sheet opens at once on last time's name, brand, calories and servings, with the "Your usual" tag once it is logged twice. The lookup still runs: a found product refreshes the sheet and keeps the servings shown; any other answer leaves it. Calories per serving are last time's total over last time's servings, rounded, which gives back last time's total at last time's servings (checked for every 0 to 1,000 kcal at every half serving to 20).
- **Meal times** (`app/reminders.dart` `mealReminderTimes`). Every confirmed food teaches the meal slots, scans and photos whose files are gone included (`mealTimes`). Before any meal is logged, reminders fall 20 minutes after 8:00, 12:30 and 18:30. A part of the day's time set by hand in Settings holds every day. `MealTracker` itself is unchanged.
- **Your cup** (`WaterLog.usualCupMl`). Until the cup size is set by hand (`water_cup_ml` absent), the one-tap cup is the amount logged most over the last 30 days, the newest on a tie, once there are 3 entries, snapped to the slider's 50 ml stops.
- **Your water hours** (`WaterLog.usualHours`, `paceHours`). The pace starts at the middle first water and runs to the middle last water of the 14 days before today that had two or more, once there are 3 such days at least 2 hours apart, rounded up to whole hours. The ends set by hand win. Otherwise the pace is 14 hours from the wake time, as before. The reminder checks and the "behind pace" line use the same hours.
- **Shown as facts.** "Your usual" (meal sheet header, scan sheet tag), "Usually 500 ml" (the cup slider), "Usually 12:30 PM" and "Usually 500 ml" (tags under the label of Settings rows, the shape ADR 98 gave Workout time), with no explainer (ADR 85). Settings shows each learned value with a way to set it by hand: Reminders has Breakfast, Lunch and Dinner under Meals and Water from and Water until under Water pace; Goals has a Cup stepper. A time set by hand stays set.
- **Lean.** `expectedOver`, `expectedIntakeMlOver` and `shouldRemindOver` take the pace hours as an argument and equal the 14-hour model at 14 (`rfl`); `water.json` carries vectors over 2 to 20 hours, which `flutter/test/proofs/water_test.dart` replays.

## Consequences

- New prefs keys, Flutter only: `water_from_minutes`, `water_until_minutes`, `meal_breakfast_minutes`, `meal_lunch_minutes`, `meal_dinner_minutes`. `water_cup_ml` now means "set by hand" when present.
- A fresh install with Meals on now gets meal reminders before its first photo.
- `food-memory.bin` is unchanged and stays private.

## Code paths

- `flutter/lib/food/usual.dart`, `flutter/lib/log/water.dart`, `flutter/lib/app/reminders.dart`, `flutter/lib/app/pages.dart`
- `flutter/lib/food_ui/meal_sheet.dart`, `flutter/lib/food_ui/scan_sheet.dart`, `flutter/lib/food_ui/food_screen.dart`, `flutter/lib/water/water_screen.dart`
- `flutter/lib/settings/prefs.dart`, `flutter/lib/settings_ui/settings_screen.dart`, `flutter/lib/settings_ui/rows.dart` (`TimeRow.usual`)
- `proofs/RepsilonProofs/Water.lean`, `proofs/RepsilonProofs/Daily/Water.lean`, `proofs/Vectors.lean`
