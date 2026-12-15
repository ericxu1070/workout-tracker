package dev.gzclp.tracker

import android.app.Activity
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns
import android.view.WindowManager.LayoutParams
import com.google.mlkit.vision.barcode.common.Barcode
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File

/** Account's gym pass and progress photos on the Android side: the bright screen, the scanner's formats, and Save to gallery. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class KeptTest {
    @get:Rule val tmp = TemporaryFolder()

    private fun reply(): Pair<MethodChannel.Result, () -> Any?> {
        var got: Any? = "none"
        return object : MethodChannel.Result {
            override fun success(result: Any?) { got = result }
            override fun error(code: String, message: String?, details: Any?) { got = "error $message" }
            override fun notImplemented() { got = "notImplemented" }
        } to { got }
    }

    @Test fun brightSetsFullBrightnessAndKeepsTheScreenOnThenGivesBothBack() {
        val window = Robolectric.buildActivity(Activity::class.java).setup().get().window
        val (result, got) = reply()
        Screen.handle(window, MethodCall("bright", true), result)
        assertEquals(null, got())
        assertEquals(LayoutParams.BRIGHTNESS_OVERRIDE_FULL, window.attributes.screenBrightness)
        assertTrue(window.attributes.flags and LayoutParams.FLAG_KEEP_SCREEN_ON != 0)
        Screen.handle(window, MethodCall("bright", false), result)
        assertEquals(LayoutParams.BRIGHTNESS_OVERRIDE_NONE, window.attributes.screenBrightness)
        assertEquals(0, window.attributes.flags and LayoutParams.FLAG_KEEP_SCREEN_ON)
        Screen.handle(window, MethodCall("dim", null), result)
        assertEquals("notImplemented", got())
    }

    @Test fun keepOnKeepsTheScreenOnAndThePassAndATimerNeverClearEachOther() {
        val window = Robolectric.buildActivity(Activity::class.java).setup().get().window
        val (result, got) = reply()
        fun on() = window.attributes.flags and LayoutParams.FLAG_KEEP_SCREEN_ON != 0
        Screen.handle(window, MethodCall("keepOn", true), result)
        assertEquals(null, got())
        assertTrue(on())
        assertEquals(LayoutParams.BRIGHTNESS_OVERRIDE_NONE, window.attributes.screenBrightness)
        Screen.handle(window, MethodCall("bright", true), result)
        Screen.handle(window, MethodCall("bright", false), result)
        assertTrue(on())
        Screen.handle(window, MethodCall("bright", true), result)
        Screen.handle(window, MethodCall("keepOn", false), result)
        assertTrue(on())
        assertEquals(LayoutParams.BRIGHTNESS_OVERRIDE_FULL, window.attributes.screenBrightness)
        Screen.handle(window, MethodCall("bright", false), result)
        assertFalse(on())
    }

    @Test fun theScannerReadsFoodFormatsUnlessThePassFormatsAreNamed() {
        assertEquals(listOf(Barcode.FORMAT_EAN_13, Barcode.FORMAT_EAN_8, Barcode.FORMAT_UPC_A, Barcode.FORMAT_UPC_E), BarcodeScanner.formats(null))
        assertEquals(
            listOf(Barcode.FORMAT_CODE_128, Barcode.FORMAT_CODE_39, Barcode.FORMAT_EAN_13, Barcode.FORMAT_QR_CODE, Barcode.FORMAT_PDF417),
            BarcodeScanner.formats(listOf("code128", "code39", "ean13", "qr", "pdf417")),
        )
        assertEquals(listOf(Barcode.FORMAT_QR_CODE), BarcodeScanner.formats(listOf("qr", "aztec")))
    }

    @Test fun saveToGalleryCopiesThePhotoUnderPicturesRepsilonAndPublishesIt() {
        Media.dir = tmp.newFolder("media")
        Robolectric.setupContentProvider(Media::class.java, MediaStore.AUTHORITY)
        val photo = File(tmp.newFolder("progress"), "20300314T080000-0700.jpg").apply { writeBytes(byteArrayOf(1, 2, 3)) }
        val context: Context = RuntimeEnvironment.getApplication()
        val (result, got) = reply()
        Files.handle(context, MethodCall("saveToGallery", photo.path), result)
        assertEquals("content://media/external/images/media/1", got())
        assertEquals("20300314T080000-0700.jpg", Media.inserted!!.getAsString(MediaColumns.DISPLAY_NAME))
        assertEquals("Pictures/Repsilon", Media.inserted!!.getAsString(MediaColumns.RELATIVE_PATH))
        assertEquals("image/jpeg", Media.inserted!!.getAsString(MediaColumns.MIME_TYPE))
        assertEquals(0, Media.updated!!.getAsInteger(MediaColumns.IS_PENDING))
        assertArrayEquals(byteArrayOf(1, 2, 3), File(Media.dir, "1").readBytes())
        assertTrue(photo.exists())
    }

    @Test fun aTimelapseGoesToTheGalleryAsAnMp4UnderMoviesRepsilon() {
        Media.dir = tmp.newFolder("media")
        Robolectric.setupContentProvider(Media::class.java, MediaStore.AUTHORITY)
        val video = tmp.newFile("timelapse.mp4").apply { writeBytes(byteArrayOf(4, 5, 6)) }
        val uri = Files.saveToGallery(RuntimeEnvironment.getApplication(), video, "video/mp4", MediaStore.Video.Media.EXTERNAL_CONTENT_URI, Files.MOVIES)
        assertEquals("content://media/external/video/media/1", uri)
        assertEquals("Movies/Repsilon", Media.inserted!!.getAsString(MediaColumns.RELATIVE_PATH))
        assertEquals("video/mp4", Media.inserted!!.getAsString(MediaColumns.MIME_TYPE))
        assertArrayEquals(byteArrayOf(4, 5, 6), File(Media.dir, "1").readBytes())
    }

    class Media : ContentProvider() {
        companion object {
            lateinit var dir: File
            var inserted: ContentValues? = null
            var updated: ContentValues? = null
        }

        override fun onCreate() = true
        override fun getType(uri: Uri): String? = null
        override fun insert(uri: Uri, values: ContentValues?): Uri {
            inserted = values
            return Uri.withAppendedPath(uri, "1")
        }
        override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<out String>?): Int {
            updated = values
            return 1
        }
        override fun delete(uri: Uri, selection: String?, args: Array<out String>?) = 0
        override fun query(uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, sort: String?): Cursor? = null
        override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor =
            ParcelFileDescriptor.open(File(dir, uri.lastPathSegment!!), ParcelFileDescriptor.parseMode(mode))
    }
}
