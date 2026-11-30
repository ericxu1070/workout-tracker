package dev.gzclp.tracker.ui

import dev.gzclp.tracker.account.Challenge
import dev.gzclp.tracker.account.ChallengeKind
import dev.gzclp.tracker.account.ChallengeState
import dev.gzclp.tracker.account.LiftRow
import dev.gzclp.tracker.account.Standing
import dev.gzclp.tracker.log.epley
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime

/**
 * Sam's challenges on Monday, Nov 30 at 8 PM, written once on top of [SocialDemo]: every board, count and date in the challenge
 * shots and tests comes from here. Sam lifted today too, so the days-lifted strip has today marked.
 */
object ChallengesDemo {
    val zone = SocialDemo.zone
    val today: LocalDate = SocialDemo.today
    val now: Instant = today.atTime(LocalTime.of(20, 0)).atZone(zone).toInstant()

    const val INVITE = "a1a1a1a1-0000-4000-8000-000000000001"
    const val DAYS = "b2b2b2b2-0000-4000-8000-000000000002"
    const val BENCH = "c3c3c3c3-0000-4000-8000-000000000003"
    const val SOON = "d4d4d4d4-0000-4000-8000-000000000004"
    const val DEADLIFT = "e5e5e5e5-0000-4000-8000-000000000005"
    const val OFF = "f6f6f6f6-0000-4000-8000-000000000006"

    /** Sam's log: [SocialDemo.mine] and tonight's session. */
    val mine: List<LiftRow> = SocialDemo.mine + today.atTime(LocalTime.of(18, 40)).atZone(zone).toOffsetDateTime().let { at ->
        listOf(LiftRow("s$today", "squat", "Squat", at, 52 * 60L, 280, 3, 3, epley(280, 3)))
    }

    fun challenge(
        id: String, starter: String, kind: ChallengeKind, startsOn: LocalDate, weeks: Int, members: Int, state: ChallengeState,
        lift: Pair<String, String>? = null, z: java.time.ZoneId = zone,
    ) = Challenge(
        id, starter, starter == "Sam", kind, lift?.first, lift?.second, startsOn, weeks, z,
        startsOn.atStartOfDay(z).toInstant(), startsOn.plusDays(1).atStartOfDay(z).toInstant(), startsOn.plusDays(7L * weeks).atStartOfDay(z).toInstant(),
        members, state,
    )

    val invite = challenge(INVITE, "Ada", ChallengeKind.Strength, today.plusDays(1), 2, 2, ChallengeState.Invited, "squat" to "Squat")
    val days = challenge(DAYS, "Ben", ChallengeKind.Days, LocalDate.of(2026, 11, 23), 2, 3, ChallengeState.Running)
    val bench = challenge(BENCH, "Sam", ChallengeKind.Strength, LocalDate.of(2026, 11, 16), 4, 3, ChallengeState.Running, "bench" to "Bench press")
    val soon = challenge(SOON, "Sam", ChallengeKind.Days, today.plusDays(3), 1, 2, ChallengeState.Upcoming)
    val deadlift = challenge(DEADLIFT, "Ben", ChallengeKind.Strength, LocalDate.of(2026, 11, 2), 1, 2, ChallengeState.Ended, "deadlift" to "Deadlift")
    val off = challenge(OFF, "Aleksandra Wiśniewska-Kowalczyk", ChallengeKind.Days, LocalDate.of(2026, 11, 25), 1, 1, ChallengeState.CalledOff)

    val list = listOf(days, invite, bench, soon, deadlift, off)

    /** Sam's days in [days] from [mine]: Nov 23, 25, 27 and today. */
    private val samDays = liftedDays(days, mine, today).size.toDouble()

    val boards: Map<String, List<Standing>> = mapOf(
        DAYS to listOf(Standing("Ben", samDays + 1, 1, false), Standing("Sam", samDays, 2, true), Standing("Aleksandra Wiśniewska-Kowalczyk", samDays, 2, false)),
        BENCH to listOf(Standing("Sam", 5.4, 1, true), Standing("Ben", 2.6, 2, false), Standing("Ada", null, null, false)),
        SOON to listOf(Standing("Sam", 0.0, 1, true), Standing("Ben", 0.0, 1, false)),
        DEADLIFT to listOf(Standing("Sam", 3.1, 1, true), Standing("Ben", -1.4, 2, false)),
        OFF to emptyList(),
    )

    /** [DAYS]'s board while tonight's session has not reached the server: Sam a day short, now third. */
    val notSent = boards.getValue(DAYS).let { (ben, sam, ola) -> listOf(ben, ola, sam.copy(score = sam.score!! - 1, place = 3)) }

    val ui = ChallengesUi(list = list)

    fun page(id: String) = ui.copy(boardId = id, board = boards[id])

    /** Twenty in a four-week days challenge, long names, a tie for first and the most days there can be. */
    val crowd: Pair<Challenge, List<Standing>> = challenge(DAYS, "Sam", ChallengeKind.Days, LocalDate.of(2026, 11, 9), 4, 20, ChallengeState.Running).let { c ->
        val names = listOf("Christopher Alexander Montgomery III Jr", "Aleksandra Wiśniewska-Kowalczyk", "Ben", "Ada", "Ola", "Jo", "Rae", "Zoe", "Kim", "Lee",
            "Max", "Noor", "Ivy", "Teo", "Uma", "Vic", "Wes", "Yan", "Xi")
        val sam = liftedDays(c, mine, today).size.toDouble()
        val scores = listOf(22.0, 22.0, 19.0, 17.0, 15.0, 14.0, 12.0, 12.0, 11.0, 10.0, 9.0, 8.0, 7.0, 6.0, 5.0, 4.0, 3.0, 2.0, 0.0)
        val all = (names.zip(scores).map { (n, s) -> Standing(n, s, 0, false) } + Standing("Sam", sam, 0, true)).sortedByDescending { it.score }
        c to all.map { s -> s.copy(place = 1 + all.count { it.score!! > s.score!! }) }
    }
}
