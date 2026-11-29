package dev.gzclp.tracker.sync

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.Prefs
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.Store
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.time.OffsetDateTime

/** Mirror against a real folder on disk, reached the way the app reaches it: a SAF tree uri, DocumentFile and the content resolver. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class MirrorTest {
    @get:Rule val tmp = TemporaryFolder()
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val prefs = Prefs(context)
    private val mirror = Mirror(context, prefs)
    private val t0 = OffsetDateTime.parse("2026-03-02T07:00:00-08:00")
    private lateinit var folder: File
    private val there get() = File(folder, Mirror.NAME)

    @Before fun setUp() {
        folder = tmp.newFolder("Sync")
        Folder.dir = folder
        Robolectric.setupContentProvider(Folder::class.java, Folder.AUTHORITY)
        prefs.folderUri = DocumentsContract.buildTreeDocumentUri(Folder.AUTHORITY, Folder.ROOT).toString()
    }

    /** A started log with a weigh-in on each of [days] days, like a phone's. */
    private fun log(name: String, days: Int = 3): Store {
        val s = Store(File(tmp.root, name))
        s.dispatch(t0) { Commands.setup(Lift.entries.associateWith { 100 }, Programs.GZCLP) }
        repeat(days) { s.weigh(it + 1L) }
        return s
    }

    private fun Store.weigh(day: Long) = t0.plusDays(day).let { at -> dispatch(at) { listOf(BodyWeightLogged("w$day", LogCodec.TS.format(at), 180.0 + day)) } }

    private fun refused(folderBefore: ByteArray, local: ByteArray) {
        assertFalse("a sync that would lose the folder's log does not happen", mirror.sync(local))
        assertArrayEquals("the folder's log is untouched", folderBefore, there.readBytes())
        assertEquals(Mirror.NOT_HERE, prefs.lastSyncError)
    }

    @Test fun aFailedRestoreLeavesAnEmptyPhoneAndTheNextSyncKeepsTheFolderLog() {
        // The folder holds years of training; restoring it failed, so the phone's own log is still empty.
        val years = log("folder.jsonl", 40).bytes().also { there.writeBytes(it) }
        refused(years, ByteArray(0))
        // Restoring from it is the way out: syncing works again and the error clears.
        val phone = Store(File(tmp.root, "restored.jsonl"))
        phone.restore(mirror.read(Uri.parse(prefs.folderUri))!!)
        phone.weigh(60)
        assertTrue(mirror.sync(phone.bytes()))
        assertNull(prefs.lastSyncError)
        assertArrayEquals(years, there.readBytes().copyOf(years.size))
        assertArrayEquals(phone.bytes(), there.readBytes())
    }

    @Test fun choosingAFolderThatHoldsAnotherLogKeepsIt() {
        // Settings, Sync folder, on a phone that already started its own program.
        val years = log("folder.jsonl", 40).bytes().also { there.writeBytes(it) }
        val phone = log("phone.jsonl", 1)
        val own = phone.bytes()
        refused(years, own)
        // Restore from this folder, offered under the refusal: the phone takes the folder's log, keeps a copy of its own, and syncs again.
        phone.restore(mirror.read(Uri.parse(prefs.folderUri))!!)
        assertEquals(setOf(own.decodeToString()), replaced("phone.jsonl"))
        phone.weigh(60)
        assertTrue(mirror.sync(phone.bytes()))
        assertNull(prefs.lastSyncError)
        assertArrayEquals(years, there.readBytes().copyOf(years.size))
        assertArrayEquals(phone.bytes(), there.readBytes())
    }

    /** The logs saved aside when [name] was replaced. */
    private fun replaced(name: String) = tmp.root.listFiles { f -> f.name.startsWith("$name.replaced-") }!!.map { it.readText() }.toSet()

    @Test fun twoRestoresKeepBothReplacedLogs() {
        // Phone log A, restored from folder B, then from folder C: A and B are both kept, even when both land in the same second.
        val phone = log("phone.jsonl", 1)
        val a = phone.bytes().decodeToString()
        val b = log("b.jsonl", 2).bytes().decodeToString()
        val c = log("c.jsonl", 3).bytes().decodeToString()
        phone.restore(b)
        phone.restore(c)
        assertEquals(setOf(a, b), replaced("phone.jsonl"))
        assertEquals(c, phone.bytes().decodeToString())
    }

    @Test fun linesAddedToTheFolderLogElsewhereAreKept() {
        val phone = log("phone.jsonl")
        assertTrue(mirror.sync(phone.bytes()))
        // Another device appends to the folder log, so its length no longer matches what this phone wrote.
        there.appendText(log("laptop.jsonl", 4).bytes().decodeToString().lines().last { it.isNotBlank() } + "\n")
        val grown = there.readBytes()
        phone.weigh(9)
        refused(grown, phone.bytes())
    }

    @Test fun aLogSetAsideAsAnOlderVersionDoesNotEmptyTheFolder() {
        // The phone mirrored its log, then a newer app set that log aside as unreadable, which leaves the phone empty.
        val phone = log("phone.jsonl")
        assertTrue(mirror.sync(phone.bytes()))
        val mirrored = there.readBytes()
        refused(mirrored, ByteArray(0))
    }

    @Test fun aFailedSyncDoesNotTurnTheNextOneIntoARewrite() {
        val phone = log("phone.jsonl")
        assertTrue(mirror.sync(phone.bytes()))
        // The folder is briefly unreachable, then comes back holding lines this phone never wrote.
        val uri = prefs.folderUri
        prefs.folderUri = "content://${Folder.AUTHORITY}/tree/missing"
        assertFalse(mirror.sync(phone.bytes()))
        prefs.folderUri = uri
        there.appendText("{\"v\":1}\n")
        refused(there.readBytes(), phone.bytes())
    }

    @Test fun aNormalSyncAppendsOnlyTheNewLines() {
        val phone = log("phone.jsonl")
        assertTrue("an empty folder gets the whole log", mirror.sync(phone.bytes()))
        assertArrayEquals(phone.bytes(), there.readBytes())
        val inode = java.nio.file.Files.getAttribute(there.toPath(), "unix:ino")
        phone.weigh(9)
        assertTrue(mirror.sync(phone.bytes()))
        assertTrue("and again, with nothing new", mirror.sync(phone.bytes()))
        assertArrayEquals(phone.bytes(), there.readBytes())
        assertEquals(inode, java.nio.file.Files.getAttribute(there.toPath(), "unix:ino"))
        assertNull(prefs.lastSyncError)
    }

    @Test fun aGoodRestoreSyncsBackOnTopOfTheFolderLog() {
        // Awkward endings a hand-edited or half-synced log can have: no final newline, blank lines, a line from nowhere.
        val body = log("folder.jsonl", 5).bytes().decodeToString()
        for (text in listOf(body.trimEnd('\n'), body + "\n\n", body.replaceFirst("\n", "\nnot json\n"))) {
            there.writeText(text)
            val phone = Store(File(tmp.newFolder(), "restored.jsonl"))
            phone.restore(mirror.read(Uri.parse(prefs.folderUri))!!)
            phone.weigh(30)
            assertTrue(mirror.sync(phone.bytes()))
            assertTrue("the folder still starts with its own log", there.readText().startsWith(text))
            assertArrayEquals(phone.bytes(), there.readBytes())
        }
    }

    /** One folder of plain files, served the way a documents provider serves a picked tree. */
    class Folder : ContentProvider() {
        companion object {
            const val AUTHORITY = "test.sync"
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
                c.addRow(cols.map { col ->
                    when (col) {
                        Document.COLUMN_DOCUMENT_ID -> i
                        Document.COLUMN_DISPLAY_NAME -> f.name
                        Document.COLUMN_MIME_TYPE -> if (f.isDirectory) Document.MIME_TYPE_DIR else "application/octet-stream"
                        Document.COLUMN_SIZE -> f.length()
                        Document.COLUMN_FLAGS -> if (f.isDirectory) Document.FLAG_DIR_SUPPORTS_CREATE else Document.FLAG_SUPPORTS_WRITE
                        else -> null
                    }
                })
            }
            return c
        }

        override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor =
            ParcelFileDescriptor.open(file(DocumentsContract.getDocumentId(uri)), ParcelFileDescriptor.parseMode(mode))

        override fun call(method: String, arg: String?, extras: Bundle?): Bundle? {
            // DocumentsContract.createDocument sends the parent as "uri" and reads the new document back from it.
            if (method != "android:createDocument") return null
            val parent = extras!!.getParcelable("uri", Uri::class.java)!!
            val name = extras.getString(Document.COLUMN_DISPLAY_NAME)!!
            File(dir, name).createNewFile()
            return Bundle().apply { putParcelable("uri", DocumentsContract.buildDocumentUriUsingTree(parent, name)) }
        }
    }
}
