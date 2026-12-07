package dev.gzclp.tracker.food

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.nio.file.Files
import kotlin.math.sqrt

/** The foods the user confirmed come first for a photo like theirs, and only when enough similar photos agree. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class FoodMemoryTest {
    private val file = File(Files.createTempDirectory("memory").toFile(), "food-memory.bin")
    private val memory = FoodMemory(file)

    /** A unit vector along axis [axis], tilted by [tilt] toward axis [axis] + 1, so its cosine with the plain axis is 1 / sqrt(1 + tilt²). */
    private fun look(axis: Int, tilt: Float = 0f): FloatArray {
        val v = FloatArray(Classifier.DIM)
        v[axis] = 1f
        v[axis + 1] = tilt
        val n = sqrt(1f + tilt * tilt)
        return FloatArray(v.size) { v[it] / n }
    }

    private val model = listOf(
        Prediction("Chicken rice bowl", 0.4f, Nutrition.KcalRange(550, 750)),
        Prediction("Burrito bowl", 0.3f, Nutrition.KcalRange(650, 900)),
        Prediction("Poke bowl", 0.2f, Nutrition.KcalRange(450, 650)),
    )

    @Test fun aFoodLoggedForSimilarPhotosComesFirstAndSaysWhy() {
        memory.remember("a.jpg", "Mom's fried rice", 500, 700, look(0, 0.1f))
        memory.remember("b.jpg", "Mom's fried rice", 450, 650, look(0, 0.2f))
        memory.remember("c.jpg", "Mom's fried rice", 450, 650, look(0, 0.3f))
        val got = FoodMemory.merge(memory.suggest(look(0)), model)
        assertEquals(listOf("Mom's fried rice", "Chicken rice bowl", "Burrito bowl"), got.map { it.label })
        assertEquals("Logged 3 times", got[0].why)
        assertEquals(Nutrition.KcalRange(500, 700), got[0].kcalRange)
    }

    @Test fun twoSimilarPhotosADisagreeingOneOrDissimilarOnesChangeNothing() {
        memory.remember("a.jpg", "Pho", 400, 600, look(0))
        memory.remember("a2.jpg", "Pho", 400, 600, look(0, 0.1f))
        assertNull(memory.suggest(look(0)))
        memory.remember("a3.jpg", "Ramen", 500, 700, look(0, 0.2f))
        assertNull(memory.suggest(look(0)))
        memory.remember("b.jpg", "Pho", 400, 600, look(10))
        memory.remember("c.jpg", "Pho", 400, 600, look(20))
        assertNull(memory.suggest(look(30)))
        assertEquals(model, FoodMemory.merge(null, model))
    }

    @Test fun theClassifiersOwnGuessIsNotRepeated() {
        memory.remember("a.jpg", "burrito bowl", 650, 900, look(0))
        memory.remember("b.jpg", "Burrito bowl", 650, 900, look(0, 0.1f))
        memory.remember("c.jpg", "Burrito Bowl", 650, 900, look(0, 0.2f))
        val got = FoodMemory.merge(memory.suggest(look(0)), model)
        assertEquals(listOf("burrito bowl", "Chicken rice bowl", "Poke bowl"), got.map { it.label })
    }

    @Test fun itOutlastsTheAppAndForgetsDeletedPhotos() {
        memory.remember("a.jpg", "Pho", 400, 600, look(0))
        memory.remember("b.jpg", "Pho", 400, 600, look(0, 0.1f))
        memory.remember("c.jpg", "Pho", 400, 600, look(0, 0.2f))
        val again = FoodMemory(file)
        assertEquals("Pho", again.suggest(look(0))?.label)
        again.forget(listOf("a.jpg"))
        assertFalse(FoodMemory(file).has("a.jpg"))
        assertNull(FoodMemory(file).suggest(look(0)))
    }

    @Test fun reconfirmingAPhotoReplacesItsFood() {
        memory.remember("a.jpg", "Pho", 400, 600, look(0))
        memory.remember("a.jpg", "Ramen", 500, 700, look(0))
        assertEquals(listOf("Ramen"), memory.entries().map { it.label })
    }

    @Test fun aMemoryThatCannotBeReadIsSetAsideNotOverwritten() {
        val unreadable = byteArrayOf(0, 0, 0, 9, 1, 2, 3)
        file.writeBytes(unreadable)
        memory.remember("a.jpg", "Pho", 400, 600, look(0))
        val old = File(file.path + ".old")
        assertTrue("$old was not kept", old.exists())
        assertArrayEquals(unreadable, old.readBytes())
        assertEquals(listOf("a.jpg"), FoodMemory(file).entries().map { it.photo })
    }

    @Test fun atTheCapTheOldestPhotoGoes() {
        val small = FoodMemory(file, cap = 3)
        repeat(4) { small.remember("$it.jpg", "Food $it", 100, 200, look(it)) }
        assertEquals(listOf("1.jpg", "2.jpg", "3.jpg"), FoodMemory(file).entries().map { it.photo })
    }
}
