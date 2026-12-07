package dev.gzclp.tracker.ui

import androidx.compose.animation.EnterExitState
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.core.animate
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.foundation.Image
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.platform.LocalDensity
import android.util.LruCache
import dev.gzclp.tracker.form.Motion
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import androidx.compose.ui.util.lerp
import androidx.compose.animation.core.withInfiniteAnimationFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.engine.Program
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.form.Worked
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Muscle
import dev.gzclp.tracker.log.MuscleWork
import dev.gzclp.tracker.log.Muscles
import dev.gzclp.tracker.log.equipmentOf
import dev.gzclp.tracker.engine.Equipment
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.ui.semantics.Role

/** Marks a figure that moves between a row and an exercise's page: the same [id] on both grows one into the other across the push. */
@OptIn(ExperimentalSharedTransitionApi::class)
@Composable
fun Modifier.sharedFigure(id: String): Modifier {
    val shared = LocalSharedScope.current ?: return this
    val route = LocalRouteScope.current ?: return this
    // A kept tab out of sight would otherwise fly its row into a page opened from another tab.
    if (!LocalTabShown.current.value) return this
    // No overlay clip: the well rounds its own corners, and a clip here hid the figure for most of its flight.
    // It rides the zoomed page's fraction, so it lands in the page's corner as the page lands, and stays with a swipe's finger as the page does.
    val zoom = LocalZoom.current
    return with(shared) {
        this@sharedFigure.sharedElement(rememberSharedContentState("figure/$id"), route, boundsTransform = { _, _ -> if (zoom?.linear == true) swipeTween() else zoomSpring() })
    }
}

/** [s] folded for search: lower case, accents dropped, letters and digits only, so "pull up", "Pull-up" and "PULLUP" meet, and "developpe" meets "Développé". */
internal fun fold(s: String) = java.text.Normalizer.normalize(s.lowercase(), java.text.Normalizer.Form.NFD).filter { it.isLetterOrDigit() }

/** Whether [query] finds the exercise [name] (or its [id]), forgiving case, accents, spacing, hyphens and a plural "s"; punctuation alone finds nothing. */
internal fun matches(query: String, name: String, id: String): Boolean {
    val q = fold(query).let { if (it.length > 3) it.removeSuffix("s") else it }
    if (q.isEmpty() && query.isNotBlank()) return false
    return q in fold(name) || q in fold(id)
}

/** Every exercise the app knows that [state] has not logged, A to Z: the catalog and the ones he made, less any merged into another. */
internal fun libraryMoves(state: AppState, logged: Set<String>) =
    state.moves.values.filter { it.id !in logged && it.id !in state.remappedFrom }.sortedBy { it.name.lowercase() }

/** The library's two filters: by a muscle an exercise trains most, and by what it is done with; null lets every one through. */
data class LibraryFilter(val muscle: Muscle? = null, val equipment: Equipment? = null) : java.io.Serializable {
    val any: Boolean get() = muscle != null || equipment != null

    /** Whether [id] passes both: [muscle] among its primary muscles ([primaryMuscles] names them on its row) and its equipment. */
    fun keeps(id: String): Boolean =
        (muscle == null || muscle in Muscles.of(id)?.primary.orEmpty()) && (equipment == null || equipmentOf(id) == equipment)
}

/** The muscles some move in [ids] trains most, and the equipment they use, in their own order: the filters' choices, none empty. */
internal fun filterChoices(ids: Collection<String>): Pair<List<Muscle>, List<Equipment>> {
    val muscles = ids.flatMapTo(HashSet()) { Muscles.of(it)?.primary.orEmpty() }
    val gear = ids.mapTo(HashSet(), ::equipmentOf)
    return Muscle.entries.filter { it in muscles } to Equipment.entries.filter { it in gear }
}

/**
 * The two filter pills under the search field, each saying what it is set to and opening its list, and Clear once either is
 * set. Set, a pill takes the accent's stain, as a primary button does.
 */
@Composable
fun FilterPills(filter: LibraryFilter, onPick: (muscle: Boolean) -> Unit, onClear: () -> Unit) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Space.sm), verticalAlignment = Alignment.CenterVertically) {
        FilterPill("Muscle", filter.muscle?.label, "All muscles") { onPick(true) }
        FilterPill("Equipment", filter.equipment?.label, "All equipment") { onPick(false) }
        Spacer(Modifier.weight(1f))
        if (filter.any) SmallPill("Clear", onClear, Modifier.semantics { contentDescription = "Clear filters" })
    }
}

