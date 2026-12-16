package dev.gzclp.tracker

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.media.ExifInterface
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/** Meal photos from the in-app camera, written as the picker wrote them: 1,440 px on the longest edge, upright, JPEG quality 82. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ShrinkPhotoTest {
    @get:Rule val tmp = TemporaryFolder()

    /** A [width] by [height] JPEG at quality 95, white with its left quarter red, its EXIF saying [orientation] and when it was taken. */
    private fun shot(name: String, width: Int, height: Int, orientation: Int): File {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        Canvas(bitmap).apply {
            drawColor(Color.WHITE)
            drawRect(0f, 0f, width / 4f, height.toFloat(), Paint().apply { color = Color.RED })
        }
        val file = tmp.newFile(name)
        file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 95, it) }
        ExifInterface(file.path).apply {
            setAttribute(ExifInterface.TAG_ORIENTATION, "$orientation")
            setAttribute(ExifInterface.TAG_DATETIME_ORIGINAL, "2026:12:15 12:30:05")
            setAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL, "-08:00")
        }.saveAttributes()
        return file
    }

    private fun shrink(source: File, out: File, vararg taken: Pair<String, String>): Any? {
        var reply: Any? = null
        Files.handle(
            RuntimeEnvironment.getApplication(), MethodCall("shrinkPhoto", mapOf("source" to source.path, "out" to out.path, *taken)),
            object : MethodChannel.Result {
                override fun success(result: Any?) { reply = result }
                override fun error(code: String, message: String?, details: Any?) { reply = "error $message" }
                override fun notImplemented() { reply = "not implemented" }
            },
        )
        return reply
    }

    @Test fun aLargeShotIsSavedUprightAt1440PxOnItsLongestEdge() {
        val source = shot("big.jpg", 4000, 3000, ExifInterface.ORIENTATION_ROTATE_90)
        val out = File(tmp.root, "meal.jpg.tmp")
        assertEquals(out.path, shrink(source, out))
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(out.path, bounds)
        assertEquals(1080, bounds.outWidth)
        assertEquals(1440, bounds.outHeight)
        assertEquals("image/jpeg", bounds.outMimeType)
        val exif = ExifInterface(out.path)
        assertEquals(ExifInterface.ORIENTATION_NORMAL, exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL))
        assertEquals("2026:12:15 12:30:05", exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL))
        assertEquals("-08:00", exif.getAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL))
        val pixels = BitmapFactory.decodeFile(out.path)
        val top = pixels.getPixel(540, 100)
        val bottom = pixels.getPixel(540, 1340)
        assertTrue("the red left edge is now the top", Color.red(top) > 200 && Color.green(top) < 60)
        assertTrue("the white right is now the bottom", Color.green(bottom) > 200)
        assertTrue("re-encoded smaller than the shot", out.length() < source.length())
    }

    @Test fun aPhotoAlready1440PxIsCopiedAsItIs() {
        val source = shot("small.jpg", 1440, 1080, ExifInterface.ORIENTATION_NORMAL)
        val out = File(tmp.root, "meal.jpg.tmp")
        assertEquals(out.path, shrink(source, out))
        assertArrayEquals(source.readBytes(), out.readBytes())
    }

    @Test fun thePhotoTakesItsMealsTimeInExifWhetherShrunkOrCopied() {
        for ((name, width) in listOf("big.jpg" to 4000, "small.jpg" to 1440)) {
            val out = File(tmp.root, "$name.tmp")
            assertEquals(out.path, shrink(shot(name, width, 1080, ExifInterface.ORIENTATION_NORMAL), out, "taken" to "2030:03:14 08:00:00", "offset" to "-07:00"))
            val exif = ExifInterface(out.path)
            assertEquals(name, "2030:03:14 08:00:00", exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL))
            assertEquals(name, "-07:00", exif.getAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL))
        }
    }

    @Test fun aSmallPhotoThatIsNoJpegIsWrittenAsOne() {
        val bitmap = Bitmap.createBitmap(320, 240, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.BLUE) }
        val source = tmp.newFile("synthetic.png").apply { outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) } }
        val out = File(tmp.root, "meal.jpg.tmp")
        assertEquals(out.path, shrink(source, out, "taken" to "2030:03:14 08:00:00", "offset" to "-07:00"))
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(out.path, bounds)
        assertEquals("image/jpeg", bounds.outMimeType)
        assertEquals(320, bounds.outWidth)
        assertEquals("2030:03:14 08:00:00", ExifInterface(out.path).getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL))
    }

    @Test fun aFileThatIsNoPhotoIsRefused() {
        val source = tmp.newFile("note.jpg").apply { writeText("not a photo") }
        assertEquals("error Cannot read note.jpg", shrink(source, File(tmp.root, "meal.jpg.tmp")))
    }

    private fun timed(source: File, out: File): Any? {
        var reply: Any? = null
        Files.handle(
            RuntimeEnvironment.getApplication(),
            MethodCall("timedCopy", mapOf("source" to source.path, "out" to out.path, "taken" to "2030:03:14 08:00:00", "offset" to "-07:00")),
            object : MethodChannel.Result {
                override fun success(result: Any?) { reply = result }
                override fun error(code: String, message: String?, details: Any?) { reply = "error $message" }
                override fun notImplemented() { reply = "not implemented" }
            },
        )
        return reply
    }

    @Test fun aTimedCopyGivesAJpegWithNoTimeTheNamesTimeAndKeepsAnyOther() {
        val bare = tmp.newFile("bare.jpg")
        bare.outputStream().use { Bitmap.createBitmap(40, 30, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG, 90, it) }
        val before = bare.readBytes()
        val out = File(tmp.root, "bare-out.jpg")
        assertEquals(out.path, timed(bare, out))
        assertArrayEquals(before, bare.readBytes())
        ExifInterface(out.path).apply {
            assertEquals("2030:03:14 08:00:00", getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL))
            assertEquals("-07:00", getAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL))
        }
        assertEquals(40, BitmapFactory.decodeFile(out.path).width)

        val dated = shot("dated.jpg", 40, 30, ExifInterface.ORIENTATION_NORMAL)
        val kept = File(tmp.root, "dated-out.jpg")
        timed(dated, kept)
        assertArrayEquals(dated.readBytes(), kept.readBytes())

        val png = tmp.newFile("photo.png")
        png.outputStream().use { Bitmap.createBitmap(40, 30, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.PNG, 100, it) }
        val copied = File(tmp.root, "png-out.jpg")
        timed(png, copied)
        assertArrayEquals(png.readBytes(), copied.readBytes())
    }
}
