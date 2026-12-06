package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Program
import dev.gzclp.tracker.engine.Scheme
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Exercise
import dev.gzclp.tracker.log.SetKey
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.log.count
import dev.gzclp.tracker.log.short
import dev.gzclp.tracker.ui.Type.tabular

/** The one line a top-sets session logs for [ex]. */
fun topKey(ex: Exercise) = SetKey(ex.id, ex.tier, 1)

/** Names the open top-sets session's rows still unchecked, [added] ones too, which Finish leaves out; null when every one is logged. */
fun AppState.topUnlogged(added: List<String> = emptyList()): String? {
    val missed = active?.let { a -> topLines(this, added).filter { topKey(it) !in a.sets } }.orEmpty()
    return missed.singleOrNull()?.let { "${it.name} is not logged" } ?: missed.size.takeIf { it > 1 }?.let { "$it exercises are not logged" }
}

/**
 * A top-sets session's lines: its day's exercises, then the ones added to it, both the logged and those in [added] still waiting.
 * An added exercise the program does on another day keeps that slot's tier and prescription. Any other has none: it starts
 * from its last top-sets line, or a weight its history suggests.
 */
fun topLines(state: AppState, added: List<String>): List<Exercise> {
    val a = state.active ?: return emptyList()
    val day = state.exercises(a.program, a.day)
    // In the order added, so logging one never moves a row; a logged one is also read back from the log.
    val extra = (added + a.sets.keys.filter { k -> day.none { it.key == k.exercise to k.tier } }.map { it.exercise }).distinct().filter { id -> day.none { it.id == id } }
    return day + extra.map { id ->
        // A line already logged keeps the tier it was logged under.
        val logged = a.sets.keys.firstOrNull { it.exercise == id }?.tier
        state.programExercise(a.program, id)?.takeIf { logged == null || it.tier == logged } ?: run {
            val last = Commands.lastTop(state, id)
            Exercise(id, state.name(id), Tier.CUSTOM, Scheme(last?.sets ?: 3, last?.count ?: if (id in Catalog.hold) 30 else 10, false), null)
        }
    }
}

/** [id] as [program] does it on its first day that has it, or null when no day does. */
private fun AppState.programExercise(program: Program, id: String): Exercise? =
    program.days.firstNotNullOfOrNull { d -> slots(program, d).firstOrNull { it.ex == id } }?.let(::exercise)

/** A session logged as one line per exercise: its best set and how many sets it got. No clock runs; Finish asks how long it took. */
@Composable
fun TopSetsScreen(
    state: AppState,
    onLog: (Exercise, weight: Int, reps: Int, sets: Int, right: Int?) -> Unit,
    onClear: (Exercise) -> Unit,
    onFinish: (added: List<String>) -> Unit,
) {
    val p = LocalPalette.current
    val a = state.active ?: return
    var added by rememberSaveable(a.id) { mutableStateOf(listOf<String>()) }
    var adding by remember { mutableStateOf(false) }
    val lines = topLines(state, added)
    val sided = lines.any { it.id in Catalog.oneSided }
    val held = lines.any { it.id in Catalog.hold }
    val next = lines.firstOrNull { topKey(it) !in a.sets }
    // Finish stays quiet until a line is logged, as an open session's does.
    val any = a.sets.isNotEmpty()
    ScreenFrame(bottom = {
        BottomBar { PillButton(if (any) "Finish" else "Cancel", { onFinish(added) }, Modifier.weight(1f), primary = any) }
    }) {
        Spacer(Modifier.height(Space.xxl))
        Txt(a.day.title, Type.largeTitle, maxLines = 2)
        Spacer(Modifier.height(Space.xs))
        Txt("Top sets", Type.subhead, color = p.fg2)
        Spacer(Modifier.height(Space.x3))
        Row(Modifier.fillMaxWidth().padding(vertical = Space.xs), horizontalArrangement = Arrangement.spacedBy(Space.sm)) {
            Spacer(Modifier.weight(1f))
            // Header labels end where the field digits end, inside the fields' horizontal padding.
            val cols = topCols(sided, held)
            Txt("lb", Type.caption, Modifier.width(cols.weight).padding(end = Space.md), p.fg2, maxLines = 1, align = TextAlign.End)
            Txt("Reps", Type.caption, Modifier.width(cols.reps).padding(end = Space.md), p.fg2, maxLines = 1, align = TextAlign.End)
            Txt("Sets", Type.caption, Modifier.width(cols.rpe).padding(end = Space.md), p.fg2, maxLines = 1, align = TextAlign.End)
            Spacer(Modifier.width(44.dp))
        }
        StepPillHost(p.bg, Modifier.fillMaxWidth(), bleed = Space.sm) {
            Column(verticalArrangement = Arrangement.spacedBy(Space.sm)) {
                lines.forEach { ex ->
                    val logged = a.sets[topKey(ex)]?.event
                    TopRow(
                        ex, logged, ex.weight ?: Commands.lastTop(state, ex.id)?.weight ?: Commands.suggestWeight(state, ex.id, ex.scheme.reps), ex == next, sided, held,
                        // A line with no prescription aims at what it logs, so its reps never read as short.
                        onLog = { w, r, n, right -> onLog(if (ex.tier == Tier.CUSTOM && ex.wave == null) ex.copy(scheme = Scheme(n, minOf(r, right ?: r), false)) else ex, w, r, n, right) },
                        onClear = { onClear(ex) },
                    )
                }
            }
        }
        Spacer(Modifier.height(Space.x3))
        PillButton("Add exercise", { adding = true }, Modifier.fillMaxWidth(), icon = Icons.plus)
    }
    Sheet(adding, { adding = false }) {
        AddExerciseSheet(
            state = state,
            // A row already on the day is left out: picking it would add nothing.
            exclude = lines.map { it.id }.toSet(),
            onSelect = { id ->
                added = added + id
                adding = false
            },
            onDismiss = { adding = false },
        )
    }
}

