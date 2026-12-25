package dev.gzclp.tracker

import android.Manifest
import android.content.ContentProvider
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.File

/** `Gallery.kt` against a MediaStore that keeps its rows in memory and its files on disk, as `flutter/lib/food/gallery.dart` calls it. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class GalleryTest {
    @get:Rule val tmp = TemporaryFolder()
    private val context: Context = RuntimeEnvironment.getApplication()

    @Before fun setUp() {
        Store.dir = tmp.newFolder("media")
        Store.rows.clear()
        Store.next = 0
        Store.renameOnInsert = false
        Store.cutOnPublish = false
        Robolectric.setupContentProvider(Store::class.java, MediaStore.AUTHORITY)
    }

    private fun call(method: String, args: Any?): Any? {
        var reply: Any? = null
        Files.handle(
            context, MethodCall(method, args),
            object : MethodChannel.Result {
                override fun success(result: Any?) { reply = result }
                override fun error(code: String, message: String?, details: Any?) { reply = "error $message" }
                override fun notImplemented() = throw AssertionError("not implemented: $method")
            },
        )
        return reply
    }

    private fun photo(bytes: ByteArray) = tmp.newFile().apply { writeBytes(bytes) }

    private fun insert(source: File, name: String, folder: String) =
        call("galleryInsert", mapOf("source" to source.path, "name" to name, "folder" to folder, "takenMs" to 1_900_000_000_000L))

    @Test fun anInsertIsPublishedUnderItsFolderAndReadBack() {
        @Suppress("UNCHECKED_CAST")
        val item = insert(photo(byteArrayOf(1, 2, 3)), "20300314T080000-0700.jpg", "Pictures/Repsilon/Meals") as Map<String, Any?>
        assertEquals("content://media/external/images/media/1", item["uri"])
        assertEquals("20300314T080000-0700.jpg", item["name"])
        assertEquals("Pictures/Repsilon/Meals", item["folder"])
        assertEquals(3L, item["size"])
        assertEquals(true, item["owned"])
        assertArrayEquals(byteArrayOf(1, 2, 3), File(item["path"] as String).readBytes())
        val row = Store.rows.single()
        assertEquals("image/jpeg", row.getAsString(MediaColumns.MIME_TYPE))
        assertEquals(1_900_000_000_000L, row.getAsLong(MediaStore.Images.Media.DATE_TAKEN))
        assertEquals(0, row.getAsInteger(MediaColumns.IS_PENDING))
    }

    @Test fun anInsertTheGalleryRenamedOrCutShortIsDeletedAndFails() {
        Store.renameOnInsert = true
        assertEquals("error The gallery changed 20300314T080000-0700.jpg", insert(photo(byteArrayOf(1)), "20300314T080000-0700.jpg", "Pictures/Repsilon/Meals"))
        assertTrue(Store.rows.isEmpty())
        Store.renameOnInsert = false
        Store.cutOnPublish = true
        assertEquals("error The gallery changed 20300314T080000-0700.jpg", insert(photo(byteArrayOf(1, 2)), "20300314T080000-0700.jpg", "Pictures/Repsilon/Meals"))
        assertTrue(Store.rows.isEmpty())
    }

    @Test fun aListReadsOneFolderOrTheFoldersUnderIt() {
        insert(photo(byteArrayOf(1)), "a.jpg", "Pictures/Repsilon/Meals")
        insert(photo(byteArrayOf(2)), "b.jpg", "Pictures/Repsilon/Body/Biceps")
        insert(photo(byteArrayOf(3)), "c.jpg", "Pictures/Repsilon")
        Store.add("d.jpg", "Pictures/Repsilon/Meals/", "com.other.app")
        @Suppress("UNCHECKED_CAST")
        fun names(folder: String, deep: Boolean) =
            (call("galleryList", mapOf("folder" to folder, "deep" to deep)) as List<Map<String, Any?>>).map { "${it["name"]} ${it["owned"]}" }
        assertEquals(listOf("a.jpg true", "d.jpg false"), names("Pictures/Repsilon/Meals", false))
        assertEquals(listOf("b.jpg true"), names("Pictures/Repsilon/Body", true))
        assertEquals(listOf("c.jpg true"), names("Pictures/Repsilon", false))
    }

    @Test fun anotherAppsPhotoIsAskedAboutTogetherWithTheRestAndItsOwnNeverAre() {
        insert(photo(byteArrayOf(1)), "a.jpg", "Pictures/Repsilon/Body/Arms")
        val other = Store.add("b.jpg", "Pictures/Repsilon/Body/Arms/", "com.other.app")
        val own = Uri.parse("content://media/external/images/media/1")
        val gone = Uri.parse("content://media/external/images/media/99")
        assertEquals(listOf(own, other), Gallery.toAsk(context, listOf(own, gone, other)))
        assertEquals(emptyList<Uri>(), Gallery.toAsk(context, listOf(own, gone)))
        assertEquals(listOf("Pictures/Repsilon/Body/Arms/"), Store.rows.map { it.getAsString(MediaColumns.RELATIVE_PATH).trimEnd('/') + "/" }.distinct())
        assertEquals(false, Gallery.move(context, listOf(own, other), "Pictures/Repsilon/Body/Biceps"))
        assertEquals("Pictures/Repsilon/Body/Biceps/", Store.rows[0].getAsString(MediaColumns.RELATIVE_PATH))
        assertEquals("Pictures/Repsilon/Body/Arms/", Store.rows[1].getAsString(MediaColumns.RELATIVE_PATH))
        assertEquals(false, Gallery.delete(context, listOf(own, other)))
        assertEquals(listOf("b.jpg"), Store.rows.map { it.getAsString(MediaColumns.DISPLAY_NAME) })
    }

    @Test fun aPhotoAlreadyGoneFromTheGalleryCountsAsDeletedOrMoved() {
        val gone = Store.add("a.jpg", "Pictures/Repsilon/Meals/", context.packageName)
        val kept = Store.add("b.jpg", "Pictures/Repsilon/Meals/", context.packageName)
        Store.rows.removeAt(0)
        assertEquals(true, Gallery.move(context, listOf(gone, kept), "Pictures/Repsilon/Body/Arms"))
        assertEquals("Pictures/Repsilon/Body/Arms/", Store.rows.single().getAsString(MediaColumns.RELATIVE_PATH))
        assertEquals(true, Gallery.delete(context, listOf(gone, kept)))
        assertEquals(emptyList<ContentValues>(), Store.rows)
    }

    @Test fun accessIsFullPartialOrNoneByThePermissionsGranted() {
        assertEquals("none", call("galleryAccess", null))
        shadowOf(RuntimeEnvironment.getApplication()).grantPermissions(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        assertEquals("partial", call("galleryAccess", null))
        shadowOf(RuntimeEnvironment.getApplication()).grantPermissions(Manifest.permission.READ_MEDIA_IMAGES)
        assertEquals("full", call("galleryAccess", null))
        assertArrayEquals(arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED), Gallery.wanted())
    }

    /** MediaStore's images: rows in memory, each file under [dir] by its id, owned by this app unless added with another owner. */
    class Store : ContentProvider() {
        companion object {
            lateinit var dir: File
            val rows = mutableListOf<ContentValues>()
            var next = 0
            var renameOnInsert = false
            var cutOnPublish = false
            private const val OWNER = "owner"

            fun add(name: String, path: String, owner: String): Uri {
                val id = ++next
                File(dir, "$id").writeBytes(byteArrayOf(9))
                rows += ContentValues().apply {
                    put(MediaColumns._ID, id)
                    put(MediaColumns.DISPLAY_NAME, name)
                    put(MediaColumns.RELATIVE_PATH, path)
                    put(OWNER, owner)
                }
                return ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id.toLong())
            }

            private fun row(uri: Uri) = rows.firstOrNull { it.getAsInteger(MediaColumns._ID) == ContentUris.parseId(uri).toInt() }
        }

        override fun onCreate() = true
        override fun getType(uri: Uri): String? = null

        override fun insert(uri: Uri, values: ContentValues?): Uri {
            val id = ++next
            rows += ContentValues(values).apply {
                put(MediaColumns._ID, id)
                put(OWNER, context!!.packageName)
                if (renameOnInsert) put(MediaColumns.DISPLAY_NAME, getAsString(MediaColumns.DISPLAY_NAME).replace(".jpg", " (1).jpg"))
            }
            return ContentUris.withAppendedId(uri, id.toLong())
        }

        override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<out String>?): Int {
            val row = row(uri) ?: throw SecurityException("not found")
            if (row.getAsString(OWNER) != context!!.packageName) throw SecurityException("not yours")
            row.putAll(values)
            if (cutOnPublish && values?.getAsInteger(MediaColumns.IS_PENDING) == 0) File(dir, "${row.getAsInteger(MediaColumns._ID)}").writeBytes(byteArrayOf(1))
            return 1
        }

        override fun delete(uri: Uri, selection: String?, args: Array<out String>?): Int {
            val row = row(uri) ?: throw SecurityException("not found")
            if (row.getAsString(OWNER) != context!!.packageName) throw SecurityException("not yours")
            rows.remove(row)
            return 1
        }

        override fun query(uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, sort: String?): Cursor {
            val path = args?.firstOrNull()
            val found = if (selection?.startsWith(MediaColumns._ID) == true) {
                rows.filter { it.getAsString(MediaColumns._ID) == args!!.single() }
            } else if (uri.pathSegments.last() == "media") {
                rows.filter { r ->
                    val p = r.getAsString(MediaColumns.RELATIVE_PATH)
                    if (selection!!.contains("LIKE")) p.startsWith(path!!.removeSuffix("%")) else p == path
                }
            } else listOfNotNull(row(uri))
            return MatrixCursor(projection).apply {
                for (r in found) {
                    val file = File(dir, "${r.getAsInteger(MediaColumns._ID)}")
                    addRow(projection!!.map { column ->
                        when (column) {
                            MediaColumns.SIZE -> file.length()
                            MediaColumns.DATA -> file.path
                            MediaColumns.OWNER_PACKAGE_NAME -> r.getAsString(OWNER)
                            else -> r.get(column)
                        }
                    })
                }
            }
        }

        override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor =
            ParcelFileDescriptor.open(File(dir, uri.lastPathSegment!!), ParcelFileDescriptor.parseMode(mode))
    }
}
