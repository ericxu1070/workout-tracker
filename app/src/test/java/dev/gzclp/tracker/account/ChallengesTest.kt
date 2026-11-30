package dev.gzclp.tracker.account

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/** A `my_challenges` row as the server sends it, its times worked out from [startsOn] in [zone] as the server does. */
internal fun challengeRow(
    id: String, state: String, startsOn: LocalDate, weeks: Int = 2, kind: String = "days", members: Int = 2, starter: String = "Ben",
    mine: Boolean = false, zone: String = "America/Los_Angeles", exercise: String? = null, name: String? = null,
): JsonObject = buildJsonObject {
    val z = ZoneId.of(zone)
    put("id", id)
    put("starter_name", starter)
    put("started_by_me", mine)
    put("kind", kind)
    put("exercise", exercise)
    put("name", name)
    put("starts_on", startsOn.toString())
    put("weeks", weeks)
    put("time_zone", zone)
    put("starts_at", startsOn.atStartOfDay(z).toOffsetDateTime().toString())
    put("joins_close", startsOn.plusDays(1).atStartOfDay(z).toOffsetDateTime().toString())
    put("ends_at", startsOn.plusDays(7L * weeks).atStartOfDay(z).toOffsetDateTime().toString())
    put("members", members)
    put("state", state)
}

internal fun rows(vararg o: JsonObject) = buildJsonArray { o.forEach { add(it) } }.toString()

internal fun standingRow(name: String, score: Number?, place: Int?, me: Boolean = false) = buildJsonObject {
    put("display_name", name)
    put("score", score)
    put("place", place)
    put("me", me)
}

/** How the app reads what the server sends about challenges, and what it sends back: every row checked as another phone's input. */
class ChallengesTest {
    private val id = "6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b"
    private val la = ZoneId.of("America/Los_Angeles")
    private val dec1 = LocalDate.of(2026, 12, 1)

    private fun JsonObject.with(k: String, v: Any?) = JsonObject(this + (k to when (v) {
        null -> kotlinx.serialization.json.JsonNull
        is Number -> JsonPrimitive(v)
        is Boolean -> JsonPrimitive(v)
        else -> JsonPrimitive(v.toString())
    }))

    private fun JsonObject.without(k: String) = JsonObject(this - k)

    @Test fun aDaysRowReadsWhole() {
        val c = Challenges.challenge(challengeRow(id, "running", dec1, weeks = 2, members = 3))!!
        assertEquals(Challenge(
            id, "Ben", false, ChallengeKind.Days, null, null, dec1, 2, la,
            dec1.atStartOfDay(la).toInstant(), dec1.plusDays(1).atStartOfDay(la).toInstant(), dec1.plusDays(14).atStartOfDay(la).toInstant(), 3,
            ChallengeState.Running,
        ), c)
        assertEquals(LocalDate.of(2026, 12, 14), c.lastDay)
    }

    @Test fun aStrengthRowKeepsItsLift() {
        val c = Challenges.challenge(challengeRow(id, "invited", dec1, kind = "strength", exercise = "squat", name = "Squat"))!!
        assertEquals(listOf("squat", "Squat", ChallengeState.Invited), listOf(c.exercise, c.name, c.state))
        assertEquals(ChallengeState.CalledOff, Challenges.challenge(challengeRow(id, "called_off", dec1))!!.state)
    }

    /** Each way a row can be wrong leaves it out rather than failing the list. */
    @Test fun aRowThatIsWrongInAnyWayIsLeftOut() {
        val good = challengeRow(id, "running", dec1)
        val strength = challengeRow(id, "running", dec1, kind = "strength", exercise = "squat", name = "Squat")
        val bad = listOf(
            good.with("id", "not-a-uuid"),
            good.with("kind", "pushups"),
            good.with("state", "paused"),
            good.with("weeks", 3),
            good.with("weeks", "2"),
            good.with("members", 21),
            good.with("members", -1),
            good.with("started_by_me", "yes"),
            good.with("starter_name", ""),
            good.with("starter_name", "Ben\u0007"),
            good.with("starter_name", "B".repeat(65)),
            good.with("starts_on", "tomorrow"),
            good.with("ends_at", good["starts_at"].toString().trim('"')),
            good.without("joins_close"),
            good.without("time_zone"),
            strength.with("exercise", null),
            strength.with("name", " "),
        )
        bad.forEach { assertNull(it.toString(), Challenges.challenge(it)) }
        // At the limits it still reads.
        assertEquals(20, Challenges.challenge(good.with("members", 20))!!.members)
        assertEquals("B".repeat(64), Challenges.challenge(good.with("starter_name", "B".repeat(64)))!!.starter)
    }

