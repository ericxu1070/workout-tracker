package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.E1RM_MAX_REPS
import java.time.LocalDate
import java.time.OffsetDateTime
import java.util.TreeMap
import kotlin.math.roundToInt

/**
 * Epley estimated 1-rep max of [load] lifted [reps] times, in whole lb; 0 with no reps or no load. A single is its own weight:
 * it is a 1RM, not an estimate of one. Reps past [E1RM_MAX_REPS] count as that many, since Epley is not trusted further.
 */
fun epley(load: Double, reps: Int): Int = when {
    reps <= 0 || load <= 0.0 -> 0
    reps == 1 -> load.roundToInt()
    else -> (load * (1 + minOf(reps, E1RM_MAX_REPS) / 30.0)).roundToInt()
}

fun epley(weight: Int, reps: Int): Int = epley(weight.toDouble(), reps)

/** [this] set's estimated 1RM: [epley] on its [load]. Null with no load. */
fun SetLogged.estimate(meta: Map<String, ExerciseMeta>, dayBodyWeight: Double?): Int? = load(meta, dayBodyWeight)?.let { epley(it, actualReps) }

/** The load that [epley] says is lifted [reps] times at an estimated 1RM of [e1rm]. */
fun epleyLoad(e1rm: Int, reps: Int): Double = if (reps <= 1) e1rm.toDouble() else e1rm / (1 + minOf(reps, E1RM_MAX_REPS) / 30.0)

/**
 * One session's best for an exercise: the heaviest set and the best estimated 1RM. [topOnly] when a top-sets line is all there is
 * of it. A one-sided top set keeps its [left] and [right] reps; [topReps] is the lower. A [hold]'s is its longest hold, by
 * [holdBest]: [topReps] are seconds and [e1rm] is 0.
 */
data class SessionBest(
    val at: OffsetDateTime, val topWeight: Int, val topReps: Int, val e1rm: Int, val topOnly: Boolean = false, val left: Int? = null, val right: Int? = null,
    val hold: Boolean = false,
) {
    val reps: String get() = repsText(topReps, left, right, hold)
}

/** A session's longest hold of [sets] as a [SessionBest]: its weight and seconds, and no estimate. Null when none was held. */
fun holdBest(at: OffsetDateTime, sets: List<SetLogged>): SessionBest? =
    longestHold(sets)?.let { SessionBest(at, it.weight, it.seconds!!, 0, sets.all { s -> s.sets != null }, it.left, it.right, hold = true) }

/** Reps as a set prints them: "10 L, 8 R" for a one-sided set, else "10"; a [hold]'s are seconds, "40 s". */
fun repsText(reps: Int, left: Int?, right: Int?, hold: Boolean = false): String {
    val s = if (hold) " s" else ""
    return if (left != null && right != null) "$left$s L, $right$s R" else "$reps$s"
}

/** [this] set's reps as printed, by [repsText]. */
val SetLogged.reps: String get() = repsText(count, left, right, seconds != null)

/** What the set's own field took: a hold's seconds, else its reps. */
val SetLogged.count: Int get() = seconds ?: actualReps

/** Whether the set fell short of its target: reps, or a hold's seconds. */
val SetLogged.short: Boolean get() = count < (targetSeconds ?: targetReps)

/** Whether the set was done: reps, or seconds held. */
val SetLogged.done: Boolean get() = count > 0

/**
 * [this] set as every reader takes it. A hold's count moves to [SetLogged.seconds] and its target to [SetLogged.targetSeconds], and
 * its reps read 0, so nothing scores a lift from it. A hold has no reps, so a line on a hold id with no seconds (logged before the
 * move was a hold) held its reps as seconds. The line on disk is never rewritten.
 */
fun SetLogged.asHold(): SetLogged =
    if (seconds != null || exercise !in Catalog.hold) this else copy(seconds = actualReps, targetSeconds = targetReps, actualReps = 0, targetReps = 0)

/** A session's longest hold among [sets], then the heaviest; null when none was held. */
fun longestHold(sets: List<SetLogged>): SetLogged? = sets.filter { (it.seconds ?: 0) > 0 }.maxWithOrNull(compareBy({ it.seconds }, { it.weight }))

/** Whether holding [weight] lb for [seconds] is a record over the [earlier] holds: none held as much for as long. A first hold is none. */
fun holdRecord(earlier: List<SetLogged>, weight: Int, seconds: Int): Boolean {
    val held = earlier.filter { (it.seconds ?: 0) > 0 }
    return seconds > 0 && held.isNotEmpty() && held.none { it.weight >= weight && it.seconds!! >= seconds }
}

/**
 * The heaviest set by [load] (then most reps) and best estimated 1RM over [sets] with reps, done on a day when [dayBodyWeight]
 * was in effect; null when none has reps and a load.
 */
fun best(at: OffsetDateTime, sets: List<SetLogged>, meta: Map<String, ExerciseMeta>, dayBodyWeight: Double?): SessionBest? {
    val done = sets.filter { it.actualReps > 0 }.mapNotNull { s -> s.load(meta, dayBodyWeight)?.let { s to it } }
    val (top, load) = done.maxWithOrNull(compareBy({ it.second }, { it.first.actualReps })) ?: return null
    return SessionBest(at, load.roundToInt(), top.actualReps, done.maxOf { (s, l) -> epley(l, s.actualReps) }, done.all { it.first.sets != null }, top.left, top.right)
}

