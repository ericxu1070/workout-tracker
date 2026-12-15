# 65. Each photo is its own meal, a camera trip takes several, and meals sit under Breakfast, Lunch and Dinner

Status: Accepted. Flutter port only (Eric 2026-12-14); the Kotlin app is unchanged.

## Context

Eric, on the meal photo pager from #284: "while in the photos app I can take more than one, and they get uploaded as 2 photos, not grouped into 1 meal, so I can see everything; and group meals into lunch and dinner by time."

- The Food tab's Take photo opened the system camera once. The new meal sheet's "Add another photo" opened it again, and Save meal stored every photo as one meal at one time, so the list showed one row with "N photos".
- `image_picker` takes one photo per camera launch. Its `pickMultiImage` picks several from the gallery.
- A meal is its photo file, named for its time (`FoodLog.name`); a confirmed estimate is a `food_estimate` keyed by that file name. A meal with one photo is `<time>.jpg` and its estimate, as before.

## Decision

- **Capture: the system camera, opened again after each shot.** Take photo opens the phone's own camera; when a shot comes back, the camera opens again, until it is closed without one (Back). Then the Add meal sheet shows every shot, and its "Add another photo" goes back to the camera. `PhotoSource.camera()` stays one shot; the loop is in `FoodScreen._addPhoto`. Choose photo still picks several from the gallery.
- Alternatives:
  - **The `camera` plugin with an in-app shutter that keeps going until Done.** It would be one session with no review step between shots. It needs a new dependency, the CAMERA permission, a preview, shutter, flash, zoom and lifecycle code of our own, and it is not the phone's camera (no Samsung processing, its own look). No agent can try it on a phone. It is the upgrade path if the loop feels slow.
  - **"Take another photo" in the sheet only, with no loop.** It is one tap less for a single photo, but every extra shot means a trip back to the app.
  - **Opening the camera app itself** (`INTENT_ACTION_STILL_IMAGE_CAMERA`) and reading new photos from MediaStore. It needs the broad photos permission and native code, and the photos land in the gallery.
- **Each photo is its own meal.** A shot is timed by its EXIF capture time when that is usable (not in the future, at most a week old; `shotTime`), else by the time it came back from the camera, or for a picked photo by now, with its own note ("Set when you ate it"). In the sheet, several photos sit in a sideways row with each one's time; a tap selects one, and the day stepper, the time and the note are the selected photo's. A photo with a note is selected first. "Save N meals" saves them oldest first, one `FoodLog.add` each, so two at the same second still get their own seconds. If a save fails, the meals saved stay and the rest are dropped with the error.
- **No new event and no new field.** A one-photo meal is written exactly as before. Guesses are not confirmed on their own: each meal is classified on its sheet as before, and only a confirmed estimate counts toward calories.
- **A meal cannot gain photos any more.** The meal sheet loses its Take photo and Choose photo, and `FoodLog.addPhoto` is gone. A meal saved with several photos before keeps the ADR 52 pager and Remove photo; nothing is merged or rewritten.
- **The day of food runs from 04:00 to 03:59** (`foodDay`, `dayStartHour`, the boundary the reminders already use), and every place that shows a day of food reads it (ADR 58): the Food tab's meals and scanned foods, Home's Meals count and History's weekly Meals count. Water and the streak keep calendar days. A meal saved or a food scanned after midnight lands the tab on its food day.
- **Meals are grouped for display only:** "Breakfast" 04:00 to 10:59, "Lunch" 11:00 to 15:59, "Dinner" 16:00 to 03:59 (`MealGroup.of`, one place). Only parts with meals show, each labelled "PART · LOW–HIGH kcal" when a meal in it has a confirmed estimate. They replace the "N meals" label; the empty labels stay.

## Consequences

- One plate shot from two sides is two meals now; Eric deletes one or confirms each.
- A single shot needs Back once more to leave the camera.
- At 01:30 Today's Food tab shows no meals, since a 01:30 meal is the day before's Dinner; water logged then is still today's. Saving that meal lands the tab on Yesterday, where the water pill logs to yesterday.
- The streak still counts meals, water, weigh-ins and workouts by calendar day, so at 01:30 Home's Meals row can read "No meals yet" while the streak counts the snack as today's. Moving the streak means moving all of its days to one boundary, a decision left open.

## Code paths

- `flutter/lib/food/food_log.dart` (`foodDay`, `MealGroup`)
- `flutter/lib/food_ui/food_screen.dart`, `flutter/lib/food_ui/meal_sheet.dart` (`AddMealSheet`, `Shot`, `groupKcal`), `flutter/lib/food_ui/photos.dart` (`shotTime`)
- `flutter/lib/home/home_screen.dart`, `flutter/lib/history/week_view.dart`
- `flutter/test/food/food_log_test.dart`, `flutter/test/food_ui/food_test.dart`, `flutter/test/food_ui/food_day_test.dart`, `flutter/test/food_ui/food_math_test.dart`
