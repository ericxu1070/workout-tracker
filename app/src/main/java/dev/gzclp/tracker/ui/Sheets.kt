package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.stretch.StretchMoves
import dev.gzclp.tracker.stretch.StretchRoutines
import androidx.compose.runtime.Composable
import androidx.compose.ui.text.style.TextAlign
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Deletion
import dev.gzclp.tracker.log.WeighInScale
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import dev.gzclp.tracker.ui.Type.tabular
import java.time.LocalDate
import java.time.OffsetDateTime
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.engine.DistanceUnit
import dev.gzclp.tracker.engine.ProgramDay
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Wave
import dev.gzclp.tracker.log.CardioRun
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Exercise
import dev.gzclp.tracker.log.ExerciseDefine
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.TextFieldValue

/** Where a barcode scan is: saying once what leaves the phone, looking the code up, the product found, or why there is none. */
sealed interface ScanStage {
    data object Notice : ScanStage
    data class Looking(val barcode: String) : ScanStage
    data class Found(val product: dev.gzclp.tracker.food.Product, val servings: Double = 1.0) : ScanStage
    /** No product to show: [title] says what, and [message], one sentence, what to do instead. */
    data class Problem(val title: String, val message: String) : ScanStage

    companion object {
        val cannotStart = Problem("Scanner unavailable", "The scanner could not start on this phone, so take a photo of the food instead.")

        /** The stage a lookup's [result] leads to. */
        fun of(result: dev.gzclp.tracker.food.Lookup): ScanStage = when (result) {
            is dev.gzclp.tracker.food.Lookup.Found -> Found(result.product)
            dev.gzclp.tracker.food.Lookup.NotFound -> Problem("Product not found", "Open Food Facts does not know this barcode, so take a photo of the food instead.")
            dev.gzclp.tracker.food.Lookup.NoCalories -> Problem("No calories listed", "Open Food Facts has this product but not its calories, so take a photo of the food instead.")
            dev.gzclp.tracker.food.Lookup.Offline -> Problem("No connection", "The barcode could not be looked up offline, so scan it again once you are online.")
            dev.gzclp.tracker.food.Lookup.Failed -> Problem("Lookup failed", "Open Food Facts did not answer, so scan it again in a moment.")
        }
    }
}

