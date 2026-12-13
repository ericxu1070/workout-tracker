package dev.gzclp.tracker.oracle

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import dev.gzclp.tracker.Prefs
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.ProgramStart
import dev.gzclp.tracker.log.Store
import dev.gzclp.tracker.oracle.EngineCasesB.j
import dev.gzclp.tracker.sync.Mirror
import dev.gzclp.tracker.sync.MirrorTest
import kotlinx.serialization.json.JsonElement
import org.robolectric.Robolectric
import java.io.File
import java.time.OffsetDateTime
import java.util.Base64
import java.util.Random

/**
 * The sync folder's decisions, made by the real `Mirror.sync` and `Store.restore` against a folder served the way the app reaches a
 * picked tree ([MirrorTest.Folder]), for `oracle/cases/mirror.json`. Bytes are base64, and a missing file is null.
 *
 * A `sync` case gives the folder's log and the phone's, and records whether the sync wrote, the error it left, and the folder's log
 * after. A `restore` case plays `AppModel.restore` over a phone log: each folder log in turn is read, restored, merged
 * (`Commands.merge`, stamped [mergeAt]) and synced back. It records the notice, the phone's log, the logs set aside, and the folder's
 * log after the last one.
 */
class MirrorCases(private val context: Context, private val root: File) {
    private val prefs = Prefs(context)
    private val mirror = Mirror(context, prefs)
    private val t0 = OffsetDateTime.parse("2026-03-02T07:00:00-08:00")
    private val mergeAt = OffsetDateTime.parse("2026-06-01T12:00:00-07:00")
    private val folder = File(root, "Sync")
    private val there = File(folder, Mirror.NAME)
    private var logs = 0

    fun cases(): List<JsonElement> {
        folder.mkdirs()
        MirrorTest.Folder.dir = folder
        Robolectric.setupContentProvider(MirrorTest.Folder::class.java, MirrorTest.Folder.AUTHORITY)
        prefs.folderUri = DocumentsContract.buildTreeDocumentUri(MirrorTest.Folder.AUTHORITY, MirrorTest.Folder.ROOT).toString()
        return syncs() + restores()
    }

    private fun b64(bytes: ByteArray?) = bytes?.let { Base64.getEncoder().encodeToString(it) }

    private fun bytes(s: String) = s.toByteArray()

    /** A started log with a weigh-in on each of [days] days, and with [quick] a quick-logged custom exercise, as a phone writes them. */
    private fun log(days: Int, quick: String? = null): ByteArray {
        val s = Store(File(root, "log-${logs++}.jsonl"))
        s.dispatch(t0) { listOf(ProgramStart(Lift.entries.associate { it.id to 100 }, Programs.GZCLP)) }
        repeat(days) { d ->
            val at = t0.plusDays(d + 1L)
            s.dispatch(at) { listOf(BodyWeightLogged("w$d", LogCodec.TS.format(at), 180.0 + d / 10.0)) }
        }
        if (quick != null) s.dispatch(t0.plusDays(days + 1L)) { Commands.quickLog(it, quick, 3, 8, 95, t0.plusDays(days + 1L)) }
        return s.bytes()
    }

    private fun weighIns(days: Int) = log(days).decodeToString().lines().drop(1).joinToString("\n").toByteArray()

    private fun put(file: File, bytes: ByteArray?) {
        if (bytes == null) file.delete() else file.writeBytes(bytes)
    }

    private fun read(file: File) = if (file.exists()) file.readBytes() else null

    private fun sync(folderLog: ByteArray?, local: ByteArray): JsonElement {
        put(there, folderLog)
        prefs.lastSyncError = null
        val ok = mirror.sync(local)
        return j(
            mapOf(
                "in" to mapOf("kind" to "sync", "folder" to b64(folderLog), "local" to b64(local)),
                "out" to mapOf("ok" to ok, "error" to prefs.lastSyncError, "folder" to b64(read(there))),
            ),
        )
    }

