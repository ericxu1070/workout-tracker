package dev.gzclp.tracker

import android.app.Activity
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File
import java.io.FileOutputStream
import java.nio.file.Files as NioFiles

/** The files channel against a real folder on disk, served the way a documents provider serves a picked tree. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class FilesTest {
    @get:Rule val tmp = TemporaryFolder()
    private val context: Context = RuntimeEnvironment.getApplication()
    private lateinit var folder: File
    private val tree = DocumentsContract.buildTreeDocumentUri(Folder.AUTHORITY, Folder.ROOT).toString()
    private val there get() = File(folder, Files.NAME)

    @Before fun setUp() {
        folder = tmp.newFolder("Sync")
        Folder.dir = folder
        Robolectric.setupContentProvider(Folder::class.java, Folder.AUTHORITY)
    }

    /** One call the way `flutter/lib/app/mirror.dart` sends it: its reply, or the error message Dart reads. */
    private fun call(method: String, args: Any?): Pair<Any?, String?> {
        var reply: Any? = null
        var error: String? = null
        Files.handle(
            context, MethodCall(method, args),
            object : MethodChannel.Result {
                override fun success(result: Any?) { reply = result }
                override fun error(code: String, message: String?, details: Any?) { error = message }
                override fun notImplemented() = throw AssertionError("not implemented: $method")
            },
        )
        return reply to error
    }

    private fun read(create: Boolean, uri: String = tree) = call("readLog", mapOf("uri" to uri, "create" to create))

    private fun append(bytes: String, at: Int) = call("appendLog", mapOf("uri" to tree, "bytes" to bytes.toByteArray(), "at" to at))

    @Test fun theLogIsWhereTheKotlinAppKeepsIt() {
        val (dir, error) = call("filesDir", null)
        assertNull(error)
        assertEquals(File(context.dataDir, "files"), File(dir as String))
        assertNotEquals("not path_provider's documents folder", context.getDir("flutter", Context.MODE_PRIVATE).path, dir)
        FileOutputStream(File(context.filesDir, "gzclp-log.jsonl"), true).use { it.write("{\"v\":2,\"seq\":1}\n".toByteArray()) }
        assertEquals("{\"v\":2,\"seq\":1}\n", File("$dir/gzclp-log.jsonl").readText())
    }

    @Test fun anEmptyFolderGetsTheLogCreatedThenOnlyAppended() {
        assertArrayEquals(ByteArray(0), read(create = true).first as ByteArray)
        assertTrue(there.exists())
        assertEquals(11L to null, append("{\"seq\":1}\n\n", 0))
        val inode = NioFiles.getAttribute(there.toPath(), "unix:ino")
        assertEquals(21L to null, append("{\"seq\":2}\n", 11))
        assertEquals("{\"seq\":1}\n\n{\"seq\":2}\n", there.readText())
        assertEquals(inode, NioFiles.getAttribute(there.toPath(), "unix:ino"))
        assertArrayEquals(there.readBytes(), read(create = true).first as ByteArray)
    }

    @Test fun anAppendRefusesWhenTheFolderLogMovedSinceItWasRead() {
        there.writeText("{\"seq\":1}\n")
        assertEquals(null to "Mirror length mismatch", append("{\"seq\":2}\n", 5))
        assertEquals("{\"seq\":1}\n", there.readText())
    }

    @Test fun readingForARestoreNeverCreatesTheLog() {
        assertEquals(null to null, read(create = false))
        assertFalse(there.exists())
        there.writeText("{\"seq\":1}")
        assertEquals("{\"seq\":1}", (read(create = false).first as ByteArray).decodeToString())
    }

    @Test fun aFolderThatIsGoneCannotBeWritten() {
        val gone = DocumentsContract.buildTreeDocumentUri(Folder.AUTHORITY, "missing").toString()
        assertEquals(null to "Folder is not writable", read(create = true, uri = gone))
        assertEquals(null to null, read(create = false, uri = gone))
    }

    @Test fun theFolderIsNamedAsThePickerShowsIt() {
        assertEquals("Sync" to null, call("folderName", tree))
    }

    @Test fun aPickedFolderKeepsItsGrantAndACancelledPickIsNothing() {
        val uri = Uri.parse(tree)
        assertEquals(Intent.ACTION_OPEN_DOCUMENT_TREE, Files.pickIntent().action)
        assertEquals(tree, Files.picked(context, Activity.RESULT_OK, Intent().setData(uri)))
        val grant = context.contentResolver.persistedUriPermissions.single()
        assertEquals(uri, grant.uri)
        assertTrue(grant.isReadPermission && grant.isWritePermission)
        assertNull(Files.picked(context, Activity.RESULT_CANCELED, Intent().setData(uri)))
        assertNull(Files.picked(context, Activity.RESULT_OK, null))
    }

    /** One folder of plain files, served the way a documents provider serves a picked tree. */
    class Folder : ContentProvider() {
        companion object {
            const val AUTHORITY = "test.files"
            const val ROOT = "root"
            lateinit var dir: File
        }

        private fun file(id: String) = if (id == ROOT) dir else File(dir, id)

        override fun onCreate() = true
        override fun getType(uri: Uri): String? = null
        override fun insert(uri: Uri, values: ContentValues?): Uri? = null
        override fun delete(uri: Uri, selection: String?, args: Array<out String>?) = 0
        override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<out String>?) = 0

        override fun query(uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, sort: String?): Cursor {
            val cols = projection ?: arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE, Document.COLUMN_SIZE, Document.COLUMN_FLAGS)
            val c = MatrixCursor(cols)
            val id = DocumentsContract.getDocumentId(uri)
            if (!dir.exists() || (id != ROOT && !file(id).exists())) return c
            val ids = if (uri.lastPathSegment == "children") dir.list()!!.sorted() else listOf(id)
            for (i in ids) {
                val f = file(i)
                c.addRow(
                    cols.map { col ->
                        when (col) {
                            Document.COLUMN_DOCUMENT_ID -> i
                            Document.COLUMN_DISPLAY_NAME -> f.name
                            Document.COLUMN_MIME_TYPE -> if (f.isDirectory) Document.MIME_TYPE_DIR else "application/octet-stream"
                            Document.COLUMN_SIZE -> f.length()
                            Document.COLUMN_FLAGS -> if (f.isDirectory) Document.FLAG_DIR_SUPPORTS_CREATE else Document.FLAG_SUPPORTS_WRITE
                            else -> null
                        }
                    },
                )
            }
            return c
        }

        override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor =
            ParcelFileDescriptor.open(file(DocumentsContract.getDocumentId(uri)), ParcelFileDescriptor.parseMode(mode))

        override fun call(method: String, arg: String?, extras: Bundle?): Bundle? {
            if (method != "android:createDocument") return null
            val parent = extras!!.getParcelable("uri", Uri::class.java)!!
            val name = extras.getString(Document.COLUMN_DISPLAY_NAME)!!
            File(dir, name).createNewFile()
            return Bundle().apply { putParcelable("uri", DocumentsContract.buildDocumentUriUsingTree(parent, name)) }
        }
    }
}