@Composable
private fun FilterPill(what: String, set: String?, all: String, onClick: () -> Unit) {
    val p = LocalPalette.current
    val on = set != null
    val fill = if (!on) p.fill else if (LocalOnGlass.current) p.accent else p.stain
    val fg = if (on) p.onAccent else p.fg
    Pressable(
        onClick, Modifier.heightIn(min = 44.dp).semantics { contentDescription = "$what: ${set ?: all}" }, CircleShape, fill,
        pressedFill = if (on) Color.Black.copy(alpha = 0.14f) else p.fillPressed, label = "Choose ${what.lowercase()}", role = Role.Button,
    ) {
        Row(Modifier.padding(start = Space.lg, end = Space.md), verticalAlignment = Alignment.CenterVertically) {
            Txt(set ?: all, Type.subhead.copy(fontWeight = Type.headline.fontWeight), color = fg, maxLines = 1)
            Spacer(Modifier.width(Space.xs))
            Icon(Icons.chevronDown, fg, 16.dp)
        }
    }
}

/** A filter's list: [all] first, then each choice, the one set checked; a tap picks it. */
@Composable
fun <T> ColumnScope.FilterSheet(title: String, all: String, choices: List<Pair<T, String>>, set: T?, onPick: (T?) -> Unit) {
    val p = LocalPalette.current
    SheetTitle(title, null)
    Column(Modifier.heightIn(max = 460.dp).verticalScroll(rememberScrollState())) {
        Group {
            (listOf(null to all) + choices).forEachIndexed { i, (value, label) ->
                Box(Modifier.semantics(mergeDescendants = true) { selected = value == set }) { GroupRow(first = i == 0, onClick = { onPick(value) }) {
                    Txt(label, Type.body, Modifier.weight(1f), maxLines = 1)
                    if (value == set) Icon(Icons.check, p.accent, 20.dp)
                } }
            }
        }
    }
    LocalBottomInset.current.takeIf { it > 0.dp }?.let { Spacer(Modifier.height(it - Space.lg)) }
}

/** The muscles [id] trains most, for its row: "Quads, glutes". */
internal fun primaryMuscles(id: String): String? =
    Muscles.of(id)?.primary?.mapIndexed { i, m -> if (i == 0) m.label else m.label.lowercase() }?.joinToString(", ")

/**
 * [id]'s figure, with no drag, so a row's never takes the list's scroll. A row's ([playing] null) is its move's still frame at
 * its own angle, drawn once and kept ([Still]), so a list of them costs nothing a frame. A page's is live: with [playing] it runs
 * its rep from that still pose and the camera circles it slowly. The two share one [Cam], so the page's figure grows out of the
 * row's still with no jump, and as the page shrinks back the row's figure eases from where the page left it to its still again.
 * The muscles it works ([Worked]) light in as the page opens, brighten with each rep, and fade as it shrinks back, so a
 * row's figure is plain; a page that stands still (Remove animations) shows them fully lit. A playing page works them out off the main thread as it opens,
 * and draws plain any frame they are not ready in rather than wait. An exercise with no motion of its own (one he made) shows a plain dumbbell instead.
 */
@Composable
fun FigureWell(id: String, modifier: Modifier = Modifier, playing: Boolean? = null) {
    val p = LocalPalette.current
    val motion = remember(id) { Motions.resolve(id)?.let(Motions::of) }
    Box(modifier.sharedFigure(id).clip(RoundedCornerShape(Radius.md)).background(p.fill).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
        // 24 dp in a row's well, and as much of a page's bigger one.
        if (motion == null) Icon(Icons.dumbbell, p.fg3, modifier = Modifier.fillMaxSize(24f / 56f))
        else {
            val cam = remember(id) { cams.getOrPut(id) { Cam(motion) } }
            val resting by remember(cam) { derivedStateOf { cam.resting } }
            // A still render (a preview, a screenshot taken without a test clock) never goes idle with a frame loop running.
            if (playing == true && !LocalInspectionMode.current) Play(cam)
            if (playing == true) LaunchedEffect(id) { withContext(Dispatchers.Default) { Worked.of(id)?.figure } }
            if (playing == null && resting) Still(id, motion, cam.orbit)
            else FormView(motion, Modifier.fillMaxSize(), focus = Worked.of(id), still = cam.pose(motion), orbit = cam.orbit, glow = if (playing == false) 1f else 1f - cam.k, moving = playing != false)
        }
    }
}

/** Where a library figure rests: the far end of its rep, mostly the move's clearest pose (a squat's bottom, a pull-up's top). */
private const val STILL = 1f

/**
 * A library figure's camera and how far into its rep it is. [sec] runs from the rep's [STILL] pose; [k] draws the pose back
 * to [STILL] (1 resting in its row, 0 playing on its page).
 */
