package dev.gzclp.tracker.food

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.util.Half
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.FoodEstimate
import dev.gzclp.tracker.log.LogCodec
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.sqrt

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE) // the legacy shadow decodes any path, even a missing file
@Config(sdk = [35])
class NutritionTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private val labels = context.assets.open("food/labels.txt").bufferedReader().readLines()

    @Test
    fun everyModelLabelHasItsOwnRowInTheCalorieTable() {
        val table = Json.parseToJsonElement(context.assets.open("food/calories.json").bufferedReader().readText()).jsonObject
        assertEquals(312, labels.size)
        assertEquals(labels.size, labels.toSet().size)
        // A label missing its row would quietly get DEFAULT, which is still a valid range.
        labels.forEach { assertTrue("$it has no row in calories.json", it in table) }
        labels.forEach { assertTrue(it, Nutrition.range(it, context).let { r -> r.low in 0 until r.high }) }
        assertEquals(Nutrition.KcalRange(0, 10), Nutrition.range("Water", context))
        assertEquals(Nutrition.KcalRange(5, 60), Nutrition.range("Lettuce", context))
        assertEquals(Nutrition.KcalRange(500, 800), Nutrition.range("Ribeye steak", context))
        assertEquals(Nutrition.KcalRange(150, 300), Nutrition.range("Purple yam", context))
    }

    @Test
    fun textTableHasOneUnitRowPerLabel() {
        val bytes = context.assets.open("food/text.bin").use { it.readBytes() }
        assertEquals(labels.size * Classifier.DIM * 2, bytes.size)
        val halves = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        for (row in labels.indices) {
            val norm = sqrt((0 until Classifier.DIM).sumOf { Half.toFloat(halves.get(row * Classifier.DIM + it)).toDouble().let { v -> v * v } })
            assertEquals("row $row (${labels[row]})", 1.0, norm, 0.01)
        }
    }

    @Test
    fun theOldModelsLabelsResolveAsBefore() {
        // What the model before PE-Core guessed for ribeye and purple yam photos (tools/food-eval), and the range each got then.
        val before = mapOf(
            "London broil" to Nutrition.DEFAULT, "Sauerbraten" to Nutrition.DEFAULT, "Yakiniku" to Nutrition.DEFAULT,
            "Ramen" to Nutrition.KcalRange(450, 750), "Dim sum" to Nutrition.KcalRange(300, 550),
            "Veal" to Nutrition.KcalRange(450, 750), "Salisbury steak" to Nutrition.KcalRange(450, 750),
            "Fajita" to Nutrition.KcalRange(550, 850), "Burrito" to Nutrition.KcalRange(550, 850),
        )
        before.forEach { (label, range) -> assertEquals(label, range, Nutrition.range(label, context)) }
        assertEquals(Nutrition.DEFAULT, Nutrition.range("RandomUnrecognizedDish2026", context))
    }

    @Test
    fun anOldMealKeepsItsLabelAndCalories() {
        // A line the app wrote with the old model: the meal shows from the log, never from the model's tables.
        val line = """{"v":2,"seq":7,"ts":"2026-11-20T12:30:00-08:00","type":"food_estimate","meal":"20261120T123000-0800.jpg","label":"London broil","kcal_low":500,"kcal_high":800,"confirmed":true}"""
        val state = AppState.fold(listOfNotNull(LogCodec.decode(line)))
        assertEquals(FoodEstimate("20261120T123000-0800.jpg", "London broil", 500, 800, confirmed = true), state.foodEstimates["20261120T123000-0800.jpg"])
    }

    @Test
    fun aWidePhotoIsCroppedToItsCentreNotSquashed() {
        // Thirds of red, green and blue across a 4:3 photo.
        val bmp = Bitmap.createBitmap(1200, 900, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        listOf(Color.RED, Color.GREEN, Color.BLUE).forEachIndexed { i, col -> c.drawRect(i * 400f, 0f, (i + 1) * 400f, 900f, Paint().apply { color = col }) }
        val sq = Classifier.centreSquare(bmp, Classifier.INPUT_SIZE)
        assertEquals(Classifier.INPUT_SIZE, sq.width)
        assertEquals(Classifier.INPUT_SIZE, sq.height)
        // The crop keeps x 150..1050, so red ends at 106 of 384; a squash would keep it to 128.
        assertEquals(Color.RED, sq.getPixel(95, 192))
        assertEquals(Color.GREEN, sq.getPixel(117, 192))
        assertEquals(Color.BLUE, sq.getPixel(383, 192))
    }

    @Test
    fun anUnreadablePhotoGetsNoMadeUpEstimate() {
        val empty = File.createTempFile("unreadable", ".jpg").apply { deleteOnExit() }
        assertTrue(Classifier.classifySync(context, empty).isEmpty())
    }
}
