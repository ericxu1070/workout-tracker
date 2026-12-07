package dev.gzclp.tracker.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Scheme
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Muscle
import dev.gzclp.tracker.log.Muscles
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Exercise
import dev.gzclp.tracker.log.SetKey
import dev.gzclp.tracker.log.mondayOf
import dev.gzclp.tracker.log.done
import dev.gzclp.tracker.log.holdRecord
import dev.gzclp.tracker.ui.Type.tabular
import java.time.Duration
import java.time.LocalDate
import java.time.OffsetDateTime

/**
 * Muscle groups for weekly volume tracking.
 * Default target: 10 sets per group per week.
 */
enum class MuscleGroup(val label: String, val targetSets: Int = 10) {
    Chest("Chest", 10),
    Pull("Pull", 10),
    Shoulders("Shoulders", 10),
    Legs("Legs", 10),
    Arms("Arms", 10),
    Core("Core", 10);

    companion object {
        /**
         * By the muscle an exercise trains first ([Muscles.of]), so the catalog has one table of what each move works; rear delts
         * count with the back they are trained beside, and a custom exercise whose id names no muscle is Pull.
         */
        fun of(exerciseId: String): MuscleGroup = when (Muscles.of(exerciseId)?.primary?.first()) {
            Muscle.CHEST -> Chest
            Muscle.SHOULDERS -> Shoulders
            Muscle.BICEPS, Muscle.TRICEPS, Muscle.FOREARMS -> Arms
            Muscle.ABS, Muscle.OBLIQUES -> Core
            Muscle.QUADS, Muscle.GLUTES, Muscle.HAMSTRINGS, Muscle.ADDUCTORS, Muscle.CALVES -> Legs
            else -> Pull
        }
    }
}

/** Counts completed sets for the Monday-Sunday week containing [date]; a top-sets line counts every set of its exercise. */
fun AppState.weeklyMuscleGroupSets(date: LocalDate = LocalDate.now()): Map<MuscleGroup, Int> {
    val monday = mondayOf(date)
    val sunday = monday.plusDays(6)
    val counts = MuscleGroup.entries.associateWith { 0 }.toMutableMap()
    for (s in sessions) {
        val d = s.startedAt.toLocalDate()
        if (d in monday..sunday) {
            for (set in s.sets) {
                if (set.done) {
                    val group = MuscleGroup.of(set.exercise)
                    counts[group] = (counts[group] ?: 0) + (set.sets ?: 1)
                }
            }
        }
    }
    active?.let { a ->
        if (a.startedAt.toLocalDate() in monday..sunday) {
            for (set in a.sets.values) {
                if (set.event.done) {
                    val group = MuscleGroup.of(set.event.exercise)
                    counts[group] = (counts[group] ?: 0) + (set.event.sets ?: 1)
                }
            }
        }
    }
    return counts
}

/** Exercises logged in past sessions, newest first. */
fun recentExercises(state: AppState, limit: Int = 8): List<String> =
    state.sessions.asReversed()
        .flatMap { s -> s.sets.map { it.exercise } }
        .distinct()
        .take(limit)

/** State of an exercise in an open session. */
data class OpenExercise(
    val exercise: Exercise,
    val targetWeight: Int,
    val targetReps: Int,
    val setsCount: Int,
    val isMatchingProgramSlot: Boolean,
)

/** In-memory coordinator for the active open session. */
object OpenSessionManager {
    var isActive by mutableStateOf(false)
    var isBlank by mutableStateOf(false)
    val exercises = mutableStateListOf<OpenExercise>()
    var showCountSheet by mutableStateOf(false)
    /** The logged session these exercises belong to; null between [start] and the session_start landing. */
    private var sessionId: String? = null

    fun start(fromToday: Boolean, state: AppState, onStartWorkout: () -> Unit) {
        isActive = true
        sessionId = null
        isBlank = !fromToday
        exercises.clear()
        showCountSheet = false
        if (fromToday) {
            val dayExercises = state.exercises(state.nextDay)
            for (ex in dayExercises) {
                val reps = ex.scheme.reps
                val weight = ex.weight ?: Commands.suggestWeight(state, ex.id, reps)
                exercises.add(OpenExercise(ex, weight, reps, ex.scheme.sets, isMatchingProgramSlot = true))
            }
        }
        onStartWorkout()
    }

