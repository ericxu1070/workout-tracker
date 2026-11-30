package dev.gzclp.tracker.log

import java.time.OffsetDateTime
import kotlin.math.roundToInt

/** Epley estimated 1-rep max, in whole lb. A single is its own weight: it is a 1RM, not an estimate of one. */
fun epley(weight: Int, reps: Int): Int = if (reps == 1) weight else (weight * (1 + reps / 30.0)).roundToInt()

/** One session's best for an exercise: the heaviest set and the best estimated 1RM. [topOnly] when a top-sets line is all there is of it. */
data class SessionBest(val at: OffsetDateTime, val topWeight: Int, val topReps: Int, val e1rm: Int, val topOnly: Boolean = false)

/** The heaviest set (then most reps) and best estimated 1RM over [sets] with reps; null when none has reps. */
fun best(at: OffsetDateTime, sets: List<SetLogged>): SessionBest? {
    val done = sets.filter { it.actualReps > 0 }
    val top = done.maxWithOrNull(compareBy({ it.weight }, { it.actualReps })) ?: return null
    return SessionBest(at, top.weight, top.actualReps, done.maxOf { epley(it.weight, it.actualReps) }, done.all { it.sets != null })
}

/** How far back each point of a lift's chart looks for his best: two weeks, and never fewer than his last two workouts of it. */
const val RECENT_DAYS = 14L

/**
 * [bests] with each session's estimate and top set raised to the best of the [RECENT_DAYS] up to it, and of at least its last two
 * sessions: a program that alternates heavy and light days of a lift (GZCLP's T1 and T2) reads as his strength, not the day's tier.
 * A new best shows the day he lifts it; a drop shows once the window has passed it.
 */
fun recentBests(bests: List<SessionBest>): List<SessionBest> = bests.mapIndexed { i, b ->
    val from = b.at.minusDays(RECENT_DAYS)
    val window = bests.subList(0, i + 1).filterIndexed { k, it -> k >= i - 1 || !it.at.isBefore(from) }
    val top = window.maxWith(compareBy({ it.topWeight }, { it.topReps }))
    b.copy(e1rm = window.maxOf { it.e1rm }, topWeight = top.topWeight, topReps = top.topReps)
}

/** Every logged set of one exercise, by session, oldest first. */
data class ExerciseLog(val id: String, val sessions: List<Pair<SessionRecord, List<SetLogged>>>) {
    val bests: List<SessionBest> = sessions.mapNotNull { (s, sets) -> best(s.startedAt, sets) }
    val last: Pair<SessionRecord, List<SetLogged>> get() = sessions.last()
}

/** Every exercise ever logged, most recently done first. */
fun AppState.exerciseLogs(): List<ExerciseLog> =
    sessions.flatMap { s -> s.sets.map { it.exercise } }.distinct()
        .map { id -> ExerciseLog(id, sessions.mapNotNull { s -> s.sets.filter { it.exercise == id }.takeIf { it.isNotEmpty() }?.let { s to it } }) }
        .sortedByDescending { it.last.first.startedAt }

/** The best estimated 1RM of [exercise] over finished sessions; null if it was never done. */
fun AppState.pastBest(exercise: String): Int? =
    sessions.asSequence().flatMap { it.sets }.filter { it.exercise == exercise && it.actualReps > 0 }.maxOfOrNull { epley(it.weight, it.actualReps) }

/** [past] raised by this workout's logged [sets] of [exercise] but [except], the set being logged. */
fun bestSoFar(past: Int?, sets: Map<SetKey, LoggedSet>, exercise: String, except: SetKey): Int? =
    (sets.filterKeys { it != except }.values.map { it.event }.filter { it.exercise == exercise && it.actualReps > 0 }.map { epley(it.weight, it.actualReps) } + listOfNotNull(past)).maxOrNull()

/** Whether [weight] for [reps] beats [best], the lift's best estimated 1RM so far. A lift with no best yet sets no record. */
fun isRecord(best: Int?, weight: Int, reps: Int): Boolean = best != null && reps > 0 && epley(weight, reps) > best
