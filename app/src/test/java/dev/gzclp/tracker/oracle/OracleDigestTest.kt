package dev.gzclp.tracker.oracle

import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.time.LocalDate

/** Writes `OUT/<name>.digest` for every `IN/<name>.jsonl` with `-PgzclpOracleIn=IN -PgzclpOracleOut=OUT` (oracle/README.md, "Running"). */
class OracleDigestTest {
    @Test fun digestsEveryLog() {
        val input = System.getProperty("gzclp.oracleIn")
        val output = System.getProperty("gzclp.oracleOut")
        assumeTrue("set -PgzclpOracleIn=DIR -PgzclpOracleOut=DIR to digest a folder of logs", input != null && output != null)
        val today = LocalDate.parse(System.getProperty("gzclp.oracleToday") ?: "2030-03-15")
        val out = File(output!!).apply { mkdirs() }
        val logs = File(input!!).listFiles { f -> f.name.endsWith(".jsonl") }!!.sortedBy { it.name }
        logs.parallelStream().forEach { f -> File(out, f.name.removeSuffix(".jsonl") + ".digest").writeText(digest(readLog(f.readBytes()), today)) }
        println("digests=${logs.size}")
    }
}

/** A log's lines as the app reads its file: everything after the last `\n` is an append in progress and dropped, and lines split as `readLines` splits them. */
fun readLog(bytes: ByteArray): List<String> {
    val end = bytes.lastIndexOf('\n'.code.toByte()) + 1
    return String(bytes, 0, end, Charsets.UTF_8).lines()
}