    fun addExercise(state: AppState, exerciseId: String) {
        if (exercises.any { it.exercise.id == exerciseId }) return
        val matchingSlot = state.exercises(state.nextDay).firstOrNull { it.id == exerciseId }
        val reps = matchingSlot?.scheme?.reps ?: if (exerciseId in Catalog.hold) 30 else 10
        val weight = matchingSlot?.weight ?: Commands.suggestWeight(state, exerciseId, reps)
        val ex = matchingSlot?.copy(weight = weight) ?: Exercise(
            id = exerciseId,
            name = state.name(exerciseId),
            tier = Tier.CUSTOM,
            scheme = Scheme(3, reps, false),
            weight = weight,
        )
        exercises.add(OpenExercise(ex, weight, reps, matchingSlot?.scheme?.sets ?: 3, isMatchingProgramSlot = matchingSlot != null))
    }

    /** Binds to the open session in the log, rebuilding the cards from its logged sets after a restart or a stale start. */
    fun attach(state: AppState) {
        val a = state.active?.takeIf { it.open } ?: return
        if (isActive && sessionId == a.id) return
        if (!isActive || sessionId != null) {
            exercises.clear()
            isBlank = true
            showCountSheet = false
        }
        isActive = true
        sessionId = a.id
        a.sets.keys.groupBy { it.exercise }.forEach { (id, keys) ->
            addExercise(state, id)
            val i = exercises.indexOfFirst { it.exercise.id == id }
            if (i >= 0) exercises[i] = exercises[i].copy(setsCount = maxOf(exercises[i].setsCount, keys.maxOf { it.setIndex }))
        }
    }

    fun removeExercise(exerciseId: String) {
        exercises.removeAll { it.exercise.id == exerciseId }
    }

    fun updateReps(state: AppState, exerciseId: String, newReps: Int) {
        val idx = exercises.indexOfFirst { it.exercise.id == exerciseId }
        if (idx < 0) return
        val current = exercises[idx]
        val clampedReps = newReps.coerceIn(1, if (exerciseId in Catalog.hold) Commands.QUICK_SECONDS.last else 50)
        val newWeight = Commands.suggestWeight(state, exerciseId, clampedReps)
        val updatedEx = current.exercise.copy(
            scheme = current.exercise.scheme.copy(reps = clampedReps),
            weight = newWeight,
        )
        exercises[idx] = current.copy(
            exercise = updatedEx,
            targetReps = clampedReps,
            targetWeight = newWeight,
        )
    }

    fun updateWeight(exerciseId: String, newWeight: Int) {
        val idx = exercises.indexOfFirst { it.exercise.id == exerciseId }
        if (idx < 0) return
        val current = exercises[idx]
        val clampedWeight = newWeight.coerceAtLeast(0)
        val updatedEx = current.exercise.copy(weight = clampedWeight)
        exercises[idx] = current.copy(
            exercise = updatedEx,
            targetWeight = clampedWeight,
        )
    }

    fun addSet(exerciseId: String) {
        val idx = exercises.indexOfFirst { it.exercise.id == exerciseId }
        if (idx < 0) return
        val current = exercises[idx]
        exercises[idx] = current.copy(setsCount = current.setsCount + 1)
    }

    fun removeSet(exerciseId: String) {
        val idx = exercises.indexOfFirst { it.exercise.id == exerciseId }
        if (idx < 0) return
        val current = exercises[idx]
        if (current.setsCount > 1) {
            exercises[idx] = current.copy(setsCount = current.setsCount - 1)
        }
    }

    fun reset() {
        isActive = false
        sessionId = null
        isBlank = false
        exercises.clear()
        showCountSheet = false
    }
}

/** Each group's bar and target tick as fractions of one scale, the largest count or target, so a group past its target runs past its tick. */
fun volumeBars(counts: Map<MuscleGroup, Int>, targets: Map<MuscleGroup, Int>): Map<MuscleGroup, Pair<Float, Float>> {
    val scale = counts.keys.maxOfOrNull { maxOf(counts[it] ?: 0, targets[it] ?: it.targetSets) }?.coerceAtLeast(1)?.toFloat() ?: 1f
    return counts.mapValues { (g, n) -> (n / scale).coerceIn(0f, 1f) to ((targets[g] ?: g.targetSets) / scale).coerceIn(0f, 1f) }
}

