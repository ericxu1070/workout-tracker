package dev.gzclp.tracker.log

import java.time.LocalDate
import java.time.OffsetDateTime
import java.util.TreeMap

data class BodyWeight(val id: String, val at: OffsetDateTime, val lb: Double)

/** A lift's estimated 1RM as a multiple of the body weight in effect that day. */
data class Ratio(val at: OffsetDateTime, val e1rm: Int, val bodyWeight: Double, val ratio: Double)

/** Weigh-ins oldest first. */
fun AppState.weighIns(): List<BodyWeight> = bodyWeights.values.sortedBy { it.at }

/** Each day's body weight: its earliest weigh-in, the morning one. */
fun AppState.dailyBodyWeight(): TreeMap<LocalDate, Double> =
    weighIns().groupBy { it.at.toLocalDate() }.mapValuesTo(TreeMap()) { (_, ws) -> ws.first().lb }

/** Mean of the day values in the 7 days ending on each day that has one. */
fun sevenDayAverage(daily: TreeMap<LocalDate, Double>): TreeMap<LocalDate, Double> =
    daily.keys.associateWithTo(TreeMap()) { d -> daily.subMap(d.minusDays(6), true, d, true).values.average() }

/** Body weight in effect on [day]: the latest day value on or before it, null before the first weigh-in. */
fun TreeMap<LocalDate, Double>.inEffect(day: LocalDate): Double? = floorEntry(day)?.value

/** Each session best divided by the body weight in effect that day; sessions before the first weigh-in are left out. */
fun ratios(bests: List<SessionBest>, daily: TreeMap<LocalDate, Double>): List<Ratio> =
    bests.mapNotNull { b -> daily.inEffect(b.at.toLocalDate())?.let { Ratio(b.at, b.e1rm, it, b.e1rm / it) } }

fun AppState.hasWeighIn(day: LocalDate): Boolean = bodyWeights.values.any { it.at.toLocalDate() == day }

/**
 * The weigh-in slider's stops: [count] + 1 weights from [min] in [step] lb, starting at stop [start], the reference
 * weight when there is one ([centered]).
 */
data class WeighInScale(val min: Double, val step: Double, val count: Int, val start: Int, val centered: Boolean) {
    fun lb(stop: Int): Double = Math.round((min + stop.coerceIn(0, count) * step) * 10) / 10.0
}

/**
 * Stops around [last]: ±5 lb in tenths when it was weighed within 3 days of [today], ±25 lb in halves when older,
 * and 80 to 400 lb in whole pounds from 170 with no weigh-in at all.
 */
fun weighInScale(last: BodyWeight?, today: LocalDate): WeighInScale {
    if (last == null) return WeighInScale(80.0, 1.0, 320, 90, centered = false)
    val recent = !last.at.toLocalDate().isBefore(today.minusDays(3))
    val (span, step) = if (recent) 5.0 to 0.1 else 25.0 to 0.5
    val half = (span / step).toInt()
    // Near the bottom of the valid range the low side shrinks so every stop is a weight the log accepts.
    val below = minOf(half, Math.round((last.lb - Commands.BODY_WEIGHT_RANGE.start) * 10).toInt() / Math.round(step * 10).toInt())
    return WeighInScale(last.lb - below * step, step, below + half, below, centered = true)
}
