package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.ui.Alignment
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.repsText
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.count
import dev.gzclp.tracker.log.done
import dev.gzclp.tracker.log.isCalisthenics
import dev.gzclp.tracker.log.snapshotBodyweight
import java.time.OffsetDateTime
import kotlin.math.abs

/**
 * What a quick log of [exercise] starts from: its last logged sets, reps and weight (added weight or help for a bodyweight move,
 * as typed), or 3 × 10 and none. A one-sided set's reps are its left side's; a hold's are seconds, 30 when none is logged.
 */
internal fun quickDefaults(state: AppState, exercise: String): Triple<Int, Int, Int?> {
    val hold = exercise in Catalog.hold
    val last = state.sessions.asReversed().firstNotNullOfOrNull { s -> s.sets.filter { it.exercise == exercise && it.done }.ifEmpty { null } }
        ?: return Triple(3, if (hold) 30 else 10, null)
    val w = last[0].addedLb?.let { abs(it).toInt() } ?: last[0].weight
    return Triple(last.size.coerceIn(Commands.QUICK_SETS), (last[0].left ?: last[0].count).coerceIn(if (hold) Commands.QUICK_SECONDS else Commands.QUICK_REPS), w.takeIf { it != 0 })
}

/**
 * A quick log: an exercise from the catalog (or a new one), sets × reps and an optional weight, logged as done just now and
 * counted for stats only. Picking the exercise swaps the sheet to the exercise list and back; [exercise] opens it on one,
 * and [single] on one set of one rep: a max attempt.
 */
@Composable
fun ColumnScope.QuickLogSheet(state: AppState, now: () -> OffsetDateTime, exercise: String? = null, single: Boolean = false, onLog: (name: String, sets: Int, reps: Int, weight: Int?, right: Int?) -> Unit) {
    val p = LocalPalette.current
    // Opened on [exercise], it starts from that exercise's own last sets, as picking it would.
    val start = remember { exercise?.let { quickDefaults(state, it) }?.let { if (single) Triple(1, 1, it.third) else it } }
    var name by rememberSaveable { mutableStateOf(exercise?.let(state::name)) }
    var picking by remember { mutableStateOf(false) }
    var sets by rememberSaveable { mutableStateOf(start?.first?.toString().orEmpty()) }
    var reps by rememberSaveable { mutableStateOf(start?.second?.toString().orEmpty()) }
    var weight by rememberSaveable { mutableStateOf(start?.third?.toString().orEmpty()) }
    var right by rememberSaveable { mutableStateOf("") }
    if (picking) {
        AddExerciseSheet(
            state, title = "Quick log",
            onSelect = { id ->
                val (n, r, w) = quickDefaults(state, id)
                name = state.name(id); sets = "$n"; reps = "$r"; weight = w?.toString().orEmpty(); right = ""
                picking = false
            },
            onDismiss = { picking = false },
            onCreate = { typed -> name = typed; sets = "3"; reps = "10"; weight = ""; right = ""; picking = false },
        )
        return
    }
    val id = name?.let { n -> state.moves.values.firstOrNull { it.name.equals(n, ignoreCase = true) }?.id }
    val bodyweight = id != null && isCalisthenics(id)
    val nSets = sets.toIntOrNull()?.takeIf { it in Commands.QUICK_SETS }
    val hold = id != null && id in Catalog.hold
    val counts = if (hold) Commands.QUICK_SECONDS else Commands.QUICK_REPS
    val unit = if (hold) "Seconds" else "Reps"
    val dflt = if (hold) "30" else "10"
    val nReps = reps.toIntOrNull()?.takeIf { it in counts }
    val oneSided = id != null && id in Catalog.oneSided
    val nRight = if (!oneSided) null else if (right.isEmpty()) nReps else right.toIntOrNull()?.takeIf { it in counts }
    SheetTitle("Quick log", "Counts toward your stats, never your program.")
    Group {
        GroupRow(first = true, onClick = { picking = true }) {
            Txt("Exercise", Type.body, Modifier.weight(1f))
            Txt(name ?: "Choose", Type.body, Modifier.padding(start = Space.sm), if (name == null) p.accent else p.fg2, maxLines = 1)
            Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
        }
        QuickField("Sets", sets, "3", last = false) { sets = it.filter(Char::isDigit).take(2) }
        if (!oneSided) QuickField(unit, reps, dflt, last = false) { reps = it.filter(Char::isDigit).take(3) }
        else GroupRow(first = false) {
            val fields = @Composable {
                NumberField(reps, { reps = it.filter(Char::isDigit).take(3) }, last = false, placeholder = dflt, label = "Left ${unit.lowercase()}", mark = "L")
                Spacer(Modifier.width(Space.sm))
                NumberField(right, { right = it.filter(Char::isDigit).take(3) }, last = false, placeholder = reps.ifEmpty { dflt }, label = "Right ${unit.lowercase()}", mark = "R")
            }
            BoxWithConstraints(Modifier.weight(1f)) {
                val field = fieldCol(88.dp, "000", "") + markWidth()
                if (maxWidth >= textWidth(unit, Type.body) + Space.sm * 2 + field * 2) Row(verticalAlignment = Alignment.CenterVertically) {
                    Txt(unit, Type.body, Modifier.weight(1f), maxLines = 1)
                    fields()
                } else Column(verticalArrangement = Arrangement.spacedBy(Space.xs)) {
                    Txt(unit, Type.body)
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) { fields() }
                }
            }
        }
        QuickField(if (bodyweight) "Added weight, lb" else "Weight, lb", weight, if (bodyweight) "0" else "None") { weight = it.filter(Char::isDigit).take(4) }
    }
    if (bodyweight && !hold) {
        val bw = state.snapshotBodyweight(now())
        GroupFooter(if (bw != null) "Your body weight, ${Fmt.lb(bw)}, counts as the load, plus anything added." else "Log a weigh-in and your body weight counts as the load.")
    }
    Spacer(Modifier.height(Space.sm))
    val ready = name != null && nSets != null && nReps != null && (!oneSided || nRight != null)
    PillButton(
        if (ready) "Log $nSets × ${Fmt.reps(repsText(nReps!!, nReps.takeIf { oneSided }, nRight, hold))}" else "Log",
        { onLog(name!!, nSets!!, nReps!!, weight.toIntOrNull()?.takeIf { it > 0 }, nRight) },
        Modifier.fillMaxWidth(), primary = true, enabled = ready,
    )
}

/** One labeled number row of the quick log. */
@Composable
private fun QuickField(label: String, value: String, placeholder: String, last: Boolean = true, onChange: (String) -> Unit) {
    GroupRow(first = false) {
        Column(Modifier.weight(1f)) { Txt(label, Type.body, maxLines = 1) }
        NumberField(value, onChange, last = last, placeholder = placeholder, label = label)
    }
}
