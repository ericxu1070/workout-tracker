package dev.gzclp.tracker.log

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.OffsetDateTime

/** The exercise chart's series: each session's best of the two weeks up to it, and of at least its last two sessions. */
class RecentBestsTest {
    private val t0 = OffsetDateTime.parse("2026-06-01T18:00:00-07:00")
    private fun at(day: Long, e1rm: Int, top: Int = e1rm * 3 / 4) = SessionBest(t0.plusDays(day), top, 3, e1rm)
    private fun drops(s: List<SessionBest>) = s.zipWithNext().filter { (a, b) -> b.e1rm < a.e1rm || b.topWeight < a.topWeight }

    /** GZCLP on Monday, Wednesday and Friday: each lift's T1 and T2 days alternate, each nine or ten days apart, the T2 far lighter. */
    @Test fun alternatingTiersDoNotSwing() {
        val log = (0 until 24).map { i -> if (i % 2 == 0) at(i * 4L + i % 3, 250 + i, 225 + i) else at(i * 4L + i % 3, 200 + i, 170 + i) }
        assertTrue(drops(log).isNotEmpty())
        assertEquals(emptyList<Pair<SessionBest, SessionBest>>(), drops(recentBests(log)))
    }

    /** Twice a week, each lift comes once a week and its T1 every other time, now and then a day late. */
    @Test fun twiceAWeekStaysCalm() {
        val days = listOf(0L, 7, 14, 22, 29, 36, 44, 51)
        val log = days.mapIndexed { i, d -> if (i % 2 == 0) at(d, 250 + i) else at(d, 200 + i) }
        assertEquals(emptyList<Pair<SessionBest, SessionBest>>(), drops(recentBests(log)))
    }

    /** After a break longer than the window, the light day back keeps the heavy day before the break until a heavy day says otherwise. */
    @Test fun aBreakDoesNotDropToTheLightDay() {
        val after = recentBests(listOf(at(0, 230), at(4, 280), at(25, 240), at(29, 265)))
        assertEquals(listOf(230, 280, 280, 265), after.map { it.e1rm })
    }

    @Test fun aRealJumpShowsTheDayItHappens() {
        val after = recentBests(listOf(at(0, 250), at(4, 200), at(9, 280)))
        assertEquals(280, after.last().e1rm)
    }

    /** Weaker for longer than the window, the line comes down with him. */
    @Test fun aRealDropShowsOnceTheWindowPasses() {
        val after = recentBests(listOf(at(0, 300), at(5, 250), at(10, 250), at(15, 250), at(20, 250)))
        assertEquals(listOf(300, 300, 300, 250, 250), after.map { it.e1rm })
    }

    /** The top set stays one set: the heaviest weight in the window with its own reps. */
    @Test fun theTopSetKeepsItsReps() {
        val after = recentBests(listOf(SessionBest(t0, 225, 5, 262), SessionBest(t0.plusDays(4), 180, 10, 240)))
        assertEquals(225 to 5, after.last().topWeight to after.last().topReps)
        assertEquals(240, recentBests(listOf(SessionBest(t0.plusDays(4), 180, 10, 240))).single().e1rm)
    }
}
