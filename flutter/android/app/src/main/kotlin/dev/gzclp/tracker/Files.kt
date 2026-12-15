package dev.gzclp.tracker

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.provider.MediaStore.Images
import android.provider.MediaStore.MediaColumns
import android.provider.MediaStore.Video
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Where the log lives and the sync folder it is mirrored into (`flutter/lib/app/`). The log is `filesDir/gzclp-log.jsonl`, where the
 * Kotlin app keeps it. The folder is a document tree the user picked, reached as the Kotlin app's `sync/Mirror.kt` reaches it through
 * DocumentFile, here through [DocumentsContract] itself; Dart decides what to write.
 */
object Files {
    const val CHANNEL = "dev.gzclp.tracker/files"
    const val NAME = "gzclp-log.jsonl"
    const val PICK = 2
    const val GALLERY = "Pictures/Repsilon"
    const val MOVIES = "Movies/Repsilon"

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        val reply = try {
            when (call.method) {
                "filesDir" -> context.filesDir.path
                "folderName" -> name(context, Uri.parse(call.arguments as String))
                "readLog" -> read(context, Uri.parse(call.argument<String>("uri")!!), call.argument<Boolean>("create")!!)
                "appendLog" -> append(context, Uri.parse(call.argument<String>("uri")!!), call.argument<ByteArray>("bytes")!!, call.argument<Number>("at")!!.toLong())
                "saveToGallery" -> saveToGallery(context, File(call.arguments as String))
                "saveTimelapse" -> saveTimelapse(context, call.argument<List<String>>("photos")!!.map(::File), call.argument<List<String>>("dates")!!, call.argument<Number>("slotMs")!!.toInt())
                else -> return result.notImplemented()
            }
        } catch (e: Exception) {
            return result.error(e.javaClass.simpleName, e.message ?: e.javaClass.simpleName, null)
        }
        result.success(reply)
    }

    fun pickIntent() = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)

    /** The tree the picker returned, with its grant kept across restarts, as the Kotlin app keeps it; null when nothing was picked. */
    fun picked(context: Context, resultCode: Int, data: Intent?): String? {
        val uri = data?.data?.takeIf { resultCode == Activity.RESULT_OK } ?: return null
        context.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        return uri.toString()
    }

    /** The log's bytes, or null when the folder has none. With [create], a missing log is created empty in a folder that can be written. */
    fun read(context: Context, tree: Uri, create: Boolean): ByteArray? {
        if (create && !canWrite(context, dir(tree))) error("Folder is not writable")
        val doc = find(context, tree)
            ?: if (create) DocumentsContract.createDocument(context.contentResolver, dir(tree), "application/octet-stream", NAME) ?: error("Folder is not writable")
            else return null
        return context.contentResolver.openInputStream(doc)?.use { it.readBytes() } ?: error("Could not read $NAME")
    }

    /** Appends [bytes] to the log, which must still hold [at] bytes, and returns its length after. */
    fun append(context: Context, tree: Uri, bytes: ByteArray, at: Long): Long {
        val doc = find(context, tree) ?: error("No $NAME in that folder")
        check(length(context, doc) == at) { "Mirror length mismatch" }
        context.contentResolver.openOutputStream(doc, "wa")?.use { it.write(bytes) } ?: error("Could not write $NAME")
        return length(context, doc)
    }

    /** The progress photos' timelapse ([Timelapse]) as an mp4 in the gallery under [MOVIES], as its content URI; the photos stay where they are. */
    fun saveTimelapse(context: Context, photos: List<File>, dates: List<String>, slotMs: Int): String {
        val out = File(context.cacheDir, "timelapse-${System.currentTimeMillis()}.mp4")
        try {
            Timelapse.encode(photos, dates, slotMs, out)
            return saveToGallery(context, out, "video/mp4", Video.Media.EXTERNAL_CONTENT_URI, MOVIES)
        } finally {
            out.delete()
        }
    }

    /**
     * A copy of [file], a JPEG unless [mime] says otherwise, in the phone's gallery under [path] of [collection], as its content
     * URI; it needs no permission from Android 10.
     */
    fun saveToGallery(
        context: Context,
        file: File,
        mime: String = "image/jpeg",
        collection: Uri = Images.Media.EXTERNAL_CONTENT_URI,
        path: String = GALLERY,
    ): String {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaColumns.DISPLAY_NAME, file.name)
            put(MediaColumns.MIME_TYPE, mime)
            put(MediaColumns.RELATIVE_PATH, path)
            put(MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(collection, values) ?: error("Could not save to the gallery")
        try {
            resolver.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out) } } ?: error("Could not save to the gallery")
            resolver.update(uri, ContentValues().apply { put(MediaColumns.IS_PENDING, 0) }, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        return uri.toString()
    }

    fun name(context: Context, tree: Uri): String? = query(context, dir(tree), Document.COLUMN_DISPLAY_NAME) { it.getString(0) }

    private fun dir(tree: Uri) = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))

    private fun find(context: Context, tree: Uri): Uri? {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        context.contentResolver.query(children, arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME), null, null, null)?.use { c ->
            while (c.moveToNext()) if (c.getString(1) == NAME) return DocumentsContract.buildDocumentUriUsingTree(tree, c.getString(0))
        }
        return null
    }

    private fun length(context: Context, doc: Uri): Long = query(context, doc, Document.COLUMN_SIZE) { it.getLong(0) } ?: 0

    /** DocumentFile's `canWrite`: a write grant, and a folder that takes new files. */
    private fun canWrite(context: Context, doc: Uri): Boolean {
        if (context.checkCallingOrSelfUriPermission(doc, Intent.FLAG_GRANT_WRITE_URI_PERMISSION) != PackageManager.PERMISSION_GRANTED) return false
        return context.contentResolver.query(doc, arrayOf(Document.COLUMN_MIME_TYPE, Document.COLUMN_FLAGS), null, null, null)?.use { c ->
            if (!c.moveToFirst() || c.getString(0).isNullOrEmpty()) return@use false
            val flags = c.getInt(1)
            flags and Document.FLAG_SUPPORTS_DELETE != 0 || flags and Document.FLAG_SUPPORTS_WRITE != 0 ||
                c.getString(0) == Document.MIME_TYPE_DIR && flags and Document.FLAG_DIR_SUPPORTS_CREATE != 0
        } ?: false
    }

    private fun <T> query(context: Context, doc: Uri, column: String, get: (android.database.Cursor) -> T): T? =
        context.contentResolver.query(doc, arrayOf(column), null, null, null)?.use { if (it.moveToFirst() && !it.isNull(0)) get(it) else null }
}
