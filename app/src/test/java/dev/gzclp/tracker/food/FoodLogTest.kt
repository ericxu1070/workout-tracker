package dev.gzclp.tracker.food

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.ExifInterface
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.nio.file.Files
import java.time.OffsetDateTime
import java.time.ZoneId
import dev.gzclp.tracker.ui.photoTimeNote

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35])
class FoodLogTest {
    private val dir = Files.createTempDirectory("food").toFile()
    private val log = FoodLog(File(dir, "food"))
    private val noon = OffsetDateTime.parse("2026-11-10T12:30:05-08:00")

    private fun photo(w: Int, h: Int, orientation: Int? = null) = File.createTempFile("camera", ".jpg", dir).apply {
        outputStream().use { Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG, 90, it) }
        if (orientation != null) ExifInterface(path).apply { setAttribute(ExifInterface.TAG_ORIENTATION, "$orientation"); saveAttributes() }
    }

    private fun size(f: File) = BitmapFactory.Options().apply { inJustDecodeBounds = true }.also { BitmapFactory.decodeFile(f.path, it) }.let { it.outWidth to it.outHeight }

    @Test fun namesRoundTripWithTheirOffset() {
        assertEquals("20261110T123005-0800.jpg", FoodLog.name(noon))
        assertEquals(noon, FoodLog.parse(FoodLog.name(noon)))
        assertNull(FoodLog.parse("20261110T123005-0800.jpg.tmp"))
        assertNull(FoodLog.parse("notes.jpg"))
    }

    @Test fun addDownscalesListsAndDeletes() {
        val cam = photo(4000, 3000)
        val meal = log.add(cam, noon.plusNanos(5))
        assertFalse(cam.exists())
        assertEquals(noon, meal.at)
        assertEquals(1440 to 1080, size(meal.file))

        // A second photo in the same second gets the next second, and meals come back oldest first.
        val second = log.add(photo(800, 600), noon)
        assertEquals(noon.plusSeconds(1), second.at)
        assertEquals(800 to 600, size(second.file))
        val early = log.add(photo(100, 100), noon.minusHours(4))
        assertEquals(listOf(early, meal, second), log.meals())

        assertTrue(log.delete(meal))
        assertEquals(listOf(early, second), log.meals())
    }

    @Test fun aMealsPhotosShareItsTimeAndCountAsOneMeal() {
        val meal = log.add(listOf(photo(400, 300), photo(400, 300), photo(400, 300)), noon)
        val base = "20261110T123005-0800"
        assertEquals(listOf("$base.jpg", "${base}_2.jpg", "${base}_3.jpg"), meal.photos.map { it.name })
        assertEquals(listOf(meal), log.meals())
        val more = log.addPhoto(meal, photo(400, 300))
        assertEquals("${base}_4.jpg", more.photos.last().name)
        assertEquals(1, log.meals().size)
        assertEquals(4, log.meals().single().photos.size)
        assertEquals(noon, FoodLog.parse("${base}_4.jpg"))
    }

    /** v3.4 parsed the whole name as the time, so it lists a meal's first photo and skips the rest. */
    @Test fun anOlderVersionSeesOnlyTheFirstPhoto() {
        val v34 = java.time.format.DateTimeFormatter.ofPattern("uuuuMMdd'T'HHmmssxx")
        fun oldParse(name: String) = runCatching { OffsetDateTime.parse(name.removeSuffix(".jpg"), v34) }.getOrNull()
        val meal = log.add(listOf(photo(400, 300), photo(400, 300)), noon)
        assertEquals(listOf(noon, null), meal.photos.map { oldParse(it.name) })
    }

    @Test fun onlyNumberedSuffixesFromTwoAreMealPhotos() {
        for (bad in listOf("_1", "_0", "_02", "_x", "_", "_2_3")) assertNull(bad, FoodLog.parse("20261110T123005-0800$bad.jpg"))
    }

    /** A meal whose first photo is gone still holds its second; a new meal at that time moves a second on instead of joining it. */
    @Test fun aNewMealNeverJoinsAnOlderOne() {
        val meal = log.add(listOf(photo(400, 300), photo(400, 300)), noon)
        assertTrue(log.removePhoto(meal, meal.photos[0]))
        val left = log.meals().single()
        assertEquals(listOf("20261110T123005-0800_2.jpg"), left.photos.map { it.name })
        val next = log.add(photo(400, 300), noon)
        assertEquals(noon.plusSeconds(1), next.at)
        assertEquals(2, log.meals().size)
    }

    @Test fun twoMealsASecondApartStayTwoMeals() {
        log.add(listOf(photo(400, 300), photo(400, 300)), noon)
        log.add(listOf(photo(400, 300), photo(400, 300)), noon.plusSeconds(1))
        assertEquals(listOf(2, 2), log.meals().map { it.photos.size })
    }

    @Test fun deletingAMealDeletesEveryPhoto() {
        val meal = log.add(listOf(photo(400, 300), photo(400, 300)), noon)
        assertTrue(log.delete(meal))
        assertTrue(meal.photos.none { it.exists() })
        assertEquals(emptyList<Meal>(), log.meals())
    }

    @Test fun cameraRotationIsAppliedSoSavedPhotosAreUpright() {
        val meal = log.add(photo(4000, 3000, ExifInterface.ORIENTATION_ROTATE_90), noon)
        assertEquals(1080 to 1440, size(meal.file))
    }

    /** Every shape keeps a short side as wide as the meal sheet shows it; a panorama stops at the long limit instead. */
    @Test fun theShortSideIsCappedWhateverTheShape() {
        for ((cam, saved) in listOf(
            (2268 to 4032) to (1080 to 1920), (3024 to 4032) to (1080 to 1440), (4032 to 2268) to (1920 to 1080),
            (3000 to 3000) to (1080 to 1080), (12000 to 1500) to (4096 to 512),
        )) assertEquals("$cam", saved, size(log.add(photo(cam.first, cam.second), noon).file))
    }

    @Test fun anUnreadablePhotoIsNotSaved() {
        val bad = File(dir, "camera.jpg").apply { writeText("not a jpeg") }
        assertTrue(runCatching { log.add(bad, noon) }.isFailure)
        assertEquals(emptyList<Meal>(), log.meals())
    }

    private val la = ZoneId.of("America/Los_Angeles")

    @Test fun exifTimeUsesItsOffsetElseTheLocalZone() {
        assertEquals(OffsetDateTime.parse("2026-11-10T12:30:05-05:00"), FoodLog.takenAt("2026:11:10 12:30:05", "-05:00", la))
        assertEquals(noon, FoodLog.takenAt("2026:11:10 12:30:05", null, la))
        assertEquals(noon, FoodLog.takenAt(" 2026:11:10 12:30:05 ", "garbage", la))
        assertNull(FoodLog.takenAt(null, "-05:00", la))
        assertNull(FoodLog.takenAt("    :  :     :  :  ", null, la))
        assertNull(FoodLog.takenAt("2026:13:40 12:30:05", null, la))
    }

    @Test fun exifTimeIsReadFromThePhoto() {
        val f = photo(10, 10)
        assertNull(FoodLog.takenAt(f, la))
        ExifInterface(f.path).apply {
            setAttribute(ExifInterface.TAG_DATETIME_ORIGINAL, "2026:11:10 12:30:05")
            setAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL, "-08:00")
            setAttribute(ExifInterface.TAG_DATETIME, "2026:11:12 08:00:00") // edited later: capture time, not edit time
            saveAttributes()
        }
        assertEquals(noon, FoodLog.takenAt(f, la))
        assertNull(FoodLog.takenAt(File(dir, "missing.jpg"), la))
    }

    @Test fun onlyAPastWeekPhotoTimeIsFeasible() {
        assertTrue(FoodLog.feasible(noon, noon))
        assertTrue(FoodLog.feasible(noon.minusDays(7), noon))
        assertFalse(FoodLog.feasible(noon.minusDays(7).minusSeconds(1), noon))
        assertFalse(FoodLog.feasible(noon.plusSeconds(1), noon))
        // Same instant written in another offset is not in the future.
        assertTrue(FoodLog.feasible(OffsetDateTime.parse("2026-11-10T15:30:05-05:00"), noon))

        assertNull(photoTimeNote(noon.minusHours(2), noon))
        assertTrue(photoTimeNote(null, noon)!!.startsWith("This photo does not say when"))
        assertTrue(photoTimeNote(noon.plusHours(1), noon)!!.contains("future"))
        assertTrue(photoTimeNote(noon.minusDays(30), noon)!!.contains("over a week ago"))
    }
}
