package dev.gzclp.tracker.ui

import androidx.compose.animation.EnterExitState
import androidx.compose.animation.ExperimentalSharedTransitionApi
import androidx.compose.animation.core.animate
import androidx.compose.foundation.background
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
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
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
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.engine.Program
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Muscle
import dev.gzclp.tracker.log.MuscleWork
import dev.gzclp.tracker.log.Muscles
import kotlin.math.floor

/** One clock for every library figure, so a row's thumbnail and its page show the same moment of the rep. */
object FigureClock {
    private var epoch = Long.MIN_VALUE

    /** Seconds since the first frame any library figure drew, at its latest tick. */
    var last = 0.0
        private set

    fun tick(frameNanos: Long): Double {
        if (epoch == Long.MIN_VALUE) epoch = frameNanos
        last = (frameNanos - epoch) / 1e9
        return last
    }
}

/** [FigureClock]'s seconds, ticking every frame while [running], or [fps] times a second; stopped, it holds where it was. */
@Composable
fun figureTime(running: Boolean, fps: Int? = null): State<Double> {
    val t = remember { mutableDoubleStateOf(FigureClock.last) }
    // A still render (a preview, a screenshot taken without a test clock) never goes idle with a frame loop running.
    if (running && !LocalInspectionMode.current) LaunchedEffect(fps) {
        // An infinite animation: a test's clock skips it, and the figures hold still there.
        while (true) withInfiniteAnimationFrameNanos { n ->
            val s = FigureClock.tick(n)
            t.doubleValue = if (fps == null) s else floor(s * fps) / fps
        }
    }
    return t
}

/** Marks a figure that moves between a row and an exercise's page: the same [id] on both grows one into the other across the push. */
@OptIn(ExperimentalSharedTransitionApi::class)
@Composable
fun Modifier.sharedFigure(id: String): Modifier {
    val shared = LocalSharedScope.current ?: return this
    val route = LocalRouteScope.current ?: return this
    // A kept tab out of sight would otherwise fly its row into a page opened from another tab.
    if (!LocalTabShown.current.value) return this
    // No overlay clip: the well rounds its own corners, and a clip here hid the figure for most of its flight.
    // It rides the zoomed page's spring, so it lands in the page's corner as the page lands, and stays with a swipe's finger as the page does.
    val zoom = LocalZoom.current
    return with(shared) {
        this@sharedFigure.sharedElement(rememberSharedContentState("figure/$id"), route, boundsTransform = { _, _ -> if (zoom?.swiping == true) swipeTween() else zoomSpring() })
    }
}

/** [s] folded for search: lower case, letters and digits only, so "pull up", "Pull-up" and "PULLUP" meet. */
internal fun fold(s: String) = s.lowercase().filter { it.isLetterOrDigit() }

/** Whether [query] finds the exercise [name] (or its [id]), forgiving case, spacing, hyphens and a plural "s". */
internal fun matches(query: String, name: String, id: String): Boolean {
    val q = fold(query).let { if (it.length > 3) it.removeSuffix("s") else it }
    return q in fold(name) || q in fold(id)
}

/** Every exercise the app knows that [state] has not logged, A to Z: the catalog and the ones he made, less any merged into another. */
internal fun libraryMoves(state: AppState, logged: Set<String>) =
    state.moves.values.filter { it.id !in logged && it.id !in state.remappedFrom }.sortedBy { it.name.lowercase() }

/** The muscles [id] trains most, for its row: "Quads, glutes". */
internal fun primaryMuscles(id: String): String? =
    Muscles.of(id)?.primary?.mapIndexed { i, m -> if (i == 0) m.label else m.label.lowercase() }?.joinToString(", ")

/**
 * [id]'s figure at [t] seconds into its rep: one clock for a screen's figures, and no drag, so a row's figure never takes the
 * list's scroll. [turning], the camera circles it slowly (an exercise's page); a row's figure and its page's share one camera,
 * so the turn the page gave it is the turn the row shows as the page shrinks into it, eased back to the row's own angle on
 * the way. An exercise with no motion of its own (one he made) shows a plain dumbbell instead.
 */
