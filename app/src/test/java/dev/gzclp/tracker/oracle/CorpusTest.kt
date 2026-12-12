package dev.gzclp.tracker.oracle

import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.util.stream.IntStream

/** Writes the oracle's corpus with `-PgzclpOracleCorpus=DIR` (oracle/README.md, "Running"); skipped without it. */
class CorpusTest {
    @Test fun writesTheCorpus() {
        val dir = System.getProperty("gzclp.oracleCorpus")
        assumeTrue("set -PgzclpOracleCorpus=DIR to write the corpus", dir != null)
        val out = File(dir!!).apply { mkdirs() }
        val count = System.getProperty("gzclp.oracleCount")?.toInt() ?: 10_000
        val seed = System.getProperty("gzclp.oracleSeed")?.toLong() ?: 1L
        IntStream.range(0, count).parallel().forEach { i -> File(out, i.toString().padStart(5, '0') + ".jsonl").writeBytes(Corpus.log(seed, i).bytes) }
        println("corpus=$count seed=$seed")
    }
}
