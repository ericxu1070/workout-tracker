package dev.gzclp.tracker.food

import android.app.Application
import android.graphics.Bitmap
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.log.FoodEstimate
import dev.gzclp.tracker.ui.editedRange
import dev.gzclp.tracker.ui.mealKcal
import dev.gzclp.tracker.ui.pickedTime
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.OffsetDateTime

/** A meal of several photos as the app keeps it: one time, one calorie sum, and estimates that leave with their photo. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class MealPhotosTest {
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val noon = OffsetDateTime.parse("2026-11-10T12:30:05-08:00")
    private lateinit var model: AppModel

    @Before fun start() {
        AppModel.reset()
        model = AppModel.get(app)
    }

    @After fun reset() = AppModel.reset()

    private fun photo() = File.createTempFile("cam", ".jpg").apply {
        outputStream().use { Bitmap.createBitmap(400, 300, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG, 90, it) }
    }

    /** Runs the main thread until [done], while the model's own thread saves photos. */
    private fun settle(done: () -> Boolean) {
        val until = System.currentTimeMillis() + 10_000
        while (!done() && System.currentTimeMillis() < until) {
            shadowOf(Looper.getMainLooper()).idle()
            Thread.sleep(10)
        }
        assertTrue("timed out", done())
    }

    private fun confirmed(name: String) = model.store.state.value.foodEstimates[name]?.takeIf { it.confirmed }

    @Test fun aRemovedPhotosEstimateDoesNotPassToTheNextPhotoInItsPlace() {
        model.addMeal(listOf(photo(), photo()), noon)
        settle { model.meals.size == 1 }
        val meal = model.meals.single()
        val second = meal.photos[1]
        model.dispatch { listOf(FoodEstimate(second.name, "Soda", 140, 160, confirmed = true)) }
        assertEquals("Soda", confirmed(second.name)?.label)

        model.removePhoto(meal, second)
        assertNull(confirmed(second.name))
        assertEquals(1, model.meals.single().photos.size)

        model.addPhotos(model.meals.single(), listOf(photo()))
        settle { model.meals.single().photos.size == 2 }
        assertEquals(second.name, model.meals.single().photos[1].name)
        assertNull(confirmed(second.name))
    }

    /** Saving a meal and then starting the next one at once, before the save has run, keeps every photo of the first. */
    @Test fun startingTheNextMealNeverTakesTheLastOnesPhotos() {
        repeat(3) {
            model.capture.parentFile?.mkdirs()
            photo().copyTo(model.capture, overwrite = true)
            model.keepShot()
        }
        model.addMeal(model.pending(), noon)
        model.clearPending()
        settle { model.meals.isNotEmpty() }
        assertNull(model.mealError)
        assertEquals(3, model.meals.single().photos.size)
    }

    @Test fun aMealsCaloriesAreTheSumOfItsConfirmedPhotos() {
        val meal = Meal(File("a.jpg"), noon, listOf(File("a.jpg"), File("a_2.jpg"), File("a_3.jpg")))
        val est = mapOf(
            "a.jpg" to FoodEstimate("a.jpg", "Burger", 500, 700, true),
            "a_3.jpg" to FoodEstimate("a_3.jpg", "Soda", 140, 160, true),
            "gone.jpg" to FoodEstimate("gone.jpg", "Pie", 300, 400, true),
        )
        assertEquals(640..860, mealKcal(meal, est))
        assertNull(mealKcal(meal, emptyMap()))
    }

    /** Black coffee is 0 to 10 kcal, and saving it again keeps that instead of raising it to 50 to 100. */
    @Test fun anEditedEstimateKeepsALowRange() {
        assertEquals(Nutrition.KcalRange(0, 10), editedRange(0, 10))
        assertEquals(Nutrition.KcalRange(0, 1), editedRange(-25, 0))
        assertEquals(Nutrition.KcalRange(300, 301), editedRange(300, 200))
    }

    @Test fun photosPickedTogetherTakeTheEarliestUsableTime() {
        val now = noon.plusHours(2)
        assertEquals(noon to null, pickedTime(listOf(noon.plusMinutes(5), noon, null), now))
        assertEquals(noon to null, pickedTime(listOf(now.plusHours(1), noon), now))
        val (at, note) = pickedTime(listOf(null, now.minusDays(30)), now)
        assertEquals(now, at)
        assertFalse(note.isNullOrEmpty())
    }
}