@Composable
fun FigureWell(id: String, t: State<Double>, modifier: Modifier = Modifier, turning: Boolean = false) {
    val p = LocalPalette.current
    val motion = remember(id) { Motions.resolve(id)?.let(Motions::of) }
    Box(modifier.sharedFigure(id).clip(RoundedCornerShape(Radius.md)).background(p.fill).clearAndSetSemantics {}, contentAlignment = Alignment.Center) {
        // 24 dp in a row's well, and as much of a page's bigger one.
        if (motion == null) Icon(Icons.dumbbell, p.fg3, modifier = Modifier.fillMaxSize(24f / 56f))
        else {
            val home = motion.yaw ?: DEFAULT_YAW
            val orbit = remember(id) { cameras.getOrPut(id) { Orbit(home) } }
            if (turning) Turn(orbit, home)
            FormView(motion, Modifier.fillMaxSize(), still = motion.tempo.at(t.value).toFloat(), orbit = orbit)
        }
    }
}

/** Each library figure's camera, by exercise. */
private val cameras = HashMap<String, Orbit>()

/** Circles [orbit] slowly while its page is up; as the page goes, turns it back to [home] by the short way, on the page's spring. */
@Composable
private fun Turn(orbit: Orbit, home: Float) {
    val leaving = LocalRouteScope.current?.transition?.targetState == EnterExitState.PostExit
    LaunchedEffect(orbit, leaving) {
        if (leaving) {
            val from = orbit.yaw
            val by = ((home - from) % 360f + 540f) % 360f - 180f
            animate(0f, 1f, animationSpec = zoomSpring()) { v, _ -> orbit.yaw = from + by * v }
        } else {
            var last = 0L
            // An infinite animation, as the figure's clock is: a test's clock skips it.
            while (true) withInfiniteAnimationFrameNanos { n ->
                if (last != 0L) orbit.spin((n - last) / 1e9f)
                last = n
            }
        }
    }
}

/**
 * A library row: the figure in a square on the left, the name, and [detail] under it; [trailing] sits before the chevron. The
 * page it opens grows out of it and shrinks back into it.
 */
@Composable
fun FigureRow(id: String, name: String, detail: String?, t: State<Double>, first: Boolean, onClick: () -> Unit, trailing: @Composable () -> Unit = {}) {
    val p = LocalPalette.current
    val zoom = LocalZoom.current
    Box(Modifier.zoomSource(id)) { GroupRow(first = first, onClick = { zoom?.arm(id); onClick() }, inset = Space.lg + THUMB + Space.md) {
        FigureWell(id, t, Modifier.size(THUMB))
        Spacer(Modifier.width(Space.md))
        Column(Modifier.weight(1f)) {
            Txt(name, Type.headline, maxLines = 1)
            if (detail != null) Txt(detail, Type.footnote, color = p.fg2, maxLines = 1)
        }
        trailing()
        Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
    } }
}

/** A library row's figure. */
val THUMB: Dp = 56.dp

/** How often the library's row figures step: a screen of them redrawn every frame costs about two full viewers. */
const val THUMB_FPS = 20

/** The search field above the library: a magnifier, the query as he types, and a clear button once there is one. */
@Composable
fun SearchField(query: String, onQuery: (String) -> Unit, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    val focus = LocalFocusManager.current
    Row(
        modifier.fillMaxWidth().height(44.dp).clip(RoundedCornerShape(Radius.md)).background(p.fill).padding(start = Space.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Search, p.fg2, 18.dp)
        Spacer(Modifier.width(Space.sm))
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
            if (query.isEmpty()) Txt("Search exercises", Type.body, color = p.fg3, maxLines = 1)
            BasicTextField(
                query, onQuery, Modifier.fillMaxWidth().semantics { contentDescription = "Search exercises" },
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

/** The page map's key: a swatch for what the exercise trains and one for what helps. */
@Composable
fun TargetKey(modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        for ((i, pair) in listOf("Trains" to 1f, "Helps" to 0.5f).withIndex()) {
            if (i > 0) Spacer(Modifier.width(Space.lg))
            Box(Modifier.size(10.dp).clip(CircleShape).background(muscleFill(p, pair.second)))
            Spacer(Modifier.width(Space.xs))
            Txt(pair.first, Type.footnote, color = p.fg2)
        }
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