    /** A zone this phone's time zone data lacks reads as the offset its start date began at. */
    @Test fun anUnknownZoneFallsBackToItsOffsetAtTheStart() {
        val c = Challenges.challenge(challengeRow(id, "running", dec1).with("time_zone", "America/Nowhere"))!!
        assertEquals(ZoneOffset.ofHours(-8), c.zone)
    }

    @Test fun boardRows() {
        assertEquals(Standing("Ada", 3.0, 1, true), Challenges.standing(standingRow("Ada", 3, 1, true)))
        assertEquals(Standing("Ben", -2.5, 2, false), Challenges.standing(standingRow("Ben", -2.5, 2)))
        assertEquals(Standing("Cal", null, null, false), Challenges.standing(standingRow("Cal", null, null)))
        listOf(
            standingRow("Ada", 3, null),
            standingRow("Ada", null, 1),
            standingRow("Ada", 3, 21),
            standingRow("Ada", 3, 0),
            standingRow("Ada", 2_000_000, 1),
            standingRow("", 3, 1),
            standingRow("Ada", 3, 1).let { JsonObject(it + ("score" to JsonPrimitive("3"))) },
            standingRow("Ada", 3, 1).let { JsonObject(it - "me") },
        ).forEach { assertNull(it.toString(), Challenges.standing(it)) }
    }

    /** The zone sent with a start: a city as it is, a fixed offset as the `Etc/GMT` zone the server knows, its sign the other way. */
    @Test fun theZoneSentWithAStart() {
        assertEquals("America/Los_Angeles", Challenges.wire(la))
        assertEquals("UTC", Challenges.wire(ZoneOffset.UTC))
        assertEquals("UTC", Challenges.wire(ZoneId.of("GMT")))
        assertEquals("Etc/GMT-3", Challenges.wire(ZoneId.of("GMT+03:00")))
        assertEquals("Etc/GMT+5", Challenges.wire(ZoneOffset.ofHours(-5)))
        assertEquals("Etc/GMT-14", Challenges.wire(ZoneOffset.ofHours(14)))
        assertEquals("Etc/GMT+12", Challenges.wire(ZoneOffset.ofHours(-12)))
        // No Etc/GMT zone has half hours: sent as it is, and the server refuses it with bad_time_zone.
        assertEquals("+05:30", Challenges.wire(ZoneOffset.ofHoursMinutes(5, 30)))
    }

    /** News for the tab's dot: an invite, a start once it has come, an end; an upcoming challenge is none. */
    @Test fun whatCountsAsNews() {
        val now = dec1.atStartOfDay(la).toInstant().plusSeconds(60)
        fun c(state: String, on: LocalDate = dec1) = Challenges.challenge(challengeRow(id, state, on))!!
        assertEquals(setOf("invited $id"), ChallengesModel.news(listOf(c("invited")), now))
        assertEquals(setOf("started $id"), ChallengesModel.news(listOf(c("running")), now))
        assertEquals(emptySet<String>(), ChallengesModel.news(listOf(c("running")), Instant.parse("2026-12-01T07:59:00Z")))
        assertEquals(setOf("over $id"), ChallengesModel.news(listOf(c("ended")), now))
        assertEquals(setOf("over $id"), ChallengesModel.news(listOf(c("called_off")), now))
        assertEquals(emptySet<String>(), ChallengesModel.news(listOf(c("upcoming", dec1.plusDays(3))), now))
    }
}
