# 65. Each photo is its own meal, a camera trip takes several, and meals sit under Breakfast, Lunch and Dinner

Status: Accepted. Flutter port only (Eric 2026-12-14); the Kotlin app is unchanged. Capture changed (Eric 2026-12-15): the in-app camera replaced the system camera loop. Where meal photos are stored is superseded by ADR 75: they live in the gallery, and Save to gallery is gone.

## Context

Eric, on the meal photo pager from #284: "while in the photos app I can take more than one, and they get uploaded as 2 photos, not grouped into 1 meal, so I can see everything; and group meals into lunch and dinner by time."

- The Food tab's Take photo opened the system camera once. The new meal sheet's "Add another photo" opened it again, and Save meal stored every photo as one meal at one time, so the list showed one row with "N photos".
- `image_picker` takes one photo per camera launch. Its `pickMultiImage` picks several from the gallery.
- Eric, on the loop below (2026-12-15): "the app I was testing still only let me take 1 photo before bringing me back".
- A meal is its photo file, named for its time (`FoodLog.name`); a confirmed estimate is a `food_estimate` keyed by that file name. A meal with one photo is `<time>.jpg` and its estimate, as before.

## Decision

- **Capture: the app's own camera, which stays open until Done.** Take photo opens a camera page on the `camera` plugin (`FoodCamera`, through the `Lens` that #306 added for progress photos, its own instance). After a shot the page stays open; a row along its bottom shows the photos taken so far, newest at the end, each with its own Remove, which deletes it. Done saves each photo as its own meal at the time it was taken and returns to the Food day, with no sheet between. Back with photos asks "Keep these N photos?": Keep saves them as Done does, Discard deletes them; a second Back closes the question. Back with none leaves. Choose photo still picks several from the gallery (`pickMultiImage`) into the Add meal sheet, whose "Add another photo" picks more. Where there is no in-app camera (not Android), Take photo opens the system camera for one photo into that sheet.
- **Why the loop came back after one shot (2026-12-15, not verified on a phone).** The loop reopened the system camera until a launch came back without a photo, and `image_picker` reports every result that is not `RESULT_OK` as no photo (`handleCaptureImageResult`). So any cancel ended the trip silently: Back on the camera's own review step, or a relaunch the camera app answered with a cancel while its last capture was still closing. Eric saw one photo and then the app, with no error, which fits this. It fits less well that the camera threw (the page would read "No camera app found.") or that Android recreated the app while the camera was open (`retrieveLostData` is never called, so the photo would be lost too). The tests passed because their fake camera came back empty only when its queue ran out. The in-app camera has no second launch to fail.
- Alternatives:
  - **The system camera, opened again after each shot** (this ADR's first decision). It is the phone's camera with its processing, but each shot is a trip out of the app and back, and a cancelled result cannot be told from Back.
  - **"Take another photo" in the sheet only, with no loop.** Every extra shot means a trip back to the app.
  - **Opening the camera app itself** (`INTENT_ACTION_STILL_IMAGE_CAMERA`) and reading new photos from MediaStore. It needs the broad photos permission and native code, and the photos land in the gallery.
- **Each photo is its own meal.** A shot is timed by its EXIF capture time when that is usable (not in the future, at most a week old; `shotTime`), else by the time it came back from the camera, or for a picked photo by now, with its own note ("Set when you ate it"). In the sheet, several photos sit in a sideways row with each one's time; a tap selects one, and the day stepper, the time and the note are the selected photo's. A photo with a note is selected first. "Save N meals" saves them oldest first, one `FoodLog.add` each, so two at the same second still get their own seconds. If a save fails, the meals saved stay and the rest are dropped with the error.
- **No new event and no new field.** A one-photo meal is written exactly as before. Guesses are not confirmed on their own: each meal is classified on its sheet as before, and only a confirmed estimate counts toward calories.
- **A meal cannot gain photos any more.** The meal sheet loses its Take photo and Choose photo, and `FoodLog.addPhoto` is gone. A meal saved with several photos before keeps the ADR 52 pager and Remove photo; nothing is merged or rewritten.
- **The day of food runs from 04:00 to 03:59** (`foodDay`, `dayStartHour`, the boundary the reminders already use), and every place that shows a day of food reads it (ADR 58): the Food tab's meals and scanned foods, Home's Meals count and History's weekly Meals count. Water and the streak keep calendar days. A meal saved or a food scanned after midnight lands the tab on its food day.
- **Meals are grouped for display only:** "Breakfast" 04:00 to 10:59, "Lunch" 11:00 to 15:59, "Dinner" 16:00 to 03:59 (`MealGroup.of`, one place). Only parts with meals show, each labelled "PART · LOW–HIGH kcal" when a meal in it has a confirmed estimate. They replace the "N meals" label; the empty labels stay.

## Consequences

- One plate shot from two sides is two meals now; Eric deletes one or confirms each.
- A shot is the `camera` plugin's, not the phone camera app's: no Samsung processing. It is saved as the picker saved photos, so meals take no more room than before: `ShrinkPhotoWriter` hands each meal photo to the phone's `shrinkPhoto` (`Files.kt`), which turns one longer than 1,440 px upright, scales it to 1,440 px on its longest edge and writes a JPEG at quality 82 with its capture time, and copies a smaller one (a picked photo) as it is. `ResolutionPreset.veryHigh` shots can be several MB before that.
- The CAMERA permission is asked the first time the page opens; refused, the page says so and Choose photo still works.
- At 01:30 Today's Food tab shows no meals, since a 01:30 meal is the day before's Dinner; water logged then is still today's. Saving that meal lands the tab on Yesterday, where the water pill logs to yesterday.
- The streak still counts meals, water, weigh-ins and workouts by calendar day, so at 01:30 Home's Meals row can read "No meals yet" while the streak counts the snack as today's. Moving the streak means moving all of its days to one boundary, a decision left open.

## Code paths

- `flutter/lib/food/food_log.dart` (`foodDay`, `MealGroup`)
- `flutter/lib/food_ui/food_camera.dart` (`FoodCamera`), `flutter/lib/food_ui/food_screen.dart`, `flutter/lib/food_ui/meal_sheet.dart` (`AddMealSheet`, `Shot`, `groupKcal`), `flutter/lib/food_ui/photos.dart` (`shotTime`, `ShrinkPhotoWriter`)
- `flutter/lib/home/home_screen.dart`, `flutter/lib/history/week_view.dart`
- `flutter/lib/app/pages.dart` (`FoodKit.lens`), `flutter/lib/main.dart` (`deviceFoods`)
- `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Files.kt` (`shrinkPhoto`), `flutter/android/app/src/test/kotlin/dev/gzclp/tracker/ShrinkPhotoTest.kt`
- `flutter/test/food/food_log_test.dart`, `flutter/test/food_ui/food_test.dart`, `flutter/test/food_ui/food_day_test.dart`, `flutter/test/food_ui/food_math_test.dart`
