package dev.gzclp.tracker.ui

import dev.gzclp.tracker.account.FriendLift
import dev.gzclp.tracker.account.LiftRow
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.time.DayOfWeek
import java.time.OffsetDateTime
import java.time.ZoneOffset

/** Social's words and numbers, from [SocialDemo] and small cases: consent, codes, names, who leads and by how much, the trend. */
class SocialLogicTest {
    private val readme = File("../supabase/README.md").takeIf { it.exists() } ?: File("supabase/README.md")

    @Test fun theConsentSentencesAreTheReadmesWithTheNameIsolated() {
        val quoted = readme.readLines().single { it.startsWith("> Ben will see") }.removePrefix("> ")
        assertEquals("⁨Ben⁩" + quoted.removePrefix("Ben"), acceptConsent("Ben"))
        assertEquals("The person with this code" + quoted.removePrefix("Ben"), SEND_CONSENT)
        // A right-to-left name stays inside its isolate, so the sentence after it keeps its order.
        val rtl = "בן ‮"
        assertTrue(acceptConsent(rtl).startsWith("⁨$rtl⁩ will see"))
    }

    @Test fun aFriendCodeIsReadAsTheServerReadsIt() {
        assertEquals("7K3M9QAZ", friendCode("7k3m-9qaz"))
        assertEquals("7K3M9QAZ", friendCode(" 7K3M 9QAZ "))
        assertEquals("70110000", friendCode("7OIL oooo"))
        assertNull(friendCode("7K3M9QA"))
        assertNull(friendCode("7K3M9QAZ1"))
        // U is not in the alphabet; nothing reads as it.
        assertNull(friendCode("7K3M9QAU"))
        assertEquals("7K3M-9QAZ", showCode("7K3M9QAZ"))
    }

    @Test fun aDisplayNameIsWhatTheServerTakes() {
        assertEquals("Sam", displayName("  Sam  "))
        assertNull(displayName("   "))
        assertNull(displayName("x".repeat(41)))
        assertEquals("x".repeat(40), displayName("x".repeat(40)))
        // Forty characters outside the basic plane are forty, not eighty.
        assertEquals("🏋".repeat(40), displayName("🏋".repeat(40)))
        assertEquals("Sam", displayName("Sam\u0007"))
    }

    @Test fun samLeadsBenThreeToTwoAndTheOverheadPressIsClosest() {
        val list = matchups(SocialDemo.mine, SocialDemo.ben)
        assertEquals(listOf("squat", "bench", "deadlift", "row", "ohp"), list.map { it.exercise })
        assertEquals(listOf(22, -16, -33, 17, 6), list.map { it.margin })
        assertEquals("3–2", score(list))
        assertEquals("You lead ⁨Ben⁩.", leadSentence(list, "Ben"))
        assertEquals("Closest: Overhead press, you lead by 6 lb", closest(list))
        // Front squat is Ben's alone, so it pairs with nothing.
        assertTrue(list.none { it.exercise == "front_squat" })
    }

    @Test fun leadSentenceCoversBehindAndEven() {
        val behind = listOf(Matchup("squat", "Squat", 100, 120))
        assertEquals("⁨Ben⁩ leads you.", leadSentence(behind, "Ben"))
        assertEquals("Closest: Squat, you trail by 20 lb", closest(behind))
        // A tied lift is the closest of all, unless every lift is tied.
        assertEquals("Closest: Bench press, you are even", closest(behind + Matchup("bench", "Bench press", 90, 90)))
        val even = listOf(Matchup("squat", "Squat", 100, 100))
        assertEquals("You and ⁨Ben⁩ are even.", leadSentence(even, "Ben"))
        assertEquals("0–0", score(even))
        assertNull(closest(even))
    }

