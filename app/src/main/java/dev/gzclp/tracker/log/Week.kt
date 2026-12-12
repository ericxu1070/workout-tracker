package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Tier
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

/** The Monday that starts [day]'s week. */
fun mondayOf(day: LocalDate): LocalDate = day.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

/** One activity's cardio in a week; [distanceM] is null when no session gave one. */
data class ActivityTotal(val activity: String, val name: String, val sessions: Int, val sec: Long, val distanceM: Int?)

/**
 * A lift done this week, its latest best against the latest earlier best of the same slot; [prev] is null when the slot has none.
 * [first] is whether the exercise was never done before, at any tier or stage.
 */
data class LiftChange(val exercise: String, val tier: Tier, val stage: String, val now: SessionBest, val prev: SessionBest?, val first: Boolean)

data class WeekSummary(
    val monday: LocalDate,
    val gymSec: Long, val prevGymSec: Long, val workouts: Int,
    val cardioSec: Long, val prevCardioSec: Long, val cardioSessions: Int,
    val stretchSec: Long, val prevStretchSec: Long, val stretches: Int,
    val byActivity: List<ActivityTotal>,
    /** Each day with training, as its day marker shows it. */
    val days: Map<LocalDate, List<Segment>>,
    val lifts: List<LiftChange>,
    val bodyWeight: Double?, val prevBodyWeight: Double?,
)

/** The first day anything was logged: a workout with sets, a cardio session, a stretch, or a weigh-in. */
fun AppState.firstDay(): LocalDate? =
    (bouts().map { it.day } + bodyWeights.values.map { it.at.toLocalDate() }).minOrNull()

/**
 * The Monday to Sunday week from [monday]. Each record counts on its own local date. A lift's slot is
 * (exercise, tier) for GZCLP and (exercise, tier, stage) for the cycle and custom splits, so GZCLP compares with
 * the last time at that tier and a cycle stage with the same week of the last cycle.
 */
fun AppState.week(monday: LocalDate): WeekSummary {
    fun LocalDate.inWeek(m: LocalDate) = this >= m && this < m.plusDays(7)
    val prevMonday = monday.minusDays(7)
    val lifted = records
    fun gym(m: LocalDate) = sessions.filter { it.startedAt.toLocalDate().inWeek(m) }
    fun runs(m: LocalDate) = cardio.values.filter { it.startedAt.toLocalDate().inWeek(m) }.sortedBy { it.startedAt }
    val gym = gym(monday)
    val runs = runs(monday)
    val bouts = bouts()
    fun stretched(m: LocalDate) = bouts.filter { it.kind == Kind.STRETCH && it.day.inWeek(m) }
    val stretched = stretched(monday)
    val daily = dailyBodyWeight()
    fun mean(m: LocalDate) = daily.subMap(m, true, m.plusDays(6), true).values.takeIf { it.isNotEmpty() }?.average()

    fun slot(s: SetLogged) = Triple(s.exercise, s.tier, if (Tier.of(s.tier)?.cyclic == true) s.stage else "")
    val lifts = lifted.filter { it.startedAt.toLocalDate().inWeek(monday) }.flatMap { s -> s.sets.map(::slot) }.distinct().mapNotNull { key ->
        val history = lifted.mapNotNull { s ->
            val sets = s.sets.filter { slot(it) == key }
            (if (key.first in Catalog.hold) holdBest(s.startedAt, sets) else best(s.startedAt, sets, exerciseMeta, daily.inEffect(s.startedAt.toLocalDate())))?.let { s to it }
        }
        val i = history.indexOfLast { it.first.startedAt.toLocalDate().inWeek(monday) }.takeIf { it >= 0 } ?: return@mapNotNull null
        val (session, now) = history[i]
        val stage = session.sets.first { slot(it) == key }.stage
        val prev = history.getOrNull(i - 1)?.second
        val first = prev == null && lifted.none { s -> s.startedAt.isBefore(session.startedAt) && s.sets.any { it.exercise == key.first } }
        LiftChange(key.first, Tier.of(key.second) ?: return@mapNotNull null, stage, now, prev, first)
    }

    return WeekSummary(
        monday,
        gym.sumOf { it.durationSec }, gym(prevMonday).sumOf { it.durationSec }, gym.size,
        runs.sumOf { it.durationSec }, runs(prevMonday).sumOf { it.durationSec }, runs.size,
        stretched.sumOf { it.sec }, stretched(prevMonday).sumOf { it.sec }, stretched.size,
        runs.groupBy { it.activity }.map { (id, cs) ->
            ActivityTotal(id, cs.last().name, cs.size, cs.sumOf { it.durationSec }, cs.mapNotNull { it.distanceM }.takeIf { it.isNotEmpty() }?.sum())
        }.sortedByDescending { it.sec },
        dayMix(bouts.filter { it.day.inWeek(monday) }),
        lifts,
        mean(monday), mean(prevMonday),
    )
}
