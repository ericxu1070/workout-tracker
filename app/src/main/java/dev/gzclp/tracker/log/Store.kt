package dev.gzclp.tracker.log

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.format.DateTimeFormatter

/**
 * The append-only JSONL log in app-private storage is the source of truth; [state] is its fold.
 * All writes go through [dispatch], which is serialized.
 */
class Store(private val file: File) {
    private val _state = MutableStateFlow(load())
    val state: StateFlow<AppState> = _state

    @Synchronized
    fun dispatch(now: OffsetDateTime, build: (AppState) -> List<Event>): List<Entry> {
        val events = build(_state.value)
        if (events.isEmpty()) return emptyList()
        var seq = _state.value.lastSeq
        val entries = events.map { Entry(++seq, now, it) }
        FileOutputStream(file, true).use { out ->
            out.write(entries.joinToString("") { LogCodec.encode(it) + "\n" }.toByteArray())
            out.fd.sync()
        }
        // A remap rewrites earlier lines, and a set deleted from a finished workout undoes what it led to, so the state is folded again from the file.
        val before = _state.value
        _state.value = if (entries.any { e -> e.event is ExerciseRemap || e.event.let { it is SetCleared && it.sessionId != before.active?.id } }) load() else entries.fold(before) { s, e -> s.apply(e) }
        return entries
    }

    @Synchronized
    fun bytes(): ByteArray = if (file.exists()) file.readBytes() else ByteArray(0)

    /** Replaces the local log with [text] from the synced folder, keeping a copy of any log it replaces. Returns entries read. */
    @Synchronized
    fun restore(text: String): Int {
        val entries = text.lineSequence().filter { it.isNotBlank() }.mapNotNull { LogCodec.decode(it) }.toList()
        require(entries.any { it.event is ProgramStart }) { "No program found in that log" }
        val tmp = File(file.parentFile, file.name + ".restore")
        FileOutputStream(tmp).use { out ->
            // Kept as read, so the folder's log stays a prefix of this one and syncing appends to it rather than stopping.
            out.write(text.toByteArray())
            if (!text.endsWith('\n')) out.write('\n'.code)
            out.fd.sync()
        }
        if (file.length() > 0) {
            // Named by when it was replaced, so a later restore never overwrites an earlier saved log.
            val stamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss"))
            file.copyTo(generateSequence(1) { it + 1 }.map { File(file.parentFile, "${file.name}.replaced-$stamp" + if (it > 1) "-$it" else "") }.first { !it.exists() })
        }
        check(tmp.renameTo(file)) { "Could not replace the local log" }
        _state.value = load()
        return entries.size
    }

    private fun load(): AppState {
        if (!file.exists()) return AppState()
        dropTornTail()
        val lines = file.readLines().filter { it.isNotBlank() }
        val entries = lines.mapNotNull { LogCodec.decode(it) }
        // A log from an older schema version reads as nothing; set it aside so new seq numbers never collide with it.
        if (lines.isNotEmpty() && entries.isEmpty()) file.renameTo(File(file.parentFile, file.name + ".old"))
        return AppState.fold(entries)
    }

    /** A crash mid-append can leave a partial last line; drop it so the next append starts clean. */
    private fun dropTornTail() {
        RandomAccessFile(file, "rw").use { raf ->
            val len = raf.length()
            if (len == 0L) return
            raf.seek(len - 1)
            if (raf.read() == '\n'.code) return
            var pos = len - 1
            while (pos > 0) {
                raf.seek(pos - 1)
                if (raf.read() == '\n'.code) break
                pos--
            }
            raf.setLength(pos)
        }
    }
}