private class Cam(motion: Motion) {
    val home = motion.yaw ?: DEFAULT_YAW
    val orbit = Orbit(home)
    var sec by mutableDoubleStateOf(0.0)
    var k by mutableFloatStateOf(1f)

    /** When in its loop the rep is at [STILL]: a rep at the end of its way out, a flow where it passes it. */
    val start = motion.tempo.let { if (it.flows) ((STILL - it.at(0.0)) % 1 + 1) % 1 * it.period else it.out }
    val seconds get() = start + sec
    val resting get() = k == 1f && orbit.yaw == home

    fun pose(motion: Motion) = lerp(motion.tempo.at(seconds).toFloat(), STILL, k)
    fun rest() { sec = 0.0; k = 1f; orbit.reset() }
}

/** Each library figure's [Cam], by exercise. */
private val cams = HashMap<String, Cam>()

/** Seconds into [id]'s rep as its page plays it, for the 3D sheet to keep in step with the page. */
fun figureSeconds(id: String) = cams[id]?.seconds ?: 0.0

/**
 * Plays [cam] while its page is up: the rep runs and the camera circles slowly. As the page goes, the clock stops and the pose
 * and angle ease back to the row's (the angle the short way) on the page's spring; a back swipe let go of plays on from there.
 */
@Composable
private fun Play(cam: Cam) {
    val leaving = LocalRouteScope.current?.transition?.targetState == EnterExitState.PostExit
    LaunchedEffect(cam, leaving) {
        if (leaving) {
            val yaw = cam.orbit.yaw
            val by = ((cam.home - yaw) % 360f + 540f) % 360f - 180f
            val k = cam.k
            animate(0f, 1f, animationSpec = zoomSpring()) { v, _ -> cam.orbit.yaw = yaw + by * v; cam.k = k + (1 - k) * v }
            cam.rest()
        } else coroutineScope {
            launch { animate(cam.k, 0f, animationSpec = zoomSpring()) { v, _ -> cam.k = v } }
            var last = 0L
            // An infinite animation: a test's clock skips it, and the figure holds still there.
            while (true) withInfiniteAnimationFrameNanos { n ->
                if (last != 0L) ((n - last) / 1e9f).let { cam.orbit.spin(it); cam.sec += it }
                last = n
            }
        }
    }
    // Gone without its spring (Remove animations), it is back in its row all the same.
    DisposableEffect(cam) { onDispose { cam.rest() } }
}

/** One row figure's still, by exercise, size in pixels, palette and look. */
private data class StillKey(val id: String, val px: Int, val p: Palette, val look: Look)

private val stills = LruCache<StillKey, ImageBitmap>(256)

/** [motion]'s still frame at [orbit]'s angle: drawn live once, kept as a picture, and that picture from then on. */
@Composable
private fun Still(id: String, motion: Motion, orbit: Orbit) {
    val px = with(LocalDensity.current) { THUMB.roundToPx() }
    val key = StillKey(id, px, LocalPalette.current, look)
    var shot by remember(key) { mutableStateOf(stills[key]) }
    val kept = shot
    if (kept != null) Image(kept, null, Modifier.fillMaxSize())
    else {
        val layer = rememberGraphicsLayer()
        FormView(motion, Modifier.fillMaxSize().drawWithContent { layer.record { this@drawWithContent.drawContent() }; drawLayer(layer) }, still = STILL, orbit = orbit)
        LaunchedEffect(key) {
            withFrameNanos {}
            // Without a picture (none taken), it stays live, as every row was before.
            runCatching { layer.toImageBitmap() }.getOrNull()?.let { stills.put(key, it); shot = it }
        }
    }
}

/**
 * A library row: the figure in a square on the left, the name, and [detail] under it; [trailing] sits before the chevron. The
 * page it opens grows out of it and shrinks back into it.
 */
@Composable
fun FigureRow(id: String, name: String, detail: String?, first: Boolean, onClick: () -> Unit, trailing: @Composable () -> Unit = {}) {
    val p = LocalPalette.current
    val zoom = LocalZoom.current
    Box(Modifier.zoomSource(id)) { GroupRow(first = first, onClick = { zoom?.arm(id); onClick() }, inset = Space.lg + THUMB + Space.md) {
        FigureWell(id, Modifier.size(THUMB))
        Spacer(Modifier.width(Space.md))
        BesideOrUnder({
            Column {
                Txt(name, Type.headline)
                if (detail != null) Txt(detail, Type.footnote, color = p.fg2)
            }
        }, Modifier.weight(1f)) { trailing() }
        Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
    } }
}

/** A library row's figure. */
val THUMB: Dp = 56.dp