// Sized so the row leaves the name room on a 360dp-wide phone.
private val TOP_WEIGHT_COL = 64.dp
private val TOP_REPS_COL = 52.dp
private val TOP_SETS_COL = 48.dp

/**
 * Top sets' columns as [SetCols]: weight, reps, and sets in the last. With a one-sided line among them, [sided], every reps
 * field holds an L or R mark; with a hold, [held], every one fits three digits of seconds.
 */
@Composable
private fun topCols(sided: Boolean, held: Boolean) = SetCols(
    0.dp, fieldCol(TOP_WEIGHT_COL, "000", "lb"),
    fieldCol(TOP_REPS_COL, if (held) "000" else "00", "Reps") + if (sided) markWidth() else 0.dp,
    fieldCol(TOP_SETS_COL, "0", "Sets"),
)

/**
 * One exercise of a top-sets session: its best set's weight and reps, how many sets it got in all, and a check that logs or clears
 * the line. The fields start from the prescription, or [defaultWeight] where there is none. A name with a word too wide for the room
 * beside the fields, or too long for two lines there, takes a line of its own above them. A one-sided move's R field takes the
 * line under its L, laid out like the line above so the two share both edges at any width.
 */
@Composable
private fun TopRow(
    ex: Exercise,
    logged: SetLogged?,
    defaultWeight: Int,
    current: Boolean,
    sided: Boolean,
    held: Boolean,
    onLog: (weight: Int, reps: Int, sets: Int, right: Int?) -> Unit,
    onClear: () -> Unit,
) {
    val p = LocalPalette.current
    val focus = LocalFocusManager.current
    val haptic = LocalHapticFeedback.current
    val feel = LocalMotion.current.feel
    var w by remember(logged?.weight, defaultWeight) { mutableStateOf((logged?.weight ?: defaultWeight).toString()) }
    val oneSided = ex.id in Catalog.oneSided
    val hold = ex.id in Catalog.hold
    val unit = if (hold) "seconds" else "reps"
    val loggedLeft = logged?.left ?: logged?.count
    var r by remember(loggedLeft, ex.scheme.reps) { mutableStateOf((loggedLeft ?: ex.scheme.reps).toString()) }
    var rr by remember(logged?.right) { mutableStateOf(logged?.right?.toString() ?: "") }
    var n by remember(logged?.sets, ex.scheme.sets) { mutableStateOf((logged?.sets ?: ex.scheme.sets).toString()) }
    val weightFocus = remember { FocusRequester() }
    fun weight() = w.toIntOrNull() ?: logged?.weight
    fun reps() = r.toIntOrNull() ?: loggedLeft ?: ex.scheme.reps
    fun right() = if (oneSided) rr.toIntOrNull() ?: logged?.right ?: reps() else null
    fun sets() = (n.toIntOrNull() ?: logged?.sets ?: ex.scheme.sets).coerceIn(Commands.TOP_SETS)
    val commit = {
        if (logged != null) {
            val (wt, rp, n) = Triple(weight() ?: logged.weight, reps(), sets())
            if (wt != logged.weight || rp != loggedLeft || right() != logged.right || n != logged.sets) haptic.performHapticFeedback(HapticFeedbackType.Confirm)
            onLog(wt, rp, n, right())
        }
    }
    val short = logged != null && logged.short
    val name = "${ex.name} top set"
    val fieldFill = pillFill(current)
    val cols = topCols(sided, held)
    val nameStyle = Type.subhead.copy(fontWeight = Type.headline.fontWeight)
    val title = @Composable { m: Modifier ->
        if (!hold) Txt(ex.name, nameStyle, m, if (current || logged == null) p.fg else p.fg2, maxLines = 2)
        else Column(m) {
            Txt(ex.name, nameStyle, color = if (current || logged == null) p.fg else p.fg2, maxLines = 2)
            Txt("Seconds", Type.footnote, color = p.fg2, maxLines = 1)
        }
    }
    BoxWithConstraints(Modifier.fillMaxWidth().stepPill(current)) {
        val room = maxWidth - (cols.weight + cols.reps + cols.rpe + CHECK + Space.sm * 4)
        val stacked = ex.name.split(' ').map { textWidth(it, nameStyle) }.any { it > room } || textWidth(ex.name, nameStyle) > room * 2
        Column(verticalArrangement = Arrangement.spacedBy(Space.xs)) {
            if (stacked) title(Modifier)
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Space.sm, Alignment.End)) {
                if (!stacked) title(Modifier.weight(1f))
                NumberField(
                    w, { w = it.filter(Char::isDigit).take(4) }, last = false, Modifier.focusRequester(weightFocus), placeholder = "",
                    width = cols.weight, onCommit = commit, label = "$name weight", fill = fieldFill,
                )
                NumberField(
                    r, { r = it.filter(Char::isDigit).take(3) }, last = false, width = cols.reps, placeholder = "${ex.scheme.reps}",
                    color = if (short) p.red else p.fg, onCommit = commit, label = if (oneSided) "$name left $unit" else "$name $unit", fill = fieldFill,
                    mark = if (oneSided) "L" else null,
                )
                NumberField(
                    n, { n = it.filter(Char::isDigit).take(2) }, width = cols.rpe, placeholder = "${ex.scheme.sets}",
                    onCommit = commit, label = "${ex.name} sets", fill = fieldFill,
                )
                val hit = logged != null && !short
                Pressable(
                    {
                        focus.clearFocus()
                        val wt = weight()
                        when {
                            logged != null -> {
                                haptic.performHapticFeedback(HapticFeedbackType.Reject)
                                onClear()
                            }
                            // An emptied weight field asks for one instead of logging 0.
                            wt == null -> weightFocus.requestFocus()
                            else -> {
                                if (feel == null) haptic.performHapticFeedback(HapticFeedbackType.Confirm) else feel.land(0.3f)
                                onLog(wt, reps(), sets(), right())
                            }
                        }
                    },
                    Modifier.size(CHECK).semantics { contentDescription = if (logged != null) "Clear $name" else "Log $name" }, CircleShape,
                    fill = when {
                        hit -> p.accent
                        short -> p.red.copy(alpha = 0.18f)
                        else -> fieldFill
                    },
                    pressedFill = if (hit) Color.Black.copy(alpha = 0.14f) else p.fillPressed,
                    border = if (current) p.accent else null,
                    label = if (logged != null) "Clear $name" else "Log $name",
                    scale = SMALL_PRESS,
                ) {
                    Icon(Icons.check, if (hit) p.onAccent else if (short) p.red else p.fg3, 20.dp)
                }
            }
            if (oneSided) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Space.sm, Alignment.End)) {
                if (!stacked) Spacer(Modifier.weight(1f))
                Spacer(Modifier.width(cols.weight))
                NumberField(
                    rr, { rr = it.filter(Char::isDigit).take(3) }, last = false, width = cols.reps, placeholder = r.ifEmpty { "${ex.scheme.reps}" },
                    color = if (short) p.red else p.fg, onCommit = commit, label = "$name right $unit", fill = fieldFill, mark = "R",
                )
                Spacer(Modifier.width(cols.rpe))
                Spacer(Modifier.width(CHECK))
            }
        }
    }
}