/** How far back each point of a lift's chart looks for his best: two weeks, and never fewer than his last two workouts of it. */
const val RECENT_DAYS = 14L

/**
 * [bests] with each session's estimate and top set raised to the best of the [RECENT_DAYS] up to it, and of at least its last two
 * sessions: a program that alternates heavy and light days of a lift (GZCLP's T1 and T2) reads as his strength, not the day's tier.
 * A new best shows the day he lifts it; a drop shows once the window has passed it.
 */
fun recentBests(bests: List<SessionBest>): List<SessionBest> = bests.mapIndexed { i, b ->
    val window = recentWindow(bests, i)
    val top = window.maxWith(compareBy({ it.topWeight }, { it.topReps }))
    b.copy(e1rm = window.maxOf { it.e1rm }, topWeight = top.topWeight, topReps = top.topReps)
}

/** The sessions [recentBests] looks back over from session [i]: the [RECENT_DAYS] up to it, and at least its last two. */
private fun recentWindow(bests: List<SessionBest>, i: Int): List<SessionBest> {
    val from = bests[i].at.minusDays(RECENT_DAYS)
    return bests.subList(0, i + 1).filterIndexed { k, it -> k >= i - 1 || !it.at.isBefore(from) }
}

/** A set as a lift's row names it: [lb] lifted [reps] times in the session at [at], [left] and [right] for a one-sided set. */
data class NamedSet(val at: OffsetDateTime, val lb: Int, val reps: Int, val left: Int? = null, val right: Int? = null) {
    val text: String get() = repsText(reps, left, right)
}

/**
 * The set behind [ExerciseLog]'s latest estimated 1RM, the last of [recentBests]: the one of its window whose estimate is that
 * number, the latest on a tie, from any session that started at its time. Null with no set that has a load.
 */
fun ExerciseLog.recentBestSet(): NamedSet? {
    if (bests.isEmpty()) return null
    val e1rm = recentBests(bests).last().e1rm
    val best = recentWindow(bests, bests.size - 1).lastOrNull { it.e1rm == e1rm } ?: return null
    val sets = sessions.filter { it.first.startedAt == best.at }.flatMap { it.second }
    val bw = daily.inEffect(best.at.toLocalDate())
    val (set, load) = sets.filter { it.actualReps > 0 }.mapNotNull { s -> s.load(meta, bw)?.let { s to it } }
        .filter { (s, l) -> epley(l, s.actualReps) == best.e1rm }.maxWithOrNull(compareBy({ it.second }, { it.first.actualReps })) ?: return null
    return NamedSet(best.at, load.roundToInt(), set.actualReps, set.left, set.right)
}

/** Every logged set of one exercise, by session, oldest first, with the [meta] and [daily] body weights its loads need. */
data class ExerciseLog(
    val id: String, val sessions: List<Pair<SessionRecord, List<SetLogged>>>, val meta: Map<String, ExerciseMeta>, val daily: TreeMap<LocalDate, Double>,
) {
    val bests: List<SessionBest> = sessions.mapNotNull { (s, sets) -> best(s.startedAt, sets, meta, daily.inEffect(s.startedAt.toLocalDate())) }
    val last: Pair<SessionRecord, List<SetLogged>> get() = sessions.last()
}

/** Every exercise ever logged, most recently done first. */
/** Each workout's longest hold of this exercise, by [holdBest], oldest first. */
fun ExerciseLog.holds(): List<SessionBest> = sessions.mapNotNull { (s, sets) -> holdBest(s.startedAt, sets) }

fun AppState.exerciseLogs(): List<ExerciseLog> {
    val daily = dailyBodyWeight()
    val all = records
    return all.flatMap { s -> s.sets.map { it.exercise } }.distinct()
        .map { id -> ExerciseLog(id, all.mapNotNull { s -> s.sets.filter { it.exercise == id }.takeIf { it.isNotEmpty() }?.let { s to it } }, exerciseMeta, daily) }
        .sortedByDescending { it.last.first.startedAt }
}

/** The best estimated 1RM of [exercise] over finished sessions; null if it was never done with a load. */
fun AppState.pastBest(exercise: String): Int? {
    val daily = dailyBodyWeight()
    return records.flatMap { s -> s.sets.filter { it.exercise == exercise && it.actualReps > 0 }.mapNotNull { it.estimate(exerciseMeta, daily.inEffect(s.startedAt.toLocalDate())) } }.maxOrNull()
}

/** [past] raised by this workout's logged [sets] of [exercise] but [except], the set being logged, on a day of [dayBodyWeight]. */
fun bestSoFar(past: Int?, sets: Map<SetKey, LoggedSet>, exercise: String, except: SetKey, meta: Map<String, ExerciseMeta>, dayBodyWeight: Double?): Int? =
    (sets.filterKeys { it != except }.values.map { it.event }.filter { it.exercise == exercise && it.actualReps > 0 }.mapNotNull { it.estimate(meta, dayBodyWeight) } + listOfNotNull(past)).maxOrNull()

/** Whether [load] for [reps] beats [best], the lift's best estimated 1RM so far. A lift with no best yet, or a set with no load, sets no record. */
fun isRecord(best: Int?, load: Double?, reps: Int): Boolean = best != null && load != null && reps > 0 && epley(load, reps) > best