/** Which sheet is open; values being edited live here so the sheet is a pure view. */
sealed interface SheetState {
    /** The working weight; [starting] when the exercise has none yet and the workout waits on it. */
    data class Weight(val ex: Exercise, val weight: Int, val starting: Boolean = ex.weight == null) : SheetState
    data class FiveRm(val ex: Exercise, val fiveRm: Int) : SheetState
    data class EndConfirm(val unlogged: Int) : SheetState
    /** Adds an exercise to [day]: of the active built-in program, or of custom [split] when set. */
    data class AddExercise(val day: ProgramDay, val name: String, val split: String? = null) : SheetState
    /** "Start from": the preset a new split copies; confirmed with the picked [from]. */
    data class NewSplit(val from: String = "") : SheetState
    /** Names split [split]: a new day when [add], else day [day] when set, else the split itself. */
    data class SplitName(val split: String, val day: String?, val name: String, val add: Boolean = false) : SheetState
    /** Sets and week reps for exercise [ex] of [day], or for every exercise in [split] ("Set all") when [ex] is null. */
    data class SplitWave(val split: String, val day: String?, val ex: String?, val title: String, val wave: Wave) : SheetState
    /** Confirms deleting day [day] of [split], or the whole split when [day] is null. */
    data class DeleteSplit(val split: String, val day: String?) : SheetState
    /** Names custom stretch routine [routine], or a new one when null. */
    data class StretchName(val routine: String?, val name: String) : SheetState
    /** Hold time [sec] for move [index] of custom stretch routine [routine]. */
    data class StretchHold(val routine: String, val index: Int, val sec: Int) : SheetState
    /** Picks a move to add to custom stretch routine [routine]; confirmed with the picked [move]. */
    data class AddStretchMove(val routine: String, val move: String = "") : SheetState
    data class DeleteStretchRoutine(val routine: String) : SheetState
    /** Swaps [ex] for the exercise named [name], for the active workout only; [create] asks before adding [name] as a new exercise. */
    data class Swap(val ex: Exercise, val name: String, val create: Boolean = false) : SheetState
    /** A logged meal's photos, with Delete as the confirm action once [delete] has asked, or Remove once [remove] has asked about that photo. */
    data class Meal(val meal: dev.gzclp.tracker.food.Meal, val today: LocalDate, val delete: Boolean = false, val remove: java.io.File? = null) : SheetState
    /** A barcode scan on its way to [day]'s food, at [stage]. */
    data class Scan(val day: LocalDate, val stage: ScanStage) : SheetState
    /** A scanned food already logged, with Remove as the confirm action once [remove] has asked. */
    data class Scanned(val est: dev.gzclp.tracker.log.FoodEstimate, val remove: Boolean = false) : SheetState
    /**
     * [photos] about to be saved as one meal at [at], taken with the camera when [camera], else picked from the gallery, which is where
     * Add another photo goes; [note] says why a picked photo's own time was not usable.
     */
    data class AddMeal(val photos: List<java.io.File>, val at: OffsetDateTime, val now: OffsetDateTime, val note: String?, val camera: Boolean = false) : SheetState
    /**
     * A new weigh-in when [id] is null, else an edit of that one, at stop [stop] of [scale], or the [typed] weight when the
     * number was typed; [delete] marks the Delete button.
     */
    data class BodyWeight(
        val id: String?, val scale: WeighInScale, val at: OffsetDateTime, val today: LocalDate, val stop: Int = scale.start, val delete: Boolean = false,
        val typed: Double? = null,
    ) : SheetState {
        val lb: Double get() = typed ?: scale.lb(stop)
    }
    /**
     * Stopping [run]; [maxSec] is its elapsed time when Stop was tapped. [distance] is in the activity's unit and [rpe] is a
     * slider stop (1 is RPE 1, 19 is RPE 10), both 0 for none. [distanceText] holds the distance while it is being typed;
     * [reach] is the longest distance typed, which keeps the slider stretched to it. [now] is set when the sheet logs a past
     * session instead (a blank [CardioRun.id]) or edits the finished one with [run]'s id, and then the activity and start change too.
     */
    data class CardioStop(
        val run: CardioRun, val maxSec: Long, val durationSec: Long = maxSec, val distance: Double = 0.0,
        val distanceText: String? = null, val rpe: Int = 0, val notes: String = "", val reach: Double = 0.0,
        val now: OffsetDateTime? = null,
    ) : SheetState {
        val unit: DistanceUnit? get() = Activities.of(run.activity)?.unit
        val distanceM: Int? get() = unit?.let { Math.round(distance * it.meters).toInt() }?.takeIf { it > 0 }
        val rpeValue: Double? get() = if (rpe == 0) null else 0.5 + rpe * 0.5
    }
    data class CardioDiscard(val run: CardioRun) : SheetState
    /** Confirms deleting [target], swiped away from History or Body weight; its row stays open until this closes. */
    data class Delete(val target: Deletion) : SheetState
    /**
     * Correcting when finished lifting session [id] started and ended. Its length is never set by itself: it follows from
     * picking a new start or a new end, and opening and saving changes nothing.
     */
    data class SessionTime(val id: String, val startedAt: OffsetDateTime, val durationSec: Long) : SheetState {
        val end: OffsetDateTime get() = startedAt.plusSeconds(durationSec)
        val ok: Boolean get() = durationSec in Commands.SESSION_DURATION_SEC

        /** Ends at the first [hour]:[minute] after the start, which stays put. */
        fun endingAt(hour: Int, minute: Int) = copy(durationSec = durationEndingAt(startedAt, hour, minute, Commands.SESSION_DURATION_SEC.last))