/**
 * Sets per muscle group in the week of [date] against each group's target ("8 of 10"); groups at 0 are left out, and nothing shows at all 0.
 * Bars share one scale ([volumeBars]), with a 2dp tick at each group's target.
 */
@Composable
fun WeeklyVolumeSection(
    state: AppState,
    modifier: Modifier = Modifier,
    targets: Map<MuscleGroup, Int> = emptyMap(),
    date: java.time.LocalDate = java.time.LocalDate.now(),
) {
    val p = LocalPalette.current
    val counts = state.weeklyMuscleGroupSets(date)
    val groups = MuscleGroup.entries.filter { (counts[it] ?: 0) > 0 }
    if (groups.isEmpty()) return
    val bars = volumeBars(groups.associateWith { counts[it] ?: 0 }, targets)
    GroupHeader("Sets by muscle group")
    Group(modifier) {
        groups.forEachIndexed { i, group ->
            val done = counts[group] ?: 0
            val target = targets[group] ?: group.targetSets
            val (frac, tick) = bars.getValue(group)
            GroupRow(first = i == 0) {
                Column(Modifier.fillMaxWidth().padding(vertical = Space.xs)) {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Txt(group.label, Type.body, Modifier.weight(1f))
                        Txt("$done of $target", Type.subhead.tabular(), color = p.fg2)
                    }
                    Spacer(Modifier.height(Space.xs))
                    Box(
                        Modifier.fillMaxWidth().height(6.dp)
                            .drawWithContent {
                                drawContent()
                                val w = 2.dp.toPx()
                                drawRect(p.fg, Offset((size.width * tick - w).coerceAtLeast(0f), 0f), Size(w, size.height))
                            }
                            .clip(RoundedCornerShape(3.dp))
                            .background(p.separator),
                    ) {
                        Box(
                            Modifier.fillMaxHeight().fillMaxWidth(frac)
                                .clip(RoundedCornerShape(3.dp))
                                .background(p.fg2),
                        )
                    }
                }
            }
        }
    }
}

/** Sheet asking to start blank or from today's scheduled day. */
@Composable
fun OpenSessionStartSheet(
    state: AppState,
    onStartFromToday: () -> Unit,
    onStartBlank: () -> Unit,
    onDismiss: () -> Unit,
) {
    SheetTitle("Open workout", null)
    PillButton("Start ${state.nextDay.title}", onStartFromToday, Modifier.fillMaxWidth(), primary = true, icon = Icons.dumbbell)
    PillButton("Start blank", onStartBlank, Modifier.fillMaxWidth(), onSurface = true, icon = Icons.plus)
    PillButton("Cancel", onDismiss, Modifier.fillMaxWidth(), onSurface = true)
}

/** Sheet shown when a session with logged sets finishes: "Count toward your program?" */
@Composable
fun OpenSessionCountSheet(
    onYes: () -> Unit,
    onNo: () -> Unit,
) {
    SheetTitle("Count toward your program?", null)
    PillPair("Leave out of program", onNo, "Count toward program", onYes)
}

