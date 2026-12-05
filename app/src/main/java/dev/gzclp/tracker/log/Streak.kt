package dev.gzclp.tracker.log

import dev.gzclp.tracker.food.FoodLog
import java.time.LocalDate
import java.time.OffsetDateTime

/** What [day] holds of what a streak day needs: a meal, water and a weigh-in. [workout] is shown, never required. */
data class DayNeeds(val day: LocalDate, val meal: Boolean, val water: Boolean, val weighIn: Boolean, val workout: Boolean) {
    val done: Boolean get() = meal && water && weighIn
    /** What is still to log, in the order the row names it. */
    val missing: List<String> get() = listOfNotNull("meal".takeUnless { meal }, "water".takeUnless { water }, "weigh-in".takeUnless { weighIn })
}

/**
 * [days] in a row, through [today] when it is done, else through yesterday: a day still in progress never breaks a streak.
 * [ended] is the length of the run that yesterday broke, so the row can say so for a day; null when nothing ended yesterday.
 */
data class Streak(val days: Int, val today: DayNeeds, val ended: Int?) {
    /** The last day the run counts, the key a milestone fires once for. */
    val through: LocalDate get() = if (today.done) today.day else today.day.minusDays(1)
}

/**
 * The streak as the log and the meal photos have it. A day counts when it holds a meal (a photo taken that day, a
 * `food_estimate` naming one, which outlives the photo after a restore, or a scanned food not removed), water and a weigh-in, and is not in
 * [missedWorkouts]: the past days whose planned workout was not done. The app has no schedule yet, so that is empty today.
 * Days are the local date each entry was logged on, as everywhere in the app, so a trip across time zones moves no past day.
 */
fun streak(state: AppState, meals: List<OffsetDateTime>, today: LocalDate, missedWorkouts: Set<LocalDate> = emptySet()): Streak {
    val mealDays = meals.mapTo(HashSet()) { it.toLocalDate() }
    state.foodEstimates.keys.mapNotNullTo(mealDays) { FoodLog.parse(it)?.toLocalDate() }
    FoodLog.scans(state.foodEstimates.values).mapTo(mealDays) { it.first.toLocalDate() }
    val waterDays = state.water.values.mapNotNullTo(HashSet()) { runCatching { OffsetDateTime.parse(it.at, LogCodec.TS).toLocalDate() }.getOrNull() }
    val weighDays = state.bodyWeights.values.mapTo(HashSet()) { it.at.toLocalDate() }
    val workoutDays = state.sessions.filter { it.sets.isNotEmpty() && !it.quick }.mapTo(HashSet()) { it.startedAt.toLocalDate() }
    state.active?.takeIf { it.sets.isNotEmpty() }?.let { workoutDays += it.startedAt.toLocalDate() }
    fun needs(d: LocalDate) = DayNeeds(d, d in mealDays, d in waterDays, d in weighDays, d in workoutDays)
    fun counts(d: LocalDate) = needs(d).done && d !in missedWorkouts
    // Every counted day holds a weigh-in, so the run can reach no further back than the first one.
    val first = weighDays.minOrNull()
    fun runEnding(d: LocalDate): Int {
        var n = 0
        var day = d
        while (first != null && !day.isBefore(first) && counts(day)) {
            n++
            day = day.minusDays(1)
        }
        return n
    }
    val now = needs(today)
    val yesterday = today.minusDays(1)
    val before = runEnding(yesterday)
    val days = before + if (counts(today)) 1 else 0
    val ended = if (days == 0) runEnding(yesterday.minusDays(1)).takeIf { it > 0 } else null
    return Streak(days, now, ended)
}

/** The milestones are 7 days and every doubling after it; the step is how many doublings: 7 is 0, 14 is 1, 112 is 4. */
fun milestoneStep(days: Int): Int? {
    var m = 7L
    var step = 0
    while (m < days) {
        m *= 2
        step++
    }
    return step.takeIf { m == days.toLong() }
}