        /** Starts at the last [hour]:[minute] before the end, which stays put unless that leaves under a minute. */
        fun startingAt(hour: Int, minute: Int): SessionTime {
            val start = end.withHour(hour).withMinute(minute).withSecond(end.second).withNano(end.nano).let { if (it.isBefore(end)) it else it.minusDays(1) }
            return copy(startedAt = start, durationSec = java.time.Duration.between(start, end).seconds.coerceIn(Commands.SESSION_DURATION_SEC))
        }
    }
    /**
     * Finishing a top-sets session, which ran no clock: [durationSec] starts at [estimateSec], worked out from its sets, and a
     * slider moves it either way in [Commands.TOP_DURATION_STEP_SEC] steps up to [maxSec]. [unlogged] names the rows Finish
     * leaves out, fixed when the sheet opens so it holds while the sheet slides away over the ended session.
     */
    data class TopFinish(val estimateSec: Long, val durationSec: Long = estimateSec, val unlogged: String? = null) : SheetState {
        val maxSec: Long get() = maxOf(estimateSec * 2, 3600L)
    }
}

@Composable
fun SheetTitle(title: String, body: String?) {
    Column(verticalArrangement = Arrangement.spacedBy(Space.xs)) {
        Txt(title, Type.title2)
        if (body != null) Txt(body, Type.subhead, color = LocalPalette.current.fg2)
    }
}

/** [text] centered under a [StepSlider]'s tick at stop [stop] of [count], kept inside the slider's ends. */
@Composable
private fun SliderTickLabel(stop: Int, count: Int, text: String) =
    androidx.compose.ui.layout.Layout({ Txt(text, Type.footnote.tabular(), color = LocalPalette.current.fg2, maxLines = 1) }, Modifier.fillMaxWidth()) { m, c ->
        val pl = m.first().measure(c.copy(minWidth = 0))
        val thumb = 28.dp.roundToPx()
        val x = thumb / 2 + (c.maxWidth - thumb) * stop / count.coerceAtLeast(1)
        layout(c.maxWidth, pl.height) { pl.place((x - pl.width / 2).coerceIn(0, (c.maxWidth - pl.width).coerceAtLeast(0)), 0) }
    }

/** A one-line text field, an exercise name by default. */
@Composable
fun NameField(name: String, placeholder: String = "Name, e.g. Face pull", max: Int = 40, onChange: (String) -> Unit) {
    val p = LocalPalette.current
    Box(
        Modifier.fillMaxWidth().height(52.dp).clip(RoundedCornerShape(Radius.md)).background(p.fill).padding(horizontal = Space.lg),
        contentAlignment = Alignment.CenterStart,
    ) {
        if (name.isEmpty()) Txt(placeholder, Type.body, color = p.fg3)
        BasicTextField(
            name, { onChange(it.take(max)) }, Modifier.fillMaxWidth(),
            textStyle = Type.body.copy(color = p.fg), singleLine = true, cursorBrush = SolidColor(p.accent),
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
        )
    }
}

/** Tappable (label, exercise name) rows under a name or search field, each with a chevron as the exercise list's rows have. */
@Composable
private fun Suggestions(items: List<Pair<String, String>>, onPick: (String) -> Unit) {
    if (items.isNotEmpty()) Group {
        items.forEachIndexed { i, (label, name) ->
            GroupRow(first = i == 0, onClick = { onPick(name) }) {
                Txt(label, Type.body, Modifier.weight(1f), maxLines = 2)
                Icon(Icons.chevronRight, LocalPalette.current.fg3, 16.dp)
            }
        }
    }
}

/** Cancel beside a primary [action], for a sheet's confirm step; red when [destructive]. */
@Composable
fun CancelOr(action: String, onCancel: () -> Unit, destructive: Boolean = false, onAction: () -> Unit) =
    PillPair("Cancel", onCancel, action, onAction, destructive = destructive)

/**
 * A [secondary] pill beside a [primary] one, each half the width, while both labels fit on one line there; otherwise stacked,
 * each full width, the primary on top. [destructive] makes the primary red, [danger] the secondary's label. [icon] leads the
 * secondary's label, [enabled] is the primary's, [onSurface] is false for a pair on a page rather than a sheet, [gap] between them.
 */