    @Test fun theSplitBarsShareGivesEachSideAMarkAndLessHelpLeads() {
        assertEquals(0.5f, Matchup("x", "X", 100, 100).share, 0f)
        assertEquals(0.6f, Matchup("x", "X", 150, 100).share, 1e-6f)
        // Assisted: 25 lb of help beats 40, so the user (−25) holds the larger part.
        assertEquals(40f / 65f, Matchup("x", "X", -25, -40).share, 1e-6f)
        assertTrue(Matchup("x", "X", -25, -40).margin > 0)
        assertEquals(0.96f, Matchup("x", "X", 100, -10).share, 0f)
        assertEquals(0.04f, Matchup("x", "X", 0, 9000).share, 0f)
        assertEquals(0.04f, Matchup("x", "X", 303, 9000).share, 0f)
    }

    @Test fun numbersUseTheMinusSignAndGrouping() {
        assertEquals("−8,697", num(303 - 9000))
        assertEquals("10,000", num(10_000))
        assertEquals("0", num(0))
    }

    @Test fun sessionsGroupByPersonAndSessionNewestFirst() {
        val s = sessions(SocialDemo.feed)
        assertEquals(SocialDemo.feed.map { it.user to it.session }.toSet().size, s.size)
        assertTrue(s.zipWithNext().all { (a, b) -> !a.startedAt.isBefore(b.startedAt) })
        val ben = s.first { it.user == SocialDemo.BEN }.lifts
        assertEquals(listOf("squat", "bench", "deadlift"), ben.take(3).map { it.exercise })
        assertEquals(ben.drop(3).map { it.name }.sortedBy { it.lowercase() }, ben.drop(3).map { it.name })
    }

    @Test fun aStartTimeNamesTheYearOnlyWhenItIsNotThisOne() {
        val t = OffsetDateTime.of(2026, 11, 24, 7, 10, 0, 0, ZoneOffset.ofHours(-8))
        assertEquals("Tue, Nov 24, 7:10 AM", started(t, SocialDemo.today))
        assertEquals("Nov 24, 2025, 7:10 AM", started(t.minusYears(1), SocialDemo.today))
    }

    @Test fun theTrendIsEachWeeksBestOnItsMondayAndAtMostFiftyTwoWeeks() {
        val (a, b) = trend("squat", SocialDemo.mine, SocialDemo.ben, SocialDemo.zone)
        assertEquals(16, a.size)
        assertEquals(16, b.size)
        assertTrue((a + b).all { it.t.dayOfWeek == DayOfWeek.MONDAY && it.t.hour == 0 })
        assertEquals(303f, a.last().v, 0f)
        assertEquals(281f, b.last().v, 0f)
        // Ten thousand rows, one a day for 27 years, still draw 52 weeks.
        val start = OffsetDateTime.of(2000, 1, 3, 12, 0, 0, 0, ZoneOffset.UTC)
        val many = (0 until 10_000).map { FriendLift("x", "s$it", "squat", "Squat", start.plusDays(it.toLong()), 3600, 100 + it % 50, 3, 5, 110 + it % 50) }
        val mine = listOf(LiftRow("m", "squat", "Squat", start.plusDays(9_999), 3600, 100, 3, 3, 110))
        val t0 = System.nanoTime()
        val (c, d) = trend("squat", mine, many, SocialDemo.zone)
        val list = matchups(mine, many)
        val ms = (System.nanoTime() - t0) / 1_000_000
        assertEquals(1, c.size)
        assertEquals(TREND_WEEKS, d.size)
        assertEquals(159, list.single().theirs)
        assertTrue("took $ms ms", ms < 500)
    }

    @Test fun sharingLineNamesWhyFriendsMayBeBehind() {
        assertNull(sharingLine(SocialDemo.account))
        assertEquals(
            "Friends see none of your workouts since you deleted your backup. Back up now in Settings shares them again.",
            sharingLine(SocialDemo.account.copy(backup = BackupState.Off)),
        )
        assertEquals("You share the most lifts the server keeps (10,000), so new workouts are not shared.", sharingLine(SocialDemo.account.copy(liftsFull = true)))
    }
}