/** Sheet for adding an exercise from recents or searching the catalog. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun AddExerciseSheet(
    state: AppState,
    onSelect: (String) -> Unit,
    onDismiss: () -> Unit,
    title: String = "Add exercise",
    onCreate: ((name: String) -> Unit)? = null,
    exclude: Set<String> = emptySet(),
) {
    val p = LocalPalette.current
    var query by remember { mutableStateOf("") }
    val recents = remember(state, exclude) { recentExercises(state).filter { it !in exclude } }
    val allMoves = state.moves.values.filter { it.id !in exclude }
    val filtered = remember(query, allMoves) {
        if (query.isBlank()) allMoves else allMoves.filter { matches(query, it.name, it.id) }
    }

    Column(
        Modifier.fillMaxWidth().heightIn(max = 500.dp),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Txt(title, Type.title2, Modifier.weight(1f))
            SmallPill("Close", onDismiss)
        }
        Spacer(Modifier.height(Space.md))

        SearchField(query, { query = it })

        Spacer(Modifier.height(Space.md))

        Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
            if (recents.isNotEmpty() && query.isBlank()) {
                Txt("Recent exercises", Type.footnote, color = p.fg2)
                Spacer(Modifier.height(Space.sm))
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(Space.sm),
                    verticalArrangement = Arrangement.spacedBy(Space.sm),
                ) {
                    recents.forEach { id ->
                        val name = state.name(id)
                        Pressable(
                            onClick = { onSelect(id) },
                            modifier = Modifier.clip(RoundedCornerShape(Radius.md)).background(p.fill).padding(horizontal = Space.md, vertical = Space.sm),
                        ) {
                            Txt(name, Type.subhead, color = p.accent)
                        }
                    }
                }
                Spacer(Modifier.height(Space.lg))
            }

            // With [onCreate], a name no exercise has can be added as a new one.
            val typed = query.trim().replace(Regex("\\s+"), " ")
            if (onCreate != null && typed.isNotEmpty() && allMoves.none { it.name.equals(typed, ignoreCase = true) }) {
                Group {
                    GroupRow(first = true, onClick = { onCreate(typed) }) {
                        Icon(Icons.plus, p.accent, 20.dp)
                        Spacer(Modifier.width(Space.md))
                        Txt("Add \u201c$typed\u201d", Type.headline, Modifier.weight(1f), p.accent, maxLines = 1)
                    }
                }
                Spacer(Modifier.height(Space.lg))
            }
            Txt("All exercises", Type.footnote, color = p.fg2)
            Spacer(Modifier.height(Space.sm))
            Group {
                filtered.forEachIndexed { i, move ->
                    GroupRow(first = i == 0, onClick = { onSelect(move.id) }) {
                        Column(Modifier.weight(1f)) {
                            Txt(move.name, Type.headline)
                            Txt(MuscleGroup.of(move.id).label, Type.footnote, color = p.fg2)
                        }
                        Icon(Icons.chevronRight, p.fg3, 16.dp)
                    }
                }
            }
        }
    }
}

/** The active Open Session screen. */
@Composable
fun OpenSessionScreen(
    state: AppState,
    now: OffsetDateTime,
    onLog: (Exercise, Int, Int, Int, Double?, Int?) -> Unit,
    onClear: (Exercise, Int) -> Unit,
    onFinish: (Boolean) -> Unit,
    rest: RestUi? = null,
    onSkipRest: () -> Unit = {},
) {
    val p = LocalPalette.current
    val a = state.active
    var showAddExercise by remember { mutableStateOf(false) }
    // Finish stays quiet until a set is logged; a session with nothing logged ends without asking whether it counts.
    val anyLogged = a?.sets.orEmpty().isNotEmpty()

    ScreenFrame(bottom = {
        BottomBar {
            RestOr(rest, onSkipRest) { PillButton(
                "Finish workout",
                onClick = { if (anyLogged) OpenSessionManager.showCountSheet = true else onFinish(false) },
                modifier = it,
                primary = anyLogged,
            ) }
        }
    }) {
        Spacer(Modifier.height(Space.xxl))
        Txt("Open workout", Type.largeTitle)
        val elapsed = if (a != null) Duration.between(a.startedAt, now).seconds else 0L
        Txt(Fmt.clock(elapsed) + " elapsed", Type.subhead.tabular(), color = p.fg2)

        if (OpenSessionManager.exercises.isEmpty()) {
            Spacer(Modifier.height(Space.xxl))
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(Radius.lg)).background(p.card).padding(Space.xl),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Txt("No exercises added yet", Type.headline)
                Spacer(Modifier.height(Space.lg))
                PillButton("Add exercise", { showAddExercise = true }, primary = true)
            }
        } else {
            val logged = a?.sets.orEmpty()
            val next = OpenSessionManager.exercises.firstNotNullOfOrNull { o ->
                (1..o.setsCount).map { SetKey(o.exercise.id, o.exercise.tier, it) }.firstOrNull { it !in logged }
            }
            OpenSessionManager.exercises.forEach { openEx ->
                Spacer(Modifier.height(Space.x3))
                OpenExerciseCard(
                    state = state,
                    openEx = openEx,
                    next = next,
                    onLog = onLog,
                    onClear = onClear,
                    onUpdateReps = { newReps -> OpenSessionManager.updateReps(state, openEx.exercise.id, newReps) },
                    onUpdateWeight = { newWeight -> OpenSessionManager.updateWeight(openEx.exercise.id, newWeight) },
                    onAddSet = { OpenSessionManager.addSet(openEx.exercise.id) },
                    onRemoveSet = { OpenSessionManager.removeSet(openEx.exercise.id) },
                    onRemoveExercise = { OpenSessionManager.removeExercise(openEx.exercise.id) },
                )
            }
            Spacer(Modifier.height(Space.x3))
            PillButton("Add exercise", { showAddExercise = true }, Modifier.fillMaxWidth(), icon = Icons.plus)
        }

        Spacer(Modifier.height(Space.xxl))
        WeeklyVolumeSection(state)
    }

    Sheet(showAddExercise, { showAddExercise = false }) {
        AddExerciseSheet(
            state = state,
            // An exercise already in the session is left out: adding it again would do nothing.
            exclude = OpenSessionManager.exercises.map { it.exercise.id }.toSet(),
            onSelect = { id ->
                OpenSessionManager.addExercise(state, id)
                showAddExercise = false
            },
            onDismiss = { showAddExercise = false },
        )
    }

    Sheet(OpenSessionManager.showCountSheet, { OpenSessionManager.showCountSheet = false }) {
        OpenSessionCountSheet(
            onYes = {
                OpenSessionManager.showCountSheet = false
                onFinish(true)
            },
            onNo = {
                OpenSessionManager.showCountSheet = false
                onFinish(false)
            },
        )
    }
}