@Composable
fun PillPair(
    secondary: String, onSecondary: () -> Unit, primary: String, onPrimary: () -> Unit, destructive: Boolean = false, danger: Boolean = false,
    icon: ImageVector? = null, enabled: Boolean = true, onSurface: Boolean = true, gap: Dp = Space.md,
) =
    androidx.compose.ui.layout.Layout({
        PillButton(secondary, onSecondary, onSurface = onSurface, danger = danger, icon = icon)
        PillButton(primary, onPrimary, primary = true, destructive = destructive, enabled = enabled)
    }, Modifier.fillMaxWidth()) { (second, first), c ->
        val gap = gap.roundToPx()
        val half = (c.maxWidth - gap) / 2
        if (second.maxIntrinsicWidth(Constraints.Infinity) <= half && first.maxIntrinsicWidth(Constraints.Infinity) <= half) {
            val l = second.measure(Constraints.fixedWidth(half))
            val r = first.measure(Constraints.fixedWidth(c.maxWidth - gap - half))
            layout(c.maxWidth, maxOf(l.height, r.height)) { l.placeRelative(0, 0); r.placeRelative(half + gap, 0) }
        } else {
            val top = first.measure(Constraints.fixedWidth(c.maxWidth))
            val under = second.measure(Constraints.fixedWidth(c.maxWidth))
            layout(c.maxWidth, top.height + gap + under.height) { top.placeRelative(0, 0); under.placeRelative(0, top.height + gap) }
        }
    }

