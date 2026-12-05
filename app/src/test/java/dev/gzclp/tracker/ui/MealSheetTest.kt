package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyChild
import org.junit.Assert.assertFalse
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.performSemanticsAction
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.food.FoodLog
import dev.gzclp.tracker.log.FoodEstimate
import dev.gzclp.tracker.food.Meal
import dev.gzclp.tracker.food.Nutrition
import dev.gzclp.tracker.food.Prediction
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.nio.file.Files
import java.time.OffsetDateTime

private val at = OffsetDateTime.parse("2026-11-27T12:30:00-08:00")

/** A [w] x [h] photo saved as a meal: a plate inside a light frame, so a crop shows as a frame cut off at the edges. */
private fun meal(w: Int, h: Int, time: OffsetDateTime = at): Meal {
    val bmp = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ARGB_8888)
    val c = android.graphics.Canvas(bmp)
    val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)
    c.drawColor(0xFFF4F1DE.toInt())
    val edge = minOf(w, h) * 0.04f
    paint.color = 0xFF6D4C41.toInt(); c.drawRect(edge, edge, w - edge, h - edge, paint)
    val r = minOf(w, h) * 0.38f
    paint.color = 0xFFF5F5F0.toInt(); c.drawCircle(w / 2f, h / 2f, r, paint)
    paint.color = 0xFFE07A5F.toInt(); c.drawCircle(w / 2f - r * 0.3f, h / 2f - r * 0.2f, r * 0.4f, paint)
    paint.color = 0xFF81B29A.toInt(); c.drawCircle(w / 2f + r * 0.35f, h / 2f + r * 0.25f, r * 0.35f, paint)
    val cam = File.createTempFile("cam", ".jpg").apply { outputStream().use { bmp.compress(android.graphics.Bitmap.CompressFormat.JPEG, 90, it) } }
    return FoodLog(Files.createTempDirectory("food").toFile()).add(cam, time)
}

private val guesses = listOf(
    Prediction("Chicken rice bowl", 0.6f, Nutrition.KcalRange(550, 750)),
    Prediction("Burrito bowl", 0.2f, Nutrition.KcalRange(650, 900)),
    Prediction("Poke bowl", 0.1f, Nutrition.KcalRange(450, 650)),
)