    private fun syncs(): List<JsonElement> {
        val l = log(3)
        val other = log(4, "Curl 💪 ü")
        val foreign = other.decodeToString().lines().last { it.isNotBlank() } + "\n"
        val lineEnds = l.indices.filter { l[it] == '\n'.code.toByte() }.map { it + 1 }
        val hand = listOf(
            null to l, null to ByteArray(0), ByteArray(0) to l, ByteArray(0) to ByteArray(0), l to l, l to ByteArray(0),
            l + bytes(foreign) to l, l + bytes(foreign) to l + bytes("{\"v\":2,\"seq\":9}\n"), l to l.copyOf(l.size - 1),
            l.copyOf(l.size - 1) + byteArrayOf('x'.code.toByte()) to l, l + bytes("{\"v\":1}\n") to l,
            l.copyOf(17) to l, byteArrayOf(-1, -2, 10) to byteArrayOf(-1, -2, 10, -19, -96, -128, 10),
            bytes("﻿") + l to bytes("﻿") + l + bytes(foreign), other to l,
        ) + lineEnds.map { l.copyOf(it) to l }
        val r = Random(301)
        val random = List(80) {
            val local = if (r.nextBoolean()) l else other
            val cut = r.nextInt(local.size + 1)
            val folderLog = when (r.nextInt(4)) {
                0 -> local.copyOf(cut)
                1 -> local.copyOf(cut).also { if (cut > 0) it[r.nextInt(cut)] = (r.nextInt(256) - 128).toByte() }
                2 -> local + ByteArray(r.nextInt(3) + 1) { (r.nextInt(94) + 32).toByte() }
                else -> local.copyOf(cut) + bytes(foreign)
            }
            folderLog to local
        }
        return (hand + random).map { (folderLog, local) -> sync(folderLog, local) }
    }

    private fun restore(local: ByteArray?, folders: List<ByteArray?>): JsonElement {
        val dir = File(root, "restore-${logs++}").apply { mkdirs() }
        val file = File(dir, Mirror.NAME)
        put(file, local)
        val store = Store(file)
        var notice = ""
        var failed = false
        for (f in folders) {
            put(there, f)
            prefs.lastSyncError = null
            try {
                val text = mirror.read(Uri.parse(prefs.folderUri)) ?: error("No ${Mirror.NAME} in that folder")
                val n = store.restore(text)
                store.dispatch(mergeAt, Commands::merge)
                mirror.sync(store.bytes())
                notice = "Restored $n log entries"
                failed = false
            } catch (e: Exception) {
                notice = e.message ?: "Restore failed"
                failed = true
            }
        }
        val replaced = dir.listFiles { x -> x.name.startsWith("${Mirror.NAME}.replaced-") }!!.sortedBy { it.name }.map { b64(it.readBytes()) }
        return j(
            mapOf(
                "in" to mapOf("kind" to "restore", "local" to b64(local), "folders" to folders.map(::b64)),
                "out" to mapOf(
                    "notice" to notice, "failed" to failed, "error" to prefs.lastSyncError, "log" to b64(read(file)),
                    "replaced" to replaced, "folder" to b64(read(there)),
                ),
            ),
        )
    }

    private fun restores(): List<JsonElement> {
        val l = log(5)
        val m = log(1)
        val text = l.decodeToString()
        val utf8 = listOf(byteArrayOf(-1), byteArrayOf(-19, -96, -128), byteArrayOf(-61), byteArrayOf(-16, -97, -110))
        val inLastLine = text.trimEnd('\n').lastIndexOf('\n') + 12
        val odd = listOf(
            text.trimEnd('\n'), text + "\n\n", text.replaceFirst("\n", "\nnot json\n"), text.replace("\n", "\r\n"),
            text.replace("\n", "\r"), "﻿" + text, text + "{\"v\":2,\"seq\":7,\"ts\"", "  \n\t\n" + text,
        ).map(::bytes) + utf8.map { bad -> l.copyOf(inLastLine) + bad + l.copyOfRange(inLastLine, l.size) } + listOf(log(2, "Side planks"), log(2, "Curl 💪"))
        return listOf(
            restore(null, listOf(l)), restore(m, listOf(l)), restore(ByteArray(0), listOf(l)), restore(m + bytes("{\"v\":2,"), listOf(l)),
            restore(m, listOf(l, l)), restore(m, listOf(l, m)), restore(m, listOf(null)), restore(m, listOf(weighIns(3))),
            restore(m, listOf(ByteArray(0))), restore(null, listOf(bytes("not json\n"))), restore(m, listOf(null, l)),
            restore(m, listOf(weighIns(2), l)), restore(bytes("{\"v\":1}\n"), listOf(l)),
        ) + odd.map { restore(m, listOf(it)) }
    }
}
