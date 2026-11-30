package dev.gzclp.tracker.ui

import dev.gzclp.tracker.account.Circle
import dev.gzclp.tracker.account.FriendLift
import dev.gzclp.tracker.account.LiftRow
import dev.gzclp.tracker.account.Person
import dev.gzclp.tracker.log.epley
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZoneOffset

/**
 * Sam's Social, written once: every count, score and label in the Social shots and tests is computed from it. Sam trains Monday,
 * Wednesday and Friday evenings; Ben, Tuesday and Saturday mornings, and his rows come from the server in UTC.
 */
object SocialDemo {
    val zone: ZoneId = ZoneId.of("America/Los_Angeles")
    val today: LocalDate = LocalDate.of(2026, 11, 30)
    const val BEN = "0b5e2c1a-7d34-4f0e-9a61-3c2b8d4e5f01"
    const val ADA = "5a1d3e9b-2c47-4b8a-8f10-6e7d9c0b1a22"
    const val OLA = "9c7e1f2a-4b6d-4e8f-a0b1-2c3d4e5f6a73"
    const val JO = "1f2e3d4c-5b6a-4789-8a9b-0c1d2e3f4a54"
    const val CHRIS = "7e6d5c4b-3a29-4180-9f8e-7d6c5b4a3f95"
    const val PENDING = "2d4f6a8c-0e1b-4c3d-8e5f-7a9b1c3d5e26"
    const val PENDING_ELSEWHERE = "3e5a7c9e-1f2a-4d4e-9f6a-8b0c2d4e6f37"

    /** One lift's last top set for each person, the reps each works at, and whether Ben does it. */
    private data class Plan(val id: String, val name: String, val mine: Int?, val theirs: Int?, val reps: Int)

    private val plans = listOf(
        Plan("squat", "Squat", 275, 255, 3),
        Plan("bench", "Bench press", 195, 210, 3),
        Plan("deadlift", "Deadlift", 335, 365, 3),
        Plan("ohp", "Overhead press", 120, 115, 5),
        Plan("row", "Barbell row", 175, 160, 5),
        Plan("front_squat", "Front squat", null, 205, 3),
    )

    /** The top weight [back] weeks before the last, losing 5 lb every two weeks back, with a missed week now and then. */
    private fun top(last: Int, back: Int) = last - 5 * ((back + 1) / 2) - if (back > 0 && back % 5 == 0) 5 else 0

    private const val WEEKS = 16

    val mine: List<LiftRow> = (0 until WEEKS).flatMap { back ->
        listOf(DayOfWeek.MONDAY, DayOfWeek.WEDNESDAY, DayOfWeek.FRIDAY).mapNotNull { day ->
            val date = today.minusWeeks(back.toLong() + 1).with(day)
            val at = date.atTime(LocalTime.of(18, 40)).atZone(zone).toOffsetDateTime()
            plans.filter { it.mine != null }.map { pl ->
                val w = top(pl.mine!!, back)
                LiftRow("s${date}", pl.id, pl.name, at, 55 * 60L + (back % 3) * 240, w, pl.reps, 3 + back % 2, epley(w, pl.reps))
            }
        }.flatten()
    }

    /** Ben's rows as [dev.gzclp.tracker.account.SocialModel] keeps them: read in UTC, shown in the phone's zone. */
    val ben: List<FriendLift> = (0 until WEEKS).flatMap { back ->
        listOf(DayOfWeek.TUESDAY, DayOfWeek.SATURDAY).flatMap { day ->
            val date = today.minusWeeks(back.toLong() + 1).with(day)
            val utc = date.atTime(LocalTime.of(7, 10)).atZone(zone).withZoneSameInstant(ZoneOffset.UTC).toOffsetDateTime()
            plans.filter { it.theirs != null }.map { pl ->
                val w = top(pl.theirs!!, back)
                FriendLift(BEN, "b$date", pl.id, pl.name, utc, 48 * 60L + (back % 4) * 7 * 60, w, pl.reps, 5, epley(w, pl.reps))
            }
        }
    }.map { it.copy(startedAt = it.startedAt.atZoneSameInstant(zone).toOffsetDateTime()) }

    /** Ada's two sessions this month. */
    val ada: List<FriendLift> = listOf(3L, 10L).flatMap { daysAgo ->
        val at = today.minusDays(daysAgo).atTime(LocalTime.of(12, 5)).atZone(zone).toOffsetDateTime()
        listOf(
            FriendLift(ADA, "a$daysAgo", "squat", "Squat", at, 41 * 60L, 135, 5, 3, epley(135, 5)),
            FriendLift(ADA, "a$daysAgo", "pullup", "Pull-up", at, 41 * 60L, 0, 8, 3, epley(0, 8)),
        )
    }

    val feed: List<FriendLift> = (ben + ada).filter { !it.startedAt.toLocalDate().isBefore(today.minusDays(30)) }.sortedByDescending { it.startedAt }

    val circle = Circle(
        "Sam", "7K3M9QAZ",
        listOf(Person(ADA, "Ada"), Person(BEN, "Ben"), Person(OLA, "Aleksandra Wiśniewska-Kowalczyk")),
        listOf(Person(JO, "Jo"), Person(CHRIS, "Christopher Alexander Montgomery III")),
        listOf(PENDING, PENDING_ELSEWHERE),
    )

    val ui = SocialUi(circle = circle, feed = feed, sentTo = mapOf(PENDING to "R4TW8XQ2"))

    val account = AccountUi(signedIn = true, email = "sam.lifter@gmail.com", name = "Sam Lifter", lastBackup = "Mon, Nov 30, 6:56 PM")

    /** A friend who sends what the server lets through: a 9,000 lb squat, an assisted lift below zero, a long name everywhere. */
    const val WORST_NAME = "Christopher Alexander Montgomery III Jr"
    val worstMine: List<LiftRow> = mine + listOf(
        LiftRow("w1", "assisted_pullup", "Assisted pull-up", OffsetDateTime.of(2026, 11, 27, 18, 40, 0, 0, ZoneOffset.ofHours(-8)), 3300, -40, 8, 3, epley(-40, 8)),
        LiftRow("w1", "my_lift", "Single-arm landmine press from a half-kneeling stance, slow eccentric".take(64), OffsetDateTime.of(2026, 11, 27, 18, 40, 0, 0, ZoneOffset.ofHours(-8)), 3300, 65, 8, 3, epley(65, 8)),
    )
    val worst: List<FriendLift> = ben.map { if (it.exercise == "squat" && it.session == ben.last().session) it.copy(topWeight = 9000, topReps = 1, e1rm = 9000) else it } + listOf(
        FriendLift(BEN, ben.last().session, "assisted_pullup", "Assisted pull-up", ben.last().startedAt, 3300, -25, 10, 3, epley(-25, 10)),
        FriendLift(BEN, ben.last().session, "my_lift", "Z".repeat(64), ben.last().startedAt, 3300, 70, 8, 3, epley(70, 8)),
    )
}