/** The search field above a list: a magnifier, the query as he types, and a clear button once there is one. [label] names what it searches. */
@Composable
fun SearchField(query: String, onQuery: (String) -> Unit, modifier: Modifier = Modifier, label: String = "Search exercises") {
    val p = LocalPalette.current
    val focus = LocalFocusManager.current
    Row(
        modifier.fillMaxWidth().height(44.dp).clip(RoundedCornerShape(Radius.md)).background(p.fill).padding(start = Space.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Search, p.fg2, 18.dp)
        Spacer(Modifier.width(Space.sm))
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
            if (query.isEmpty()) Txt(label, Type.body, color = p.fg3, maxLines = 1)
            BasicTextField(
                query, onQuery, Modifier.fillMaxWidth().semantics { contentDescription = label },
                textStyle = Type.body.copy(color = p.fg), singleLine = true, cursorBrush = SolidColor(p.accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { focus.clearFocus() }),
            )
        }
        if (query.isNotEmpty()) IconButton(Icons.x, "Clear search", { onQuery("") }, tint = p.fg2)
        else Spacer(Modifier.width(Space.md))
    }
}

/** Lucide's search (ISC), drawn as [Icons] draws its own. */
private val Search: ImageVector = ImageVector.Builder("search", 24.dp, 24.dp, 24f, 24f).apply {
    for (d in listOf("M3 11a8 8 0 1 0 16 0a8 8 0 1 0 -16 0", "m21 21-4.3-4.3")) addPath(
        PathParser().parsePathString(d).toNodes(), stroke = SolidColor(Color.Black), strokeLineWidth = 2f,
        strokeLineCap = StrokeCap.Round, strokeLineJoin = StrokeJoin.Round,
    )
}.build()

/** The muscles [id] works as the map reads them: what it trains shaded full, what helps at half. */
internal fun targetWork(id: String): Map<Muscle, MuscleWork>? = Muscles.of(id)?.let { t ->
    (t.secondary - t.primary.toSet()).associateWith { MuscleWork(1, 1.0) } + t.primary.associateWith { MuscleWork(2, 2.0) }
}

/** What the map's callout says of a muscle on an exercise's page. */
internal fun targetSay(w: MuscleWork) = when (w.sets) { 0 -> "Not worked"; 1 -> "Helps"; else -> "Trains" }

/** The page map's key: a shaded swatch for what the exercise trains and an outlined one for what helps. */
@Composable
fun TargetKey(modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(10.dp).clip(CircleShape).background(muscleFill(p, 1f)))
        Spacer(Modifier.width(Space.xs))
        Txt("Trains", Type.footnote, color = p.fg2)
        Spacer(Modifier.width(Space.lg))
        Box(Modifier.size(10.dp).clip(CircleShape).background(p.muscle).border(HelpsStroke, p.accent, CircleShape))
        Spacer(Modifier.width(Space.xs))
        Txt("Helps", Type.footnote, color = p.fg2)
    }
}

/** Picks the split and day [name] goes on; a day that already has it is checked and cannot take it twice. */
@Composable
fun ColumnScope.AddToSplitSheet(splits: List<Program>, id: String, name: String, onPick: (split: Program, day: String) -> Unit, onNewSplit: () -> Unit) {
    val p = LocalPalette.current
    SheetTitle("Add to split", if (splits.isEmpty()) "Make a split first, then add $name to one of its days." else "Pick the day $name goes on.")
    if (splits.isEmpty()) {
        PillButton("New split", onNewSplit, Modifier.fillMaxWidth(), primary = true, icon = Icons.plus)
        return
    }
    Column(Modifier.heightIn(max = 460.dp).verticalScroll(rememberScrollState())) {
        splits.forEachIndexed { n, split ->
            Txt(split.name, Type.footnote, Modifier.padding(start = Space.lg, top = if (n == 0) 0.dp else Space.lg, bottom = Space.sm), p.fg2)
            Group {
                split.days.forEachIndexed { i, day ->
                    val has = day.slots.any { it.ex == id }
                    // A day that has it is still its own item to a screen reader, though it takes no tap.
                    Box(Modifier.semantics(mergeDescendants = true) {}) { GroupRow(first = i == 0, onClick = if (has) null else ({ onPick(split, day.id) })) {
                        Column(Modifier.weight(1f)) {
                            Txt(day.title, Type.body, maxLines = 1)
                            Txt(if (day.slots.isEmpty()) "No exercises" else day.slots.size.let { "$it ${if (it == 1) "exercise" else "exercises"}" }, Type.footnote, color = p.fg2)
                        }
                        if (has) {
                            Txt("Added", Type.footnote, Modifier.padding(end = Space.xs), p.fg2)
                            Icon(Icons.check, p.accent, 18.dp)
                        } else Icon(Icons.plus, p.accent, 20.dp)
                    } }
                }
            }
        }
    }
}