@Composable
fun ColumnScope.SheetContent(
    s: SheetState, state: AppState, update: (SheetState) -> Unit, onDismiss: () -> Unit, onConfirm: (SheetState) -> Unit,
    onPickTime: (SheetState.AddMeal) -> Unit = {}, onPickEnd: (SheetState.CardioStop) -> Unit = {},
    onPhoto: (camera: Boolean, meal: dev.gzclp.tracker.food.Meal?) -> Unit = { _, _ -> },
    onScan: () -> Unit = {},
    onPickStart: (SheetState.CardioStop) -> Unit = {}, onActivity: (SheetState.CardioStop) -> Unit = {},
    onPickSessionEnd: (SheetState.SessionTime) -> Unit = {}, onPickSessionStart: (SheetState.SessionTime) -> Unit = {},
) {
    when (s) {
        is SheetState.Weight -> {
            if (s.starting) SheetTitle("Starting weight for ${s.ex.name.lowercase()}", s.ex.detail())
            else SheetTitle("${s.ex.name} weight", s.ex.detail())
            Stepper(s.weight.toString(), { update(s.copy(weight = (s.weight - 5).coerceAtLeast(0))) }, { update(s.copy(weight = s.weight + 5)) }, unit = "lb", label = "${s.ex.name.lowercase()} weight")
            PillButton(
                if (s.starting) "Save and continue" else "Save ${Fmt.lb(s.weight)}", { onConfirm(s) }, Modifier.fillMaxWidth(),
                primary = true, enabled = s.starting || s.weight != s.ex.weight,
            )
        }
        is SheetState.FiveRm -> {
            SheetTitle("New 5RM for ${s.ex.name.lowercase()}", "${s.ex.name} missed 10×1+. It restarts at 5×3+ with 85% of this 5RM: ${Fmt.lb(dev.gzclp.tracker.engine.Progression.t1FromFiveRm(s.fiveRm))}.")
            Stepper(s.fiveRm.toString(), { update(s.copy(fiveRm = (s.fiveRm - 5).coerceAtLeast(5))) }, { update(s.copy(fiveRm = s.fiveRm + 5)) }, unit = "lb", label = "5RM")
            PillButton("End workout", { onConfirm(s) }, Modifier.fillMaxWidth(), primary = true)
        }
        is SheetState.EndConfirm -> {
            SheetTitle(
                "End workout?",
                "${s.unlogged} ${if (s.unlogged == 1) "set" else "sets"} not logged",
            )
            PillPair("Resume workout", onDismiss, "End workout", { onConfirm(s) })
        }
        is SheetState.BodyWeight -> {
            val p = LocalPalette.current
            val haptic = LocalHapticFeedback.current
            SheetTitle(if (s.id == null) "Log weight" else "Edit weigh-in", null)
            WeighInNumber(s.lb) { lb -> update(s.copy(typed = lb)) }
            StepSlider(
                s.stop, s.scale.count,
                onStop = {
                    if (it != s.stop) haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                    update(s.copy(stop = it, typed = null))
                },
                description = "Weight",
                from = s.scale.start.takeIf { s.scale.centered },
            )
            if (s.scale.centered) SliderTickLabel(s.scale.start, s.scale.count, "${if (s.id == null) "Last" else "Was"} ${Fmt.tenths(s.scale.lb(s.scale.start))}")
            Row(verticalAlignment = Alignment.CenterVertically) {
                MiniStep(Icons.chevronLeft, "Day before") { update(s.copy(at = s.at.minusDays(1))) }
                Txt(Fmt.weighInTime(s.at, s.today), Type.body.tabular(), Modifier.weight(1f), align = TextAlign.Center)
                MiniStep(Icons.chevronRight, "Day after", enabled = s.at.toLocalDate() < s.today) { update(s.copy(at = s.at.plusDays(1))) }
            }
            val save = "Save ${Fmt.lb(s.lb)}"
            if (s.id == null) PillButton(save, { haptic.performHapticFeedback(HapticFeedbackType.LongPress); onConfirm(s) }, Modifier.fillMaxWidth(), primary = true)
            else PillPair("Delete weigh-in", { onConfirm(s.copy(delete = true)) }, save, { haptic.performHapticFeedback(HapticFeedbackType.LongPress); onConfirm(s) }, danger = true)
        }
        is SheetState.Meal -> when {
            s.delete -> {
                val n = s.meal.photos.size
                SheetTitle("Delete this meal?", if (n == 1) "Its photo is deleted from this phone and cannot be recovered." else "Its $n photos are deleted from this phone and cannot be recovered.")
                CancelOr("Delete meal", { update(s.copy(delete = false)) }, destructive = true) { onConfirm(s) }
            }
            s.remove != null -> {
                SheetTitle("Remove this photo?", "It is deleted from this phone and cannot be recovered. The meal keeps its other photos.")
                CancelOr("Remove photo", { update(s.copy(remove = null)) }, destructive = true) { onConfirm(s) }
            }
            else -> MealSheet(
                s.meal, s.today, { update(s.copy(delete = true)) }, onDismiss,
                onAddPhoto = { camera, meal -> onPhoto(camera, meal) }, onRemovePhoto = { meal, photo -> update(s.copy(meal = meal, remove = photo)) },
            )
        }
        is SheetState.Scan -> ScanSheet(s, update, onDismiss, onConfirm, onScan, { onPhoto(true, null) })
        is SheetState.Scanned -> ScannedSheet(s, update, onDismiss, onConfirm)
        is SheetState.AddMeal -> {
            SheetTitle("Add meal", s.note)
            AddMealSheet(s, { onPickTime(s) }, update, { onPhoto(s.camera, null) }) { onConfirm(s) }
        }
        is SheetState.CardioStop -> {
            val n = s.run.name
            // Lowercase reads naturally ("Save running session") but would mangle an acronym like HIIT.
            SheetTitle(
                when {
                    s.now == null -> "Save " + (if (n.drop(1).any(Char::isUpperCase)) n else n.lowercase()) + " session"
                    s.run.id.isEmpty() -> "Log past session"
                    else -> "Edit session"
                },
                null,
            )
            CardioStopSheet(s, state, update, { onPickEnd(s) }, { onPickStart(s) }, { onActivity(s) }) { onConfirm(s) }
        }
        is SheetState.SessionTime -> {
            SheetTitle("Duration", Fmt.minutes(s.durationSec))
            val p = LocalPalette.current
            Column(verticalArrangement = Arrangement.spacedBy(Space.sm)) {
                Row(Modifier.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                    Txt("Start", Type.body, Modifier.weight(1f))
                    Pressable({ onPickSessionStart(s) }, Modifier.heightIn(min = 44.dp), label = "Change start time") {
                        Txt(Fmt.time(s.startedAt), Type.headline.tabular(), color = p.accent)
                    }
                }
                Row(Modifier.heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                    Txt("End", Type.body, Modifier.weight(1f))
                    Pressable({ onPickSessionEnd(s) }, Modifier.heightIn(min = 44.dp), label = "Change end time") {
                        Txt(Fmt.time(s.end), Type.headline.tabular(), color = p.accent)
                    }
                    Txt(Fmt.dayAfter(s.startedAt, s.end), Type.body, color = p.fg2)
                }
            }
            PillButton("Save duration", { onConfirm(s) }, Modifier.fillMaxWidth(), primary = true, enabled = s.ok)
        }
        is SheetState.TopFinish -> {
            val p = LocalPalette.current
            val haptic = LocalHapticFeedback.current
            val step = Commands.TOP_DURATION_STEP_SEC
            SheetTitle("How long?", s.unlogged)
            Txt(Fmt.minutes(s.durationSec), Type.title1)
            Column {
                // Stop 0 is one step, the shortest a session gets; the tick stays on the estimate.
                StepSlider(
                    (s.durationSec / step).toInt() - 1, (s.maxSec / step).toInt() - 1,
                    onStop = {
                        if ((it + 1) * step != s.durationSec) haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        update(s.copy(durationSec = (it + 1) * step))
                    },
                    description = "Duration",
                    from = (s.estimateSec / step).toInt() - 1,
                )
                Row {
                    Txt(Fmt.minutes(step), Type.caption, Modifier.weight(1f), p.fg2)
                    Txt(Fmt.minutes(s.maxSec), Type.caption, color = p.fg2)
                }
            }
            PillButton("Save workout", { onConfirm(s) }, Modifier.fillMaxWidth(), primary = true)
        }
        is SheetState.CardioDiscard -> {
            val finished = s.run.id in state.cardio
            SheetTitle(if (finished) "Delete this session?" else "Discard this session?", null)
            CancelOr(if (finished) "Delete session" else "Discard session", onDismiss, destructive = true) { onConfirm(s) }
        }
        is SheetState.Delete -> {
            SheetTitle(
                when (val t = s.target) {
                    is Deletion.Workout -> "Delete this workout?"
                    is Deletion.Exercise -> "Delete ${state.name(t.exercise)} from this workout?"
                    is Deletion.Cardio -> "Delete this session?"
                    is Deletion.WeighIn -> "Delete this weigh-in?"
                },
                null,
            )
            CancelOr(
                when (s.target) {
                    is Deletion.Workout -> "Delete workout"
                    is Deletion.Exercise -> "Delete exercise"
                    is Deletion.Cardio -> "Delete session"
                    is Deletion.WeighIn -> "Delete weigh-in"
                },
                onDismiss, destructive = true,
            ) { onConfirm(s) }
        }
        is SheetState.AddExercise -> {
            SheetTitle("Add to ${s.day.title}", null)
            NameField(s.name) { update(s.copy(name = it)) }
            val q = s.name.trim()
            val matches = state.moves.values.filter { q.isNotEmpty() && it.name.contains(q, ignoreCase = true) && !it.name.equals(q, ignoreCase = true) }
            Suggestions(matches.take(4).map { it.name to it.name }) { onConfirm(s.copy(name = it)) }
            PillButton(if (q.isEmpty()) "Add exercise" else "Add $q", { onConfirm(s) }, Modifier.fillMaxWidth(), primary = true, enabled = q.isNotEmpty())
        }
        is SheetState.NewSplit -> {
            val p = LocalPalette.current
            SheetTitle("Start from", null)
            Group {
                Programs.all.filter { !it.gzclp }.forEachIndexed { i, prog ->
                    GroupRow(first = i == 0, onClick = { onConfirm(s.copy(from = prog.id)) }) {
                        Txt(prog.name, Type.body, Modifier.weight(1f), maxLines = 2)
                        Txt("${prog.days.size} days", Type.body, color = p.fg2)
                    }
                }
            }
            PillButton("Cancel", onDismiss, Modifier.fillMaxWidth(), onSurface = true)
        }
        is SheetState.SplitName -> {
            SheetTitle(if (s.add) "Add day" else if (s.day != null) "Rename day" else "Rename split", null)
            NameField(s.name, if (s.day == null && !s.add) "Name, e.g. My PPL" else "Name, e.g. Push A", Commands.SPLIT_NAME_MAX) { update(s.copy(name = it)) }
            PillButton(if (s.add) "Add day" else "Save name", { onConfirm(s) }, Modifier.fillMaxWidth(), primary = true, enabled = s.name.isNotBlank())
        }
        is SheetState.SplitWave -> {
            val w = s.wave
            val unit = if (s.ex in Catalog.hold) "seconds" else "reps"
            SheetTitle(s.title, null)
            Group {
                GroupRow(first = true) {
                    Txt("Sets", Type.body, Modifier.weight(1f))
                    MiniStep(Icons.minus, "Fewer sets", enabled = w.sets > Wave.SETS.first) { update(s.copy(wave = w.copy(sets = w.sets - 1))) }
                    Txt("${w.sets}", Type.body.tabular(), Modifier.width(56.dp), align = TextAlign.Center)
                    MiniStep(Icons.plus, "More sets", enabled = w.sets < Wave.SETS.last) { update(s.copy(wave = w.copy(sets = w.sets + 1))) }
                }
                w.reps.forEachIndexed { i, r ->
                    fun set(v: Int) = update(s.copy(wave = w.copy(reps = w.reps.toMutableList().also { it[i] = v.coerceIn(Wave.REPS) })))
                    GroupRow(first = false) {
                        Txt("Week ${i + 1}", Type.body, Modifier.weight(1f))
                        MiniStep(Icons.minus, "Fewer week ${i + 1} $unit", enabled = r > Wave.REPS.first) { set(r - 1) }
                        Txt("$r", Type.body.tabular(), Modifier.width(56.dp), align = TextAlign.Center)
                        MiniStep(Icons.plus, "More week ${i + 1} $unit", enabled = r < Wave.REPS.last) { set(r + 1) }
                    }
                }
            }
            PillButton(if (s.ex == null) "Apply to all exercises" else "Save $unit", { onConfirm(s) }, Modifier.fillMaxWidth(), primary = true)
        }
        is SheetState.DeleteSplit -> {
            val split = state.customPrograms[s.split]
            val day = s.day?.let { split?.day(it) }
            SheetTitle(
                "Delete ${day?.title ?: split?.name}?",
                // Deleting the split in use hands the workout to its preset; say which.
                if (s.day == null && state.programId == s.split) split?.from?.let { "${Programs.of(it).name} takes over." } else null,
            )
            CancelOr(if (s.day == null) "Delete split" else "Delete day", onDismiss, destructive = true) { onConfirm(s) }
        }
        is SheetState.StretchName -> {
            SheetTitle(if (s.routine == null) "New routine" else "Rename routine", null)
            NameField(s.name, "Name, e.g. Morning", Commands.SPLIT_NAME_MAX) { update(s.copy(name = it)) }
            PillButton(if (s.routine == null) "Create routine" else "Save name", { onConfirm(s) }, Modifier.fillMaxWidth(), primary = true, enabled = s.name.isNotBlank())
        }
        is SheetState.StretchHold -> {
            val move = state.customStretches[s.routine]?.moves?.getOrNull(s.index) ?: return
            val p = LocalPalette.current
            SheetTitle(move.name, null)
            Box(Modifier.fillMaxWidth().height(180.dp).clip(RoundedCornerShape(Radius.md)).background(p.bg)) {
                FormView(Motions.of(move), Modifier.fillMaxSize(), focus = move.focus, still = 1f)
            }
            val hold = StretchRoutines.HOLD_SEC
            Stepper(
                "${s.sec}",
                { update(s.copy(sec = (s.sec - StretchRoutines.HOLD_STEP).coerceAtLeast(hold.first))) },
                { update(s.copy(sec = (s.sec + StretchRoutines.HOLD_STEP).coerceAtMost(hold.last))) },
                unit = "sec", repeat = true, label = "hold time",
            )
            PillButton("Save hold", { onConfirm(s) }, Modifier.fillMaxWidth(), primary = true)
        }
        is SheetState.AddStretchMove -> {
            val p = LocalPalette.current
            SheetTitle("Add move", null)
            Group(Modifier.heightIn(max = 440.dp).verticalScroll(rememberScrollState())) {
                StretchMoves.ALL.forEachIndexed { i, move ->
                    GroupRow(first = i == 0, onClick = { onConfirm(s.copy(move = move.id)) }) {
                        MoveThumb(move)
                        Spacer(Modifier.width(Space.sm))
                        Column(Modifier.weight(1f)) {
                            Txt(move.name, Type.body, maxLines = 2)
                            Txt(move.targetArea.displayName, Type.footnote, color = p.fg2)
                        }
                        Txt("${move.holdSec} sec", Type.body.tabular(), Modifier.padding(start = Space.sm), p.fg2)
                    }
                }
            }
            PillButton("Cancel", onDismiss, Modifier.fillMaxWidth(), onSurface = true)
        }
        is SheetState.DeleteStretchRoutine -> {
            SheetTitle("Delete ${state.customStretches[s.routine]?.name}?", null)
            CancelOr("Delete routine", onDismiss, destructive = true) { onConfirm(s) }
        }
        is SheetState.Swap -> if (s.create) {
            val q = s.name.trim()
            SheetTitle("Create \u201c$q\u201d?", "Adds it as a new exercise and swaps it in for this workout.")
            CancelOr("Create", { update(s.copy(create = false)) }) { onConfirm(s) }
        } else {
            val original = state.name(s.ex.swappedFrom ?: s.ex.id)
            SheetTitle("Swap ${s.ex.name.lowercase()}", "For this workout only")
            SearchField(s.name, { update(s.copy(name = it.take(40))) })
            val q = s.name.trim()
            val back = if (s.ex.swappedFrom != null && q.isEmpty()) listOf("Back to $original" to original) else emptyList()
            val matches = state.moves.values.map { it.name }.filter {
                q.isNotEmpty() && it.contains(q, ignoreCase = true) && !it.equals(q, ignoreCase = true) && Commands.swap(state, s.ex, it).isNotEmpty()
            }
            val picks = back + matches.take(4).map { it to it }
            Suggestions(picks) { onConfirm(s.copy(name = it)) }
            val events = Commands.swap(state, s.ex, q)
            val creates = events.any { it is ExerciseDefine }
            PillButton(
                when { q.isEmpty() -> "Swap exercise"; creates -> "Create \u201c$q\u201d"; else -> "Swap for $q" },
                { if (creates) update(s.copy(create = true)) else onConfirm(s) },
                Modifier.fillMaxWidth(), primary = !creates || picks.isEmpty(), enabled = events.isNotEmpty(), onSurface = true,
            )
        }
    }
}

