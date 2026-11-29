package dev.gzclp.tracker.sync

import android.content.Context
import android.net.Uri
import androidx.documentfile.provider.DocumentFile
import dev.gzclp.tracker.Prefs

/**
 * Mirrors the local log into the user-picked SAF folder that Syncthing shares.
 * Writes only when the folder's log is a prefix of the local one, and then appends just the new tail,
 * so the folder never loses a line it holds. Safe to call any number of times.
 */
class Mirror(private val context: Context, private val prefs: Prefs) {
    fun sync(local: ByteArray): Boolean {
        val uri = prefs.folderUri?.let(Uri::parse) ?: return false
        return try {
            val doc = file(uri, create = true) ?: error("Folder is not writable")
            val resolver = context.contentResolver
            val there = resolver.openInputStream(doc.uri)!!.use { it.readBytes() }
            check(there.size <= local.size && there.indices.all { there[it] == local[it] }) { NOT_HERE }
            if (there.size < local.size) {
                resolver.openOutputStream(doc.uri, "wa")!!.use { it.write(local, there.size, local.size - there.size) }
            }
            check(doc.length() == local.size.toLong()) { "Mirror length mismatch" }
            prefs.lastSyncMillis = System.currentTimeMillis()
            prefs.lastSyncError = null
            true
        } catch (e: Exception) {
            prefs.lastSyncError = e.message ?: e.javaClass.simpleName
            false
        }
    }

    /** The text of [name] in the folder (the mirrored log by default), or null if the folder has none. */
    fun read(uri: Uri, name: String = NAME): String? {
        val doc = DocumentFile.fromTreeUri(context, uri)?.findFile(name) ?: return null
        return context.contentResolver.openInputStream(doc.uri)?.use { it.readBytes().decodeToString() }
    }

    fun folderName(): String? = prefs.folderUri?.let { DocumentFile.fromTreeUri(context, Uri.parse(it))?.name }

    private fun file(tree: Uri, create: Boolean): DocumentFile? {
        val dir = DocumentFile.fromTreeUri(context, tree) ?: return null
        if (!dir.canWrite() && create) return null
        return dir.findFile(NAME) ?: if (create) dir.createFile("application/octet-stream", NAME) else null
    }

    companion object {
        const val NAME = "gzclp-log.jsonl"
        /** Why syncing stopped when the folder's log has lines the phone's does not; Settings offers both ways on under it. */
        const val NOT_HERE = "This folder holds a log that is not on this phone, so nothing was written to it. Restore from it, or choose another folder."
    }
}
