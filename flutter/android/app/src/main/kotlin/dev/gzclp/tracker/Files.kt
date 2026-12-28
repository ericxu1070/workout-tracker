package dev.gzclp.tracker

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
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

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        val reply = try {
            when (call.method) {
                "filesDir" -> context.filesDir.path
                "packageName" -> context.packageName
                "updatedAt" -> context.packageManager.getPackageInfo(context.packageName, 0).lastUpdateTime
                "folderName" -> name(context, Uri.parse(call.arguments as String))
                "readLog" -> read(context, Uri.parse(call.argument<String>("uri")!!), call.argument<Boolean>("create")!!)
                "appendLog" -> append(context, Uri.parse(call.argument<String>("uri")!!), call.argument<ByteArray>("bytes")!!, call.argument<Number>("at")!!.toLong())
                "shrinkPhoto" -> shrinkPhoto(File(call.argument<String>("source")!!), File(call.argument<String>("out")!!), call.argument<String>("taken"), call.argument<String>("offset")).path
                "timedCopy" -> timedCopy(File(call.argument<String>("source")!!), File(call.argument<String>("out")!!), call.argument<String>("taken")!!, call.argument<String>("offset")).path
                "galleryList" -> Gallery.list(context, call.argument<String>("folder")!!, call.argument<Boolean>("deep")!!)
                "galleryInsert" -> Gallery.insert(context, File(call.argument<String>("source")!!), call.argument<String>("name")!!, call.argument<String>("folder")!!, call.argument<Number>("takenMs")!!.toLong())
                "galleryAccess" -> Gallery.access(context)
                "linkOpen" -> Gallery.open(context, Uri.parse(call.argument<String>("uri")!!))
                "linkCopy" -> Gallery.copy(context, Uri.parse(call.argument<String>("uri")!!), File(call.argument<String>("out")!!))
                "linkHold" -> Gallery.hold(context, Uri.parse(call.argument<String>("uri")!!))
                "linkRelease" -> Gallery.release(context, Uri.parse(call.argument<String>("uri")!!)).let { null }
                "saveTimelapse" -> makeTimelapse(context, call).let { try { saveVideo(context, it, call.argument<String>("folder")!!) } finally { it.delete() } }
                "makeTimelapse" -> makeTimelapse(context, call).path
                else -> return result.notImplemented()
            }
        } catch (e: Exception) {
            return result.error(e.javaClass.simpleName, e.message ?: e.javaClass.simpleName, null)
        }
        result.success(reply)
    }

    fun pickIntent() = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)

    /** A meal or progress photo's longest edge, as `image_picker` capped it. */
    const val PHOTO_LONG = 1440

    /** A meal or progress photo's JPEG quality, as `image_picker` wrote it. */
    const val PHOTO_QUALITY = 82

    /**
     * [source] written to [out] as a meal or progress photo: copied as it is when it is a JPEG whose longest edge is at most
     * [PHOTO_LONG], else upright as its EXIF says, scaled to at most [PHOTO_LONG] on that edge and saved as a JPEG at
     * [PHOTO_QUALITY]. Its EXIF capture time becomes [taken] at [offset] when given, else stays the source's.
     */
    fun shrinkPhoto(source: File, out: File, taken: String? = null, offset: String? = null): File {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(source.path, bounds)
        val long = maxOf(bounds.outWidth, bounds.outHeight)
        if (long <= 0) error("Cannot read ${source.name}")
        val exif = ExifInterface(source.path)
        if (long <= PHOTO_LONG && bounds.outMimeType == "image/jpeg") {
            source.copyTo(out, overwrite = true)
            if (taken != null) ExifInterface(out.path).apply { stamp(this, taken, offset) }.saveAttributes()
            return out
        }
        var sample = 1
        while (long / (sample * 2) >= PHOTO_LONG) sample *= 2
        val raw = BitmapFactory.decodeFile(source.path, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: error("Cannot read ${source.name}")
        val turn = when (exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> 0f
        }
        val scale = minOf(1f, PHOTO_LONG.toFloat() / maxOf(raw.width, raw.height))
        val upright = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, Matrix().apply { postScale(scale, scale); postRotate(turn) }, true)
        out.outputStream().use { if (!upright.compress(Bitmap.CompressFormat.JPEG, PHOTO_QUALITY, it)) error("Cannot write ${out.name}") }
        ExifInterface(out.path).apply {
            setAttribute(ExifInterface.TAG_ORIENTATION, "${ExifInterface.ORIENTATION_NORMAL}")
            if (taken != null) stamp(this, taken, offset)
            else for (tag in listOf(ExifInterface.TAG_DATETIME_ORIGINAL, ExifInterface.TAG_OFFSET_TIME_ORIGINAL)) exif.getAttribute(tag)?.let { setAttribute(tag, it) }
        }.saveAttributes()
        return out
    }

    /**
     * [source] copied to [out], with [taken] and [offset] written as its EXIF time when it is a JPEG that has none: MediaStore dates a
     * photo only by its EXIF, and ignores an app's own `DATE_TAKEN`.
     */
    fun timedCopy(source: File, out: File, taken: String, offset: String?): File {
        source.copyTo(out, overwrite = true)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(out.path, bounds)
        if (bounds.outMimeType != "image/jpeg") return out
        val exif = ExifInterface(out.path)
        if (exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL) == null) {
            stamp(exif, taken, offset)
            exif.saveAttributes()
        }
        return out
    }

    private fun stamp(exif: ExifInterface, taken: String, offset: String?) {
        for (tag in listOf(ExifInterface.TAG_DATETIME_ORIGINAL, ExifInterface.TAG_DATETIME_DIGITIZED, ExifInterface.TAG_DATETIME)) exif.setAttribute(tag, taken)
        for (tag in listOf(ExifInterface.TAG_OFFSET_TIME_ORIGINAL, ExifInterface.TAG_OFFSET_TIME_DIGITIZED, ExifInterface.TAG_OFFSET_TIME)) exif.setAttribute(tag, offset)
    }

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

    /** The progress photos' timelapse ([Timelapse]) as an mp4 in the cache, for the caller to delete; the photos stay where they are. */
    private fun makeTimelapse(context: Context, call: MethodCall): File {
        val out = File(context.cacheDir, "timelapse-${System.currentTimeMillis()}.mp4")
        try {
            Timelapse.encode(
                call.argument<List<String>>("photos")!!.map(::File),
                call.argument<List<String>>("dates")!!,
                call.argument<Number>("slotMs")!!.toInt(),
                call.argument<Boolean>("fade")!!,
                out,
                call.argument<List<List<Number>?>>("aligns")?.map { it?.map(Number::toFloat) },
            )
        } catch (e: Exception) {
            out.delete()
            throw e
        }
        return out
    }

    /** A copy of [file] in the phone's gallery in [folder], as its content URI; it needs no permission. */
    fun saveVideo(context: Context, file: File, folder: String): String {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaColumns.DISPLAY_NAME, file.name)
            put(MediaColumns.MIME_TYPE, "video/mp4")
            put(MediaColumns.RELATIVE_PATH, folder)
            put(MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(Video.Media.EXTERNAL_CONTENT_URI, values) ?: error("Could not save to the gallery")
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
