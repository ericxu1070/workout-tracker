# 11. Meal photos are classified on the phone and confirmed by the user

Status: Accepted

## Context

A meal photo gets a food label and a calorie range from an on-device model. A wrong guess must never be recorded as if the user said it, and the photo must never be lost.

## Decision

- The runtime is LiteRT (TensorFlow Lite's successor with the same Interpreter API), because TFLite 2.14 runs the model's int8 kernels but returns zeros. If a runtime without those kernels returns a near-zero embedding anyway, the classifier returns nothing rather than tie every label. With no model, labels or table it also returns nothing: a made-up label would read as the photo's estimate.
- Input is RGB as floats 0..255; the model normalises itself. Decoding uses JPEG subsampling then one bilinear step under 2x, close to the area filter the evaluation used. A wide photo is center-cropped, not squashed.
- One Interpreter is shared and is not thread-safe, so calls are synchronized; meals classify concurrently.
- Only an estimate the user tapped or edited is logged. Guesses stay in the meal sheet. A meal logged with an older model shows its label and calories from the log, never from the current model's tables.
- Every label must have its own row in `calories.json`; a missing one would quietly fall back to the default range. A range may start at 0 kcal, because water and black coffee are 0 (USDA). Labels the previous model produced keep their old ranges.
- The private app file is the meal's source of truth: a failed gallery copy never loses it, and deleting from the gallery leaves the app's own file to `FoodLog`. The meal time is the photo's capture time (`DateTimeOriginal`), not its edit time.

## Consequences

Changing the model needs the evaluation in `tools/food-eval` (see 0012) and must keep old log lines readable.

## Code paths

- `app/build.gradle.kts`
- `app/src/main/java/dev/gzclp/tracker/food/Classifier.kt`
- `app/src/main/java/dev/gzclp/tracker/food/FoodLog.kt`
- `app/src/main/java/dev/gzclp/tracker/food/Nutrition.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Food.kt`
- `app/src/test/java/dev/gzclp/tracker/food/FoodLogTest.kt`
- `app/src/test/java/dev/gzclp/tracker/food/GalleryExportTest.kt`
- `app/src/test/java/dev/gzclp/tracker/food/NutritionTest.kt`
