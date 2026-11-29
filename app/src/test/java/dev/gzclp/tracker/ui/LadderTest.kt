package dev.gzclp.tracker.ui

import org.junit.Assert.assertTrue
import org.junit.Test

class LadderTest {
    private fun Ladder.sizes() = listOf(pieces, colors, shapes, durationMs, bursts.size, rings, flashes, (numberScale * 100).toInt())

    /** Each milestone is bigger than the one before in some way and smaller in none, as far as anyone will get. */
    @Test fun everyStepIsBiggerThanTheLast() {
        for (k in 1..12) {
            val a = Ladder.milestone(k - 1).sizes()
            val b = Ladder.milestone(k).sizes()
            assertTrue("step $k shrinks: $a to $b", a.zip(b).all { (x, y) -> y >= x })
            assertTrue("step $k grows nothing: $a to $b", a.zip(b).any { (x, y) -> y > x })
        }
    }

    @Test fun the112DayOneIsTheBiggestYetAndARecordIsSmall() {
        val big = Ladder.milestone(4)
        assertTrue(big.pieces > 4 * Ladder.record.pieces && big.durationMs > 4 * Ladder.record.durationMs)
        assertTrue(Ladder.milestone(0).pieces > Ladder.record.pieces)
    }
}