/** Every control in a meal's sheet, its estimates and the custom estimate's Low and High, is whole and reachable, and the photo is whole. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h914dp-420dpi")
class MealSheetTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    /**
     * Scrolls the [i]th node matching [m] into view. By the unmerged tree: merged, the scroll lands on the sheet's own node, which spans
     * the whole sheet, so performScrollTo would find everything already in view and move nothing.
     */
    private fun shown(m: SemanticsMatcher, i: Int = 0) = rule.onAllNodes(m, useUnmergedTree = true)[i].performScrollTo()

    /** A button's bounds once scrolled into view, or with [own] the text's own (not the control it is merged into). */
    private fun bounds(text: String, own: Boolean = false): Rect {
        // The button, not its label, or only the label is brought into view and the button's lower edge stays cut off.
        shown(if (own) hasText(text) else hasClickAction() and hasAnyChild(hasText(text)))
        return rule.onNodeWithText(text, useUnmergedTree = own).fetchSemanticsNode().boundsInRoot
    }

    private fun assertWhole(name: String, r: Rect, root: Rect) {
        assertTrue("$name is squashed: $r", r.height >= 44f * density() - 1f && r.width > 0f)
        assertTrue("$name runs off the sheet: $r in $root", r.top >= root.top && r.bottom <= root.bottom && r.left >= root.left && r.right <= root.right)
    }

    private fun density() = rule.density.density

    /** A new store per test: the meals share their photos' names, so an estimate one test confirms would show in the next. */
    @org.junit.Before @org.junit.After fun newModel() = AppModel.reset()

    private fun photo() = rule.onNodeWithContentDescription("Meal at", substring = true, useUnmergedTree = true)

    /** The photo spans the sheet's content at its own proportions, but never taller than [MealPhotoMax], where it is cropped. */
    private fun assertPhotoShown(w: Int, h: Int) {
        val root = rule.onRoot().fetchSemanticsNode().boundsInRoot
        val size = photo().fetchSemanticsNode().size
        val width = root.width - 2 * Space.xl.value * density()
        assertEquals("photo width", width, size.width.toFloat(), 1f)
        assertEquals("photo height", minOf(width * h / w, MealPhotoMax.value * density()), size.height.toFloat(), 1f)
    }

    /** [text]'s button as it stands, unscrolled: Delete meal and Save meal are pinned under the scroll. */
    private fun pinned(text: String): Rect = rule.onNode(hasClickAction() and hasAnyChild(hasText(text)), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot

    private fun check(p: Palette, name: String) {
        val m = meal(900, 1200)
        rule.setContent { GzTheme(p) { Sheet(true, {}) { MealSheet(m, at.toLocalDate(), {}, {}) { guesses } } } }
        rule.waitForIdle()
        assertPhotoShown(900, 1200)
        val root = rule.onRoot().fetchSemanticsNode().boundsInRoot
        for (t in listOf("Delete meal", "Save meal")) assertWhole(t, pinned(t), root)
        assertWhole("Custom estimate", bounds("Custom estimate"), root)
        rule.onNodeWithText("Custom estimate").performClick()
        rule.waitForIdle()
        rule.onRoot().captureRoboImage("build/shots/meal-sheet-$name.png")
        val steps = listOf("Decrease", "Increase").flatMap { d ->
            val m = hasContentDescription(d, substring = true)
            rule.onAllNodes(m, useUnmergedTree = true).fetchSemanticsNodes().indices.map { i -> shown(m, i).fetchSemanticsNode().boundsInRoot }
        }
        assertEquals("two steppers' buttons", 4, steps.size)
        steps.forEach { assertWhole("stepper button", it, root) }
        for (t in listOf("Cancel", "Save estimate")) assertWhole(t, bounds(t), root)
        for (t in listOf("Delete meal", "Save meal")) rule.onNodeWithText(t).assertDoesNotExist()
    }

    @Test fun fitsFlat() = check(Palettes.darkBlue, "flat")

    @Test fun fitsLiquidGlass() = check(Palettes.darkBlue.glassed, "glass")

    @Test @Config(qualifiers = "w360dp-h640dp-320dpi")
    fun fitsSmallPhoneAtLargeText() {
        RuntimeEnvironment.setFontScale(1.3f)
        check(Palettes.darkBlue, "small")
    }

    /** A meal of two photos pages between them, each with its own guesses, and offers to remove the one shown (clicked by its action: performScrollTo stops at the pager). */
    @Test fun aMealOfSeveralPhotosPagesThroughThem() {
        val first = meal(900, 1200)
        val dir = first.file.parentFile!!
        val m = FoodLog(dir).addPhoto(first, File.createTempFile("cam", ".jpg").apply { first.file.copyTo(this, overwrite = true) })
        var removed: File? = null
        rule.setContent { GzTheme(Palettes.light) { Sheet(true, {}) { MealSheet(m, at.toLocalDate(), {}, {}, onRemovePhoto = { _, f -> removed = f }) { guesses } } } }
        rule.waitForIdle()
        rule.onNodeWithText("2 photos").assertExists()
        rule.onNodeWithText("Photo 1 of 2").assertExists()
        rule.onNodeWithContentDescription("Next photo").performClick()
        rule.waitForIdle()
        rule.onNodeWithText("Photo 2 of 2").assertExists()
        rule.onNodeWithText("Remove photo").performSemanticsAction(SemanticsActions.OnClick)
        assertEquals(m.photos[1], removed)
    }

    /** The Food tab lists a meal of three photos once, saying how many it holds. */
    @Test fun aMealOfSeveralPhotosIsOneRow() {
        val first = meal(900, 1200)
        val log = FoodLog(first.file.parentFile!!)
        repeat(2) { log.addPhoto(first, File.createTempFile("cam", ".jpg").apply { first.file.copyTo(this, overwrite = true) }) }
        val meals = log.meals()
        assertEquals(1, meals.size)
        rule.setContent { GzTheme(Palettes.light) { FoodScreen(meals, at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) } }
        rule.onNodeWithText("1 meal").assertExists()
        rule.onNodeWithText("3 photos").assertExists()
    }

    /** A 9:16 phone photo stops at [MealPhotoMax], so on a small phone its estimates and the pinned buttons show without a scroll. */
    @Test @Config(qualifiers = "w360dp-h640dp-320dpi")
    fun aTallPhotoLeavesItsEstimatesInSight() {
        val m = meal(720, 1280)
        rule.setContent { GzTheme(Palettes.light) { Sheet(true, {}) { MealSheet(m, at.toLocalDate(), {}, {}) { guesses } } } }
        rule.waitForIdle()
        assertPhotoShown(720, 1280)
        rule.onNodeWithText("Top estimates").assertIsDisplayed()
        rule.onNodeWithText("Chicken rice bowl").assertIsDisplayed()
        val root = rule.onRoot().fetchSemanticsNode().boundsInRoot
        for (t in listOf("Delete meal", "Save meal")) assertWhole(t, pinned(t), root)
    }

    /** Custom estimate is the estimates' last row, as wide as they are, not a pill floating on its own. */
    @Test fun customEstimateIsTheLastEstimateRow() {
        val m = meal(1280, 720)
        rule.setContent { GzTheme(Palettes.light) { Sheet(true, {}) { MealSheet(m, at.toLocalDate(), {}, {}) { guesses } } } }
        rule.waitForIdle()
        val last = bounds("Poke bowl")
        val custom = bounds("Custom estimate")
        assertEquals("left edge", last.left, custom.left, 1f)
        assertEquals("right edge", last.right, custom.right, 1f)
        assertEquals("right under the last estimate, past its hairline", last.bottom, custom.top, 2 * density())
    }

    /** A long meal name wraps to a second line rather than being cut at one. */
    @Test fun aLongMealNameTakesTwoLines() {
        AppModel.reset()
        val model = AppModel.get(RuntimeEnvironment.getApplication())
        val m = meal(1280, 960)
        val name = "Chicken teriyaki rice bowl with edamame"
        val scanned = "Organic peanut butter pretzel bites, family size"
        model.dispatch {
            listOf(
                FoodEstimate(m.photos[0].name, name, 600, 800, true),
                FoodEstimate(FoodLog.scanName(at.minusHours(2)), scanned, 300, 300, true, barcode = "0123456789012"),
            )
        }
        rule.setContent { GzTheme(Palettes.light) { FoodScreen(listOf(m), at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) } }
        for (text in listOf(name, scanned)) {
            val layout = mutableListOf<androidx.compose.ui.text.TextLayoutResult>()
            rule.onNodeWithText(text, useUnmergedTree = true).performSemanticsAction(SemanticsActions.GetTextLayoutResult) { it(layout) }
            assertEquals(text, 2, layout.single().lineCount)
            assertFalse("$text cut off", layout.single().hasVisualOverflow)
        }
        AppModel.reset()
    }

    /** The Food tab composes a meal's row, and decodes its photo, only as it scrolls into view. */
    @Test @Config(qualifiers = "w360dp-h640dp-320dpi")
    fun mealPhotosLoadAsTheyScrollIn() {
        val meals = (0 until 12).map { meal(640, 480, at.minusMinutes(it * 30L)) }
        rule.setContent { GzTheme(Palettes.light) { FoodScreen(meals, at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) } }
        rule.onNodeWithText("12 meals").assertExists()
        val composed = rule.onAllNodesWithContentDescription("Meal at", substring = true, useUnmergedTree = true).fetchSemanticsNodes().size
        assertTrue("all $composed of 12 photos decoded at once", composed in 1 until 12)
    }

    /** The meal sheet shown, and shown again after it closes, as the app does; [back] presses Back. */
    private var open by androidx.compose.runtime.mutableStateOf(true)
    private var back: () -> Unit = {}
    private fun mealSheet(m: Meal) = rule.setContent {
        val owner = androidx.activity.compose.LocalOnBackPressedDispatcherOwner.current!!
        back = { owner.onBackPressedDispatcher.onBackPressed() }
        GzTheme(Palettes.light) { Sheet(open, { open = false }) { if (open) MealSheet(m, at.toLocalDate(), {}, { open = false }) { guesses } } }
    }
    private fun reopen() {
        open = true
        rule.waitForIdle()
    }

    /** While an estimate is being edited its own Save estimate is the only save on screen; once saved the meal keeps it. */
    @Test fun anOpenEditHidesSaveMealAndItsSaveKeepsTheEstimate() {
        AppModel.reset()
        val m = meal(1280, 720)
        mealSheet(m)
        shown(hasText("Custom estimate")).performClick()
        rule.onAllNodes(androidx.compose.ui.test.hasSetTextAction())[0].performTextReplacement("Leftover pad thai")
        rule.onNodeWithText("Save meal").assertDoesNotExist()
        rule.onNodeWithText("Delete meal").assertDoesNotExist()
        shown(hasClickAction() and hasAnyChild(hasText("Save estimate"))).performClick()
        rule.waitForIdle()
        rule.onNodeWithText("Save meal").assertExists()
        rule.onNodeWithText("Save meal").performClick()
        rule.waitForIdle()
        reopen()
        rule.onNodeWithText("Leftover pad thai").assertExists()
        AppModel.reset()
    }

    /** Back in the middle of an edit closes the sheet with the typed estimate kept, as Save meal would; an untouched edit saves nothing. */
    @Test fun backMidEditKeepsWhatWasTyped() {
        AppModel.reset()
        val m = meal(1280, 720)
        mealSheet(m)
        shown(hasText("Custom estimate")).performClick()
        rule.runOnUiThread { back() }
        rule.waitForIdle()
        reopen()
        rule.onNodeWithText("Confirmed estimate").assertDoesNotExist()
        shown(hasText("Custom estimate")).performClick()
        rule.onAllNodes(androidx.compose.ui.test.hasSetTextAction())[0].performTextReplacement("Leftover pad thai")
        rule.runOnUiThread { back() }
        rule.waitForIdle()
        reopen()
        rule.onNodeWithText("Confirmed estimate").assertExists()
        rule.onNodeWithText("Leftover pad thai").assertExists()
        AppModel.reset()
    }

    /** A meal row's text sits centered on its photo, and from its top once it stands taller than the photo (large text). */
    @Test fun aMealRowCentersItsTextOnThePhoto() {
        AppModel.reset()
        val m = meal(640, 480)
        rule.setContent { GzTheme(Palettes.light) { FoodScreen(listOf(m), at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) } }
        val photo = photo().fetchSemanticsNode().boundsInRoot
        val time = rule.onNodeWithText(Fmt.time(at), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertEquals("one line, centered on the photo", photo.center.y, time.center.y, 1f)
        AppModel.reset()
    }

    @Test fun aTallMealRowStartsAtThePhotosTop() {
        AppModel.reset()
        RuntimeEnvironment.setFontScale(2f)
        val model = AppModel.get(RuntimeEnvironment.getApplication())
        val m = meal(640, 480)
        val name = "Chicken teriyaki rice bowl with edamame"
        model.dispatch { listOf(FoodEstimate(m.photos[0].name, name, 600, 800, true)) }
        rule.setContent { GzTheme(Palettes.light) { FoodScreen(listOf(m), at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) } }
        val photo = photo().fetchSemanticsNode().boundsInRoot
        val label = rule.onNodeWithText(name, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val under = rule.onNodeWithText("600–800 kcal", substring = true, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertTrue("the text stands taller than the photo", under.bottom - label.top > photo.height)
        assertEquals("from the photo's top", photo.top, label.top, 1f)
        AppModel.reset()
    }

    /** The bottom bar says what the gallery button does, and a meal set in the future says how to fix it. */
    @Test fun labelsSayWhatToDo() {
        AppModel.reset()
        val model = AppModel.get(RuntimeEnvironment.getApplication())
        val pending = listOf(File.createTempFile("pending", ".jpg").apply { deleteOnExit(); meal(640, 480).file.copyTo(this, overwrite = true) })
        rule.setContent {
            GzTheme(Palettes.light) {
                Box(Modifier.fillMaxSize()) {
                    FoodScreen(emptyList(), at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {})
                    Sheet(true, {}) { SheetContent(SheetState.AddMeal(pending, at.plusHours(1), at, null, camera = true), model.store.state.value, {}, {}, {}) }
                }
            }
        }
        rule.onNodeWithText("Choose photo").assertExists()
        rule.onNode(hasClickAction() and hasAnyChild(hasText("Choose an earlier time")), useUnmergedTree = true).assertIsNotEnabled()
        AppModel.reset()
    }
}

/**
 * The meal sheet over the Food tab with a tall, a wide and a square photo, in Performance and Liquid Glass, light and dark, on a
 * small and a normal phone: `./gradlew recordRoborazziDebug --tests '*MealSheetShots*' -PgzclpShots=build/review/after`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class MealSheetShots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "meal-photo")

    @Test fun shapes() {
        val shapes = listOf("tall" to (720 to 1280), "wide" to (1280 to 720), "square" to (1280 to 1280))
        val looks = listOf("flat-light" to Palettes.light, "flat-dark" to Palettes.dark, "glass-light" to Palettes.light.glassed, "glass-dark" to Palettes.glass)
        val screens = listOf("normal" to "w411dp-h891dp-420dpi", "small" to "w360dp-h640dp-320dpi")
        for ((screen, q) in screens) {
            RuntimeEnvironment.setQualifiers(q)
            for ((shape, wh) in shapes) {
                val m = meal(wh.first, wh.second)
                val others = listOf(meal(1280, 960, at.minusHours(4)), meal(960, 1280, at.minusHours(8)))
                for ((look, p) in looks) captureRoboImage(File(out, "$screen-$shape-$look.png").path) {
                    GzTheme(p) {
                        Box(Modifier.fillMaxSize()) {
                            TabFrame(Tab.Food, {}) { FoodScreen(listOf(m) + others, at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) }
                            Sheet(true, {}) { MealSheet(m, at.toLocalDate(), {}, {}) { guesses } }
                        }
                    }
                }
            }
        }
    }
}

/**
 * A meal of three photos on the Food tab, in its sheet, and in the add sheet before it is saved, in Performance and Liquid Glass:
 * `./gradlew recordRoborazziDebug --tests '*MultiPhotoShots*' -PgzclpShots=build/review/after`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class MultiPhotoShots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "multi-photo")

    @Test fun shots() {
        AppModel.reset()
        val model = AppModel.get(RuntimeEnvironment.getApplication())
        val first = meal(1280, 960)
        val log = FoodLog(first.file.parentFile!!)
        repeat(2) { log.addPhoto(first, File.createTempFile("cam", ".jpg").apply { meal(960, 1280).file.copyTo(this, overwrite = true) }) }
        val m = log.meals().single()
        model.dispatch { listOf(FoodEstimate(m.photos[0].name, "Burger", 550, 800, true), FoodEstimate(m.photos[1].name, "Milkshake", 350, 600, true)) }
        val others = listOf(meal(1280, 960, at.minusHours(4)))
        val pending = (0 until 3).map { File.createTempFile("pending", ".jpg").apply { m.photos[it].copyTo(this, overwrite = true) } }
        for ((look, p) in listOf("performance" to Palettes.darkBlue, "glass" to Palettes.darkBlue.glassed)) {
            captureRoboImage(File(out, "food-$look.png").path) {
                GzTheme(p) { TabFrame(Tab.Food, {}) { FoodScreen(others + m, at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) } }
            }
            captureRoboImage(File(out, "meal-sheet-$look.png").path) {
                GzTheme(p) {
                    Box(Modifier.fillMaxSize()) {
                        TabFrame(Tab.Food, {}) { FoodScreen(others + m, at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) }
                        Sheet(true, {}) { MealSheet(m, at.toLocalDate(), {}, {}) { guesses } }
                    }
                }
            }
            captureRoboImage(File(out, "add-sheet-$look.png").path) {
                GzTheme(p) {
                    Box(Modifier.fillMaxSize()) {
                        TabFrame(Tab.Food, {}) { FoodScreen(others, at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) }
                        Sheet(true, {}) { SheetContent(SheetState.AddMeal(pending, at, at, null, camera = true), model.store.state.value, {}, {}, {}) }
                    }
                }
            }
        }
        AppModel.reset()
    }
}

/**
 * A meal's sheet whose photo looks like ones the user confirmed: their food leads the guesses and says why, in Performance and
 * Liquid Glass: `./gradlew recordRoborazziDebug --tests '*LearnedGuessShots*' -PgzclpShots=build/review/after`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class LearnedGuessShots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "learned")

    @Test fun shots() {
        val m = meal(1280, 960)
        val learned = listOf(Prediction("Mom's fried rice", 0.9f, Nutrition.KcalRange(500, 700), why = "Logged 6 times")) + guesses.take(2)
        for ((look, p) in listOf("performance" to Palettes.darkBlue, "glass" to Palettes.darkBlue.glassed)) {
            captureRoboImage(File(out, "meal-sheet-$look.png").path) {
                GzTheme(p) {
                    Box(Modifier.fillMaxSize()) {
                        TabFrame(Tab.Food, {}) { FoodScreen(listOf(m), at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) }
                        Sheet(true, {}) { MealSheet(m, at.toLocalDate(), {}, {}) { learned } }
                    }
                }
            }
        }
    }
}

/**
 * A barcode's result over the Food tab, found and not found, in Performance and Liquid Glass:
 * `./gradlew recordRoborazziDebug --tests '*ScanShots*' -PgzclpShots=build/review/after`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ScanShots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "scan")

    @Test fun shots() {
        AppModel.reset()
        val model = AppModel.get(RuntimeEnvironment.getApplication())
        val found = ScanStage.Found(dev.gzclp.tracker.food.Product("3017620422003", "Hazelnut spread with cocoa", "Nutella", 81, "15 g"), 2.0)
        val stages = listOf("found" to found, "not-found" to ScanStage.Problem("Product not found", "Open Food Facts does not know this barcode, so take a photo of the food instead."))
        for ((look, p) in listOf("performance" to Palettes.darkBlue, "glass" to Palettes.darkBlue.glassed)) for ((name, stage) in stages) {
            captureRoboImage(File(out, "$name-$look.png").path) {
                GzTheme(p) {
                    Box(Modifier.fillMaxSize()) {
                        TabFrame(Tab.Food, {}) { FoodScreen(emptyList(), at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) }
                        Sheet(true, {}) { SheetContent(SheetState.Scan(at.toLocalDate(), stage), model.store.state.value, {}, {}, {}) }
                    }
                }
            }
        }
        AppModel.reset()
    }
}

/**
 * The Food tab on a 320 dp phone at 200% text, in Performance and Liquid Glass, so its bottom bar's labels can be checked whole, and
 * meal rows of one line and of two at 100% and 200% text:
 * `./gradlew recordRoborazziDebug --tests '*FoodNarrowShots*' -PgzclpShots=build/review/after`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w320dp-h640dp-320dpi")
class FoodNarrowShots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "narrow")

    @Test fun shots() {
        RuntimeEnvironment.setFontScale(2f)
        val meals = listOf(meal(1280, 960), meal(960, 1280, at.minusHours(4)))
        for ((look, p) in listOf("performance" to Palettes.darkBlue, "glass" to Palettes.darkBlue.glassed)) {
            captureRoboImage(File(out, "food-320-200-$look.png").path) {
                GzTheme(p) { TabFrame(Tab.Food, {}) { FoodScreen(meals, at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) } }
            }
        }
    }

    @Test fun rows() {
        AppModel.reset()
        val model = AppModel.get(RuntimeEnvironment.getApplication())
        val named = meal(1280, 960)
        model.dispatch { listOf(FoodEstimate(named.photos[0].name, "Chicken teriyaki rice bowl with edamame", 600, 800, true)) }
        val meals = listOf(meal(1280, 960, at.minusHours(4)), named)
        for ((size, qualifiers, scale) in listOf(Triple("411-100", "w411dp-h891dp-420dpi", 1f), Triple("320-200", "w320dp-h1200dp-320dpi", 2f))) {
            RuntimeEnvironment.setQualifiers(qualifiers)
            RuntimeEnvironment.setFontScale(scale)
            for ((look, p) in listOf("performance" to Palettes.darkBlue, "glass" to Palettes.darkBlue.glassed)) {
                captureRoboImage(File(out, "rows-$size-$look.png").path) {
                    GzTheme(p) { TabFrame(Tab.Food, {}) { FoodScreen(meals, at.toLocalDate(), at.toLocalDate(), null, {}, {}, {}, {}) } }
                }
            }
        }
        AppModel.reset()
    }
}
