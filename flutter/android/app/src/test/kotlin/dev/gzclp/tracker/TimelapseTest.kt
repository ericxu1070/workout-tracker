package dev.gzclp.tracker

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Rect
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs

/** The timelapse video's frames (ADR 66): the same order and timing as the app's slideshow, each photo framed as the camera frames it, in the encoder's colors. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TimelapseTest {
    @Test fun eachPhotoHoldsItsSlotAndFadesInOverTheOneBeforeThroughTheFirstHalf() {
        assertEquals(12, Timelapse.slotFrames(400))
        assertEquals(6, Timelapse.slotFrames(200))
        assertEquals(24, Timelapse.slotFrames(800))
        assertEquals(36, Timelapse.frames(3, 400))
        assertEquals(Timelapse.Frame(0, 0, 1f), Timelapse.frame(0, 12, true))
        assertEquals(Timelapse.Frame(0, 0, 1f), Timelapse.frame(11, 12, true))
        assertEquals(Timelapse.Frame(0, 1, 0f), Timelapse.frame(12, 12, true))
        assertEquals(Timelapse.Frame(0, 1, 0.5f), Timelapse.frame(15, 12, true))
        assertEquals(Timelapse.Frame(0, 1, 1f), Timelapse.frame(18, 12, true))
        assertEquals(Timelapse.Frame(1, 2, 1f), Timelapse.frame(35, 12, true))
    }

    @Test fun theDateSwitchesToTheIncomingPhotoHalfwayThroughItsFade() {
        assertEquals(0, Timelapse.Frame(0, 1, 0.4f).dated)
        assertEquals(1, Timelapse.Frame(0, 1, 0.6f).dated)
        assertEquals(1, Timelapse.Frame(0, 1, 1f).dated)
    }

    @Test fun aHardCutShowsEachPhotoWholeFromItsFirstFrame() {
        assertEquals(Timelapse.Frame(0, 0, 1f), Timelapse.frame(0, 12, false))
        assertEquals(Timelapse.Frame(0, 1, 1f), Timelapse.frame(12, 12, false))
        assertEquals(Timelapse.Frame(0, 1, 1f), Timelapse.frame(15, 12, false))
        assertEquals(Timelapse.Frame(1, 2, 1f), Timelapse.frame(24, 12, false))
    }

    @Test fun eachPhotoIsCroppedToTheCamerasThreeByFourFrameAboutItsCenter() {
        assertEquals(Rect(0, 0, 3000, 4000), Timelapse.crop(3000, 4000))
        assertEquals(Rect(875, 0, 3125, 3000), Timelapse.crop(4000, 3000))
        assertEquals(Rect(0, 240, 1080, 1680), Timelapse.crop(1080, 1920))
        assertEquals(Rect(0, 0, 120, 160), Timelapse.crop(120, 160))
        assertEquals(Timelapse.PHOTO_HEIGHT + Timelapse.DATE_BAND, Timelapse.HEIGHT)
        assertEquals(0, Timelapse.HEIGHT % 16)
    }

    @Test fun yuvMatchesBt601ForPlainColors() {
        for ((argb, want) in listOf(Color.BLACK to Triple(16, 128, 128), Color.WHITE to Triple(235, 128, 128), Color.RED to Triple(82, 90, 240))) {
            val (y, u, v) = Timelapse.yuv(IntArray(16) { argb }, 4, 4)
            assertEquals(16, y.size)
            assertEquals(4, u.size)
            assertTrue(y.all { abs((it.toInt() and 0xff) - want.first) <= 1 })
            assertTrue(u.all { abs((it.toInt() and 0xff) - want.second) <= 1 })
            assertTrue(v.all { abs((it.toInt() and 0xff) - want.third) <= 1 })
        }
    }

    @Test fun aFrameDrawsThePhotoOverTheOneBeforeAtItsOpacityOnBlack() {
        val red = Bitmap.createBitmap(30, 40, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.RED) }
        val blue = Bitmap.createBitmap(30, 40, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.BLUE) }
        val frame = Bitmap.createBitmap(Timelapse.WIDTH, Timelapse.HEIGHT, Bitmap.Config.ARGB_8888)
        val photos = listOf(red, blue)
        Timelapse.draw(Canvas(frame), photos::get, listOf("Jan 13", "Feb 12"), Timelapse.Frame(0, 1, 0.5f))
        for (x in listOf(2, Timelapse.WIDTH / 2, Timelapse.WIDTH - 3)) {
            val c = frame.getPixel(x, 400)
            assertTrue(abs(Color.red(c) - 128) < 4 && abs(Color.blue(c) - 128) < 4)
        }
        assertEquals(Color.BLACK, frame.getPixel(5, Timelapse.HEIGHT - 5))
        Timelapse.draw(Canvas(frame), photos::get, listOf("Jan 13", "Feb 12"), Timelapse.Frame(0, 1, 1f))
        assertEquals(Color.BLUE, frame.getPixel(Timelapse.WIDTH / 2, 400))
        val band = (0 until Timelapse.WIDTH).count { frame.getPixel(it, Timelapse.HEIGHT - 48) != Color.BLACK }
        assertTrue("the date is drawn under the photo", band > 0)
    }

    @Test fun anAlignedPhotoMovesAsItsAlignSaysOverBlackAndStaysInItsFrame() {
        val blue = Bitmap.createBitmap(30, 40, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.BLUE) }
        val frame = Bitmap.createBitmap(Timelapse.WIDTH, Timelapse.HEIGHT, Bitmap.Config.ARGB_8888)
        Timelapse.draw(Canvas(frame), { blue }, listOf("Jan 13"), Timelapse.Frame(0, 0, 1f), listOf(listOf(1f, 0f, 0.5f, 0f)))
        assertEquals(Color.BLACK, frame.getPixel(Timelapse.WIDTH / 4, 400))
        assertEquals(Color.BLUE, frame.getPixel(Timelapse.WIDTH * 3 / 4, 400))
        Timelapse.draw(Canvas(frame), { blue }, listOf("Jan 13"), Timelapse.Frame(0, 0, 1f), listOf(listOf(2f, 0f, 0f, 0f)))
        assertEquals(Color.BLUE, frame.getPixel(Timelapse.WIDTH - 3, Timelapse.PHOTO_HEIGHT - 3))
        assertEquals("a scaled photo stays out of the date band", Color.BLACK, frame.getPixel(5, Timelapse.HEIGHT - 5))
    }
}
