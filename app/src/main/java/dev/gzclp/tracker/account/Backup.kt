package dev.gzclp.tracker.account

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.addJsonObject

/** How a backup run ended, short of [Waits], [Expired] or [SignedOut], which it throws. */
sealed interface BackupResult {
    /** The server holds every one of this phone's [lines]. */
    data class Done(val lines: Int) : BackupResult

    /** The two logs went separate ways, and only the user can say which to keep; the backup holds [lines] lines, when known. */
    data class Diverged(val lines: Long?) : BackupResult

    /** This account's backup is at its limit (100,000 lines or 20,000,000 bytes). */
    data object Full : BackupResult

    /** The whole database is nearly full, for everyone (`server_full`): nothing is wrong here, so try again in a few hours. */
    data object ServerFull : BackupResult

    /** This phone's line [seq] cannot be sent as it is (not the next number, not a JSON line, or over 16,384 bytes). */
    data class Stuck(val seq: Long) : BackupResult
}

/**
 * The log's copy on the server, as `supabase/README.md` "Back up" and "Restore" describe: lines go up in order and are never
 * changed, and the phone's log stays the source of truth.
 */
class Backup(private val api: Supabase, private val account: Account) {
    /** Sends the lines of [log] (the phone's log file) the server does not have yet. */
    fun run(log: ByteArray): BackupResult {
        val lines = lines(log)
        // A log_gap means another phone on the account changed the server copy since step 1; start again from there, a few times.
        attempts@ for (attempt in 1..3) {
            val head = head()
            if (head != null && (head.first > lines.size || lines[(head.first - 1).toInt()] != head.second)) return BackupResult.Diverged(head.first)
            var next = head?.first?.toInt() ?: 0
            while (next < lines.size) {
                var end = next
                while (end < lines.size && end - next < BATCH && sendable(end + 1L, lines[end])) end++
                if (end == next) return BackupResult.Stuck(next + 1L)
                val rows = buildJsonArray {
                    for (i in next until end) addJsonObject {
                        put("seq", i + 1)
                        put("line", lines[i])
                    }
                }
                val r = account.call { api.rest("POST", "log_lines", it, rows.toString(), "return=minimal") }
                when {
                    r.ok -> next = end
                    r.word == "log_gap" -> continue@attempts
                    // Another phone wrote these lines first; how many the backup now holds is not known without asking again.
                    r.word == "log_conflict" -> return BackupResult.Diverged(null)
                    r.word == "log_full" -> return BackupResult.Full
                    r.word == "server_full" -> return BackupResult.ServerFull
                    else -> r.orWait("Backup")
                }
            }
            return BackupResult.Done(lines.size)
        }
        throw Waits("The backup kept changing while this phone sent to it")
    }

    /** The server's newest line, as its seq and text; null when the backup is empty. */
    fun head(): Pair<Long, String>? = rows(account.call { api.rest("GET", "log_lines?select=seq,line&order=seq.desc&limit=1", it) }.orWait("Backup")).firstOrNull()

    /** The whole backup as a log file's text, read in pages of [PAGE] lines; empty when there is none. */
    fun download(): String {
        val out = StringBuilder()
        var last = 0L
        while (true) {
            val after = if (last > 0) "&seq=gt.$last" else ""
            val page = rows(account.call { api.rest("GET", "log_lines?select=seq,line$after&order=seq&limit=$PAGE", it) }.orWait("Restore"))
            for ((seq, line) in page) {
                check(seq == last + 1) { "The backup skips from line $last to $seq" }
                out.append(line).append('\n')
                last = seq
            }
            if (page.size < PAGE) return out.toString()
        }
    }

    /** Removes the log's copy and the lifts friends read; the profile, friend code and friends stay. */
    fun delete() {
        account.call { api.rest("POST", "rpc/delete_backup", it, "{}") }.orWait("Delete backup")
    }

    /** Removes the sign-in and everything the account owns on the server, then signs out here. */
    fun deleteAccount() {
        account.call { api.rest("POST", "rpc/delete_account", it, "{}") }.orWait("Delete account")
        account.clear()
    }

    private fun rows(r: Reply): List<Pair<Long, String>> = (json.parseToJsonElement(r.body) as JsonArray).map {
        val o = it.jsonObject
        o.getValue("seq").jsonPrimitive.longOrNull!! to o.getValue("line").jsonPrimitive.contentOrNull!!
    }

    companion object {
        /** Rows a request sends, and the most the Data API returns (`api.max_rows`). */
        const val BATCH = 1000
        const val PAGE = 1000
        /** The longest line the server keeps, in bytes. */
        const val MAX_LINE = 16_384
        private val json = Json

        /** The log file's lines, as the store reads them. */
        fun lines(log: ByteArray): List<String> = log.decodeToString().split('\n').filter { it.isNotBlank() }

        /** Whether [line] can be the server's line [seq]: a JSON object whose own seq is [seq], within the size limit. */
        internal fun sendable(seq: Long, line: String): Boolean =
            line.toByteArray().size <= MAX_LINE && runCatching { (json.parseToJsonElement(line) as JsonObject)["seq"]?.jsonPrimitive?.longOrNull == seq }.getOrDefault(false)
    }
}