/** Card for one exercise inside the open session with +/- steppers and set rows. */
@Composable
fun OpenExerciseCard(
    state: AppState,
    openEx: OpenExercise,
    next: SetKey?,
    onLog: (Exercise, Int, Int, Int, Double?, Int?) -> Unit,
    onClear: (Exercise, Int) -> Unit,
    onUpdateReps: (Int) -> Unit,
    onUpdateWeight: (Int) -> Unit,
    onAddSet: () -> Unit,
    onRemoveSet: () -> Unit,
    onRemoveExercise: () -> Unit,
) {
    val p = LocalPalette.current
    val ex = openEx.exercise
    val sets = state.active?.sets.orEmpty()
    val plates = LocalPlates.current

    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(Radius.lg)).background(p.card).padding(Space.lg),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Txt(ex.name, Type.title3, maxLines = 2)
                if (openEx.isMatchingProgramSlot) {
                    Txt("Matches program slot (${ex.tier.label})", Type.footnote, color = p.accent)
                } else {
                    Txt(MuscleGroup.of(ex.id).label, Type.footnote, color = p.fg2)
                }
            }
            if ((1..openEx.setsCount).none { SetKey(ex.id, ex.tier, it) in sets }) SmallPill("Remove", onRemoveExercise)
        }
        FormToggle(ex.id)

        Spacer(Modifier.height(Space.md))

        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Space.md)) {
            Column(
                Modifier.weight(1f).clip(RoundedCornerShape(Radius.md)).background(p.fill).padding(Space.md),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Txt("Target weight", Type.caption, color = p.fg2)
                Spacer(Modifier.height(Space.xs))
                Txt("${openEx.targetWeight} lb", Type.headline.tabular(), color = p.accent)
                Spacer(Modifier.height(Space.xs))
                Row(horizontalArrangement = Arrangement.spacedBy(Space.sm)) {
                    Pressable(
                        onClick = { onUpdateWeight(openEx.targetWeight - 5) },
                        modifier = Modifier.size(36.dp).semantics { contentDescription = "Decrease weight" },
                        shape = CircleShape,
                        scale = SMALL_PRESS,
                        fill = p.card,
                        label = "Decrease weight",
                        repeat = true,
                    ) {
                        Icon(Icons.minus, p.fg, 18.dp)
                    }
                    Pressable(
                        onClick = { onUpdateWeight(openEx.targetWeight + 5) },
                        modifier = Modifier.size(36.dp).semantics { contentDescription = "Increase weight" },
                        shape = CircleShape,
                        scale = SMALL_PRESS,
                        fill = p.card,
                        label = "Increase weight",
                        repeat = true,
                    ) {
                        Icon(Icons.plus, p.fg, 18.dp)
                    }
                }
            }

            Column(
                Modifier.weight(1f).clip(RoundedCornerShape(Radius.md)).background(p.fill).padding(Space.md),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                val hold = ex.id in Catalog.hold
                val unit = if (hold) "seconds" else "reps"
                val step = if (hold) 5 else 1
                Txt("Target $unit", Type.caption, color = p.fg2)
                Spacer(Modifier.height(Space.xs))
                Txt(if (hold) "${openEx.targetReps}\u00A0s" else "${openEx.targetReps} reps", Type.headline.tabular())
                Spacer(Modifier.height(Space.xs))
                Row(horizontalArrangement = Arrangement.spacedBy(Space.sm)) {
                    Pressable(
                        onClick = { onUpdateReps(openEx.targetReps - step) },
                        modifier = Modifier.size(36.dp).semantics { contentDescription = "Decrease $unit" },
                        shape = CircleShape,
                        scale = SMALL_PRESS,
                        fill = p.card,
                        label = "Decrease $unit",
                        repeat = true,
                    ) {
                        Icon(Icons.minus, p.fg, 18.dp)
                    }
                    Pressable(
                        onClick = { onUpdateReps(openEx.targetReps + step) },
                        modifier = Modifier.size(36.dp).semantics { contentDescription = "Increase $unit" },
                        shape = CircleShape,
                        scale = SMALL_PRESS,
                        fill = p.card,
                        label = "Increase $unit",
                        repeat = true,
                    ) {
                        Icon(Icons.plus, p.fg, 18.dp)
                    }
                }
            }
        }

        if (ex.id in Catalog.barbell) PlateLine(plates, openEx.targetWeight, Modifier.padding(top = Space.sm))
        Spacer(Modifier.height(Space.md))

        var showRpe by androidx.compose.runtime.saveable.rememberSaveable(ex.id) { mutableStateOf(false) }
        val oneSided = ex.id in Catalog.oneSided
        val hold = ex.id in Catalog.hold
        val held = remember(state.sessions, ex.id) { if (hold) state.sessions.flatMap { s -> s.sets.filter { it.exercise == ex.id } } else emptyList() }
        androidx.compose.foundation.layout.BoxWithConstraints { val tucked = rpeTucked(constraints.maxWidth, oneSided || hold)
        val rightTucked = rightTucked(constraints.maxWidth, setCols(oneSided, hold), tucked, oneSided && hold)
        val timerTucked = oneSided && hold && timerTucked(constraints.maxWidth, setCols(oneSided, hold), tucked)
        Column {
        if (tucked) Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterEnd) { RpeToggle(showRpe, ex.name) { showRpe = !showRpe } }
        // Sets column; each card has its own pill, since the card's surface would hide one drawn under the whole list.
        StepPillHost(p.card.compositeOver(p.bg), Modifier.fillMaxWidth()) { Column(verticalArrangement = Arrangement.spacedBy(Space.sm)) {
            for (i in 1..openEx.setsCount) {
                val key = SetKey(ex.id, ex.tier, i)
                val logged = sets[key]?.event
                SetRow(
                    index = i,
                    amrap = false,
                    targetReps = openEx.targetReps,
                    defaultWeight = openEx.targetWeight,
                    logged = logged,
                    current = key == next,
                    exName = ex.name,
                    plates = plates.takeIf { ex.id in Catalog.barbell },
                    plateWeight = openEx.targetWeight,
                    onLog = { w, r, rpe, right -> onLog(ex, i, w, r, rpe, right) },
                    onClear = { onClear(ex, i) },
                    rpeTucked = tucked,
                    rpeShown = showRpe,
                    oneSided = oneSided,
                    rightTucked = rightTucked,
                    timerTucked = timerTucked,
                    holdRecord = if (!hold) null else { w, s -> holdRecord(held + (sets - key).values.map { it.event }.filter { it.exercise == ex.id }, w, s) },
                )
            }
        } }

        Spacer(Modifier.height(Space.sm))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            SmallPill("Add set", onAddSet)
            if (openEx.setsCount > 1 && SetKey(ex.id, ex.tier, openEx.setsCount) !in sets) {
                SmallPill("- Remove set", onRemoveSet)
            }
        }
        }
        }
    }
}
