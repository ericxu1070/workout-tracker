package dev.gzclp.tracker.oracle

import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.LogCodec
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assume
import org.junit.Test
import java.io.File
import java.lang.reflect.Modifier

/**
 * The checked-in `oracle/scripts` sample is what [ScriptGen] writes now, with the log Kotlin writes for each script;
 * `-PgzclpUpdateGolden=1` rewrites them. The Dart port plays the same scripts and must write the same bytes.
 *
 * A restart a third of the way in usually writes the same log. When it does not, Kotlin's restarted log is kept as
 * `restart/NNNN.jsonl`, and Dart, restarted at the same step, must write that one.
 */
class ScriptsTest {
    private val dir = File("../oracle/scripts")
    private val tmp = java.nio.file.Files.createTempDirectory("scripts").toFile()

    private fun name(seed: Int) = "%04d".format(seed)

    private class Written(val steps: List<JsonObject>, val text: String, val log: ByteArray, val restart: ByteArray?)

    private fun generate(seed: Int): Written {
        val log = File(tmp, "gen.jsonl")
        val steps = ScriptGen(seed, log).script()
        val bytes = log.readBytes()
        return Written(steps, Scripts.text(seed, steps), bytes, restarted(steps).takeUnless { it.contentEquals(bytes) })
    }

    private fun restarted(steps: List<JsonObject>, from: ByteArray? = null): ByteArray {
        val log = File(tmp, "restart.jsonl")
        Scripts.play(steps, log, steps.size / 3, from)
        return log.readBytes()
    }

    private fun files(out: File, seed: Int) = Triple(File(out, "${name(seed)}.json"), File(out, "${name(seed)}.jsonl"), File(out, "restart/${name(seed)}.jsonl"))

    private fun save(out: File, seed: Int, w: Written) {
        val (script, log, restart) = files(out, seed)
        out.mkdirs()
        script.writeText(w.text)
        log.writeBytes(w.log)
        if (w.restart == null) restart.delete() else restart.apply { parentFile.mkdirs() }.writeBytes(w.restart)
    }

    private fun saved(out: File, seed: Int, w: Written): Boolean {
        val (script, log, restart) = files(out, seed)
        return script.exists() && script.readText() == w.text && log.exists() && log.readBytes().contentEquals(w.log) &&
            (if (w.restart == null) !restart.exists() else restart.exists() && restart.readBytes().contentEquals(w.restart))
    }

    @Test
    fun sampleIsWhatTheGeneratorWritesNow() {
        val update = System.getProperty("gzclp.updateGolden") != null
        val stale = (1..SAMPLE).mapNotNull { seed ->
            val w = generate(seed)
            if (update) save(dir, seed, w)
            name(seed).takeUnless { update || saved(dir, seed, w) }
        }
        assertEquals("stale oracle/scripts files; rerun with -PgzclpUpdateGolden=1", emptyList<String>(), stale)
    }

    @Test
    fun playingAScriptWritesItsLogStraightThroughAndRestarted() {
        val wrong = (1..SAMPLE).flatMap { seed ->
            val (script, log, restart) = files(dir, seed)
            val steps = Scripts.steps(script.readText())
            val want = log.readBytes()
            val play = File(tmp, "play.jsonl")
            Scripts.play(steps, play)
            listOfNotNull(
                "${name(seed)} straight".takeUnless { play.readBytes().contentEquals(want) },
                "${name(seed)} restarted".takeUnless { restarted(steps).contentEquals(if (restart.exists()) restart.readBytes() else want) },
            )
        }
        assertEquals(emptyList<String>(), wrong)
    }

    @Test
    fun sampleCallsEveryCommandBothWritingAndWritingNothing() {
        val wrote = mutableSetOf<String>()
        val nothing = mutableSetOf<String>()
        (1..SAMPLE).forEach { seed ->
            val steps = Scripts.steps(File(dir, "${name(seed)}.json").readText())
            val log = File(tmp, "cover.jsonl")
            log.delete()
            val runner = ScriptRunner(log)
            steps.forEach { step ->
                val before = runner.state.lastSeq
                val (called, result) = runner.run(step)
                if (result != null || runner.state.lastSeq > before) wrote += called else nothing += called
            }
        }
        val methods = Commands::class.java.declaredMethods.filter { Modifier.isPublic(it.modifiers) && !it.isSynthetic && !it.name.startsWith("get") }
        val writes = methods.filter { "log.Event" in it.genericReturnType.typeName }.map { it.name }.toSet()
        val queries = methods.map { it.name }.toSet() - writes
        val missing = (writes - wrote).map { "$it never wrote" } + (writes - nothing - setOf("setup")).map { "$it never wrote nothing" } +
            (queries - wrote).map { "$it never asked" }
        assertEquals(emptyList<String>(), missing.sorted())
    }

    /**
     * `-PgzclpOracleScripts=N` writes scripts 1 to N and Kotlin's logs to `app/build/oracle-scripts`, as the sample is
     * written. Once the Dart test has played them (`ORACLE_SCRIPTS=../app/build/oracle-scripts`) and written its own
     * logs to `dart/`, a second run also reads those: every Dart line decodes, the bytes are Kotlin's, and Kotlin
     * restarted on a Dart log writes what it writes restarted on its own.
     */
    @Test
    fun fullRun() {
        val count = System.getProperty("gzclp.oracleScripts")?.toInt()
        Assume.assumeTrue("set -PgzclpOracleScripts=N", count != null)
        val out = File("build/oracle-scripts")
        val wrong = mutableListOf<String>()
        val restartDiffers = mutableListOf<String>()
        val calls = sortedMapOf<String, Int>()
        var steps = 0
        var lines = 0
        var bytes = 0L
        var dart = 0
        (1..count!!).forEach { seed ->
            val w = generate(seed)
            if (files(out, seed).first.exists() && !saved(out, seed, w)) wrong += "${name(seed)} differs from the last run"
            save(out, seed, w)
            steps += w.steps.size
            lines += Scripts.newlines(w.log).size
            bytes += w.log.size
            if (w.restart != null) restartDiffers += name(seed)
            w.steps.forEach { calls.merge(it.getValue("cmd").jsonPrimitive.content, 1, Int::plus) }
            val d = File(out, "dart/${name(seed)}.jsonl")
            if (d.exists()) {
                dart++
                val theirs = d.readBytes()
                val undecoded = d.readLines().count { it.isNotBlank() && LogCodec.decode(it) == null }
                if (undecoded > 0) wrong += "${name(seed)} dart: $undecoded lines do not decode"
                if (!theirs.contentEquals(w.log)) wrong += "${name(seed)} dart bytes"
                if (!restarted(w.steps, theirs).contentEquals(w.restart ?: w.log)) wrong += "${name(seed)} restarted on the Dart log"
            }
        }
        File(out, "kotlin-summary.txt").writeText(
            "scripts=$count steps=$steps lines=$lines bytes=$bytes dart=$dart wrong=${wrong.size}\n" +
                "restartDiffers=$restartDiffers\n$calls\n$wrong\n",
        )
        assertEquals(emptyList<String>(), wrong)
    }

    companion object {
        const val SAMPLE = 200
    }
}