/**
 * The weigh-in readout. A tap selects it for typing and Done sets the typed weight; a slider move resets it to the
 * slider's weight.
 */
@Composable
private fun WeighInNumber(lb: Double, onSet: (Double) -> Unit) {
    val p = LocalPalette.current
    val focus = LocalFocusManager.current
    val shown = Fmt.tenths(lb)
    var edit by remember(lb) { mutableStateOf<TextFieldValue?>(null) }
    var bad by remember(lb) { mutableStateOf(false) }
    // The tap that focuses the field also drops a caret; the first selection after focus is widened back to all.
    var selectAll by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
        BasicTextField(
            edit ?: TextFieldValue(shown, TextRange(shown.length)),
            { v ->
                val text = v.text.filter { it.isDigit() || it == '.' || it == ',' }.take(6)
                edit = if (selectAll && text == shown) v.copy(selection = TextRange(0, text.length)) else v.copy(text = text)
                selectAll = false
                bad = false
            },
            Modifier.alignByBaseline().width(IntrinsicSize.Min).widthIn(min = 40.dp)
                .onFocusChanged {
                    edit = if (it.isFocused) TextFieldValue(shown, TextRange(0, shown.length)) else null
                    selectAll = it.isFocused
                }
                .semantics { contentDescription = "Weight in pounds" },
            textStyle = Type.display.fixed().copy(color = if (bad) p.red else p.fg),
            singleLine = true, cursorBrush = SolidColor(p.accent),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = {
                val typed = (edit?.text ?: shown).replace(',', '.').toDoubleOrNull()?.let { Math.round(it * 10) / 10.0 }
                if (typed == null || typed !in Commands.BODY_WEIGHT_RANGE) bad = true else {
                    focus.clearFocus()
                    onSet(typed)
                }
            }),
        )
        Txt(" lb", Type.title3, Modifier.alignByBaseline(), p.fg2)
    }
}
