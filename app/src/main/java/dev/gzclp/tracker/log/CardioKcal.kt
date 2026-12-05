package dev.gzclp.tracker.log

import dev.gzclp.tracker.engine.Mets
import java.time.LocalDate
import java.util.Locale
import java.util.TreeMap

/** Estimated kcal for this session at the body weight in effect that day; null with no MET for it or no weigh-in by then. */
fun Cardio.kcal(daily: TreeMap<LocalDate, Double>): Double? {
    val met = Mets.of(activity, distanceM, durationSec) ?: return null
    return Mets.kcal(met.value, daily.inEffect(startedAt.toLocalDate()) ?: return null, durationSec)
}

/**
 * The estimate [sessions] show, never stored and never set against food: each one's kcal rounded to 10, then summed, so a
 * week's total is the sum of the rows it lists ("about 390 kcal"), a note when none can be estimated yet for want of a weigh-in, or null when none has a MET.
 */
fun kcalText(sessions: List<Cardio>, daily: TreeMap<LocalDate, Double>): String? {
    val rated = sessions.filter { Mets.of(it.activity, it.distanceM, it.durationSec) != null }
    if (rated.isEmpty()) return null
    val known = rated.mapNotNull { it.kcal(daily) }
    if (known.isEmpty()) return "kcal needs a weigh-in"
    return "about ${"%,d".format(Locale.US, known.sumOf { Math.round(it / 10) * 10 })} kcal"
}
