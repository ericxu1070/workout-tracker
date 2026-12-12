package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Muscle
import dev.gzclp.tracker.log.Muscles
import dev.gzclp.tracker.log.mondayOf
import dev.gzclp.tracker.log.done
import dev.gzclp.tracker.ui.Type.tabular
import java.time.LocalDate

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
    for (s in records) {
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

/** Exercises logged before, newest first. */
fun recentExercises(state: AppState, limit: Int = 8): List<String> =
    state.records.asReversed()
        .flatMap { s -> s.sets.map { it.exercise } }
        .distinct()
        .take(limit)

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
