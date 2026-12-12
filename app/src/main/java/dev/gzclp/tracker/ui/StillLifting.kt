package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.runtime.Composable
import dev.gzclp.tracker.log.ActiveSession
import java.time.Duration
import java.time.OffsetDateTime

/**
 * A workout with no set for this long is one left open, not one being lifted: the longest rest the app times is minutes, and an
 * evening workout left open is caught before the next morning's.
 */
val STILL_LIFTING_AFTER: Duration = Duration.ofHours(3)

/** When [a]'s newest set, or its start before any set, is more than [STILL_LIFTING_AFTER] before [now]: that time, where Finish ends it. */
fun stillLifting(a: ActiveSession, now: OffsetDateTime): OffsetDateTime? {
    val last = a.sets.values.maxOfOrNull { it.ts } ?: a.startedAt
    return last.takeIf { Duration.between(it, now) > STILL_LIFTING_AFTER }
}

/** Asks about a workout whose last set, or start when it [hasSets] none, was at [last]: Keep going leaves it open, Finish workout ends it at [last]. */
@Composable
fun ColumnScope.StillLiftingSheet(last: OffsetDateTime, hasSets: Boolean, now: OffsetDateTime, onKeep: () -> Unit, onFinish: () -> Unit) {
    val what = if (hasSets) "Last set" else "Started, no sets logged"
    SheetTitle("Still lifting?", "$what: ${Fmt.weighInTime(last, now.toLocalDate())}. Finish the workout there, or keep going.")
    PillPair("Keep going", onKeep, "Finish workout", once(onFinish))
}
