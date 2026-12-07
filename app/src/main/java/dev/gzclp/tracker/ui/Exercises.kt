package dev.gzclp.tracker.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.EnterExitState
import androidx.compose.animation.core.animateDp
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.blur
import androidx.compose.foundation.layout.Column
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.runtime.withFrameNanos
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.rememberScrollState
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.traversalIndex
import dev.gzclp.tracker.engine.Descriptions
import dev.gzclp.tracker.engine.Ladders
import java.time.OffsetDateTime
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.form.Worked
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import dev.gzclp.tracker.engine.Cycle
import dev.gzclp.tracker.engine.NormLift
import dev.gzclp.tracker.log.STANDING_DAYS
import dev.gzclp.tracker.log.epley
import dev.gzclp.tracker.log.recentBests
import dev.gzclp.tracker.log.recentBestSet
import dev.gzclp.tracker.log.holds
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.log.overall
import dev.gzclp.tracker.log.peer
import dev.gzclp.tracker.engine.Schemes
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.Wave
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.reps
import dev.gzclp.tracker.log.ExerciseLog
import dev.gzclp.tracker.log.ExerciseMeta
import dev.gzclp.tracker.log.exerciseLogs
import dev.gzclp.tracker.log.BodyWeight
import dev.gzclp.tracker.log.Deletion
import androidx.compose.runtime.key
import dev.gzclp.tracker.log.SessionBest
import dev.gzclp.tracker.log.bodyweightFactor
import dev.gzclp.tracker.log.calisthenicsProgression
import dev.gzclp.tracker.log.dailyBodyWeight
import dev.gzclp.tracker.log.defaultBodyweightFactor
import dev.gzclp.tracker.log.isCalisthenics
import dev.gzclp.tracker.log.ratios
import dev.gzclp.tracker.log.sevenDayAverage
import dev.gzclp.tracker.log.weighIns
import dev.gzclp.tracker.log.MuscleSpan
import dev.gzclp.tracker.log.baselineDays
import dev.gzclp.tracker.log.muscleWindow
import dev.gzclp.tracker.log.muscleWork
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import java.time.LocalDate
import dev.gzclp.tracker.ui.Type.tabular
import kotlin.math.roundToInt

/**
 * The Exercises tab: a search field and two filters (muscle and equipment) that stay in reach as the page scrolls, the muscle
 * map of recent work, body weight and Strength, then every exercise the app knows, each with its figure playing: the ones he
 * has logged first, most recent first with their estimated 1RM, then the rest A to Z. Typing or filtering narrows both and
 * hides the rest of the tab. [list], [query] and [filter] live above the tab, so going back from an exercise's page lands on
 * the row it opened from. Scrolled, the search and filters stop under the small bar, and in Liquid Glass under its fade too, on
 * the page's colour, so the field never dims in it.
 */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
fun ExercisesScreen(
    state: AppState, onOpen: (String) -> Unit, onBodyWeight: () -> Unit, onLogWeight: () -> Unit,
    today: LocalDate = LocalDate.now(), female: Boolean = false, birthYear: Int? = null, onStrength: () -> Unit = {},
    list: LazyListState = rememberLazyListState(), query: String = "", onQuery: (String) -> Unit = {},
    filter: LibraryFilter = LibraryFilter(), onFilter: (LibraryFilter) -> Unit = {},
) {
    val p = LocalPalette.current
    val logs = remember(state) { state.exerciseLogs() }
    val library = remember(state, logs) { libraryMoves(state, logs.mapTo(HashSet()) { it.id }) }
    val searching = query.isNotBlank()
    val finding = searching || filter.any
    val mine = if (finding) logs.filter { filter.keeps(it.id) && (!searching || matches(query, state.name(it.id), it.id)) } else logs
    val rest = if (finding) library.filter { filter.keeps(it.id) && (!searching || matches(query, it.name, it.id)) } else library
    val choices = remember(state) { filterChoices(state.moves.keys - state.remappedFrom) }
    var picking by rememberSaveable { mutableStateOf(false) }
    var byMuscle by rememberSaveable { mutableStateOf(true) }
    val daily = state.dailyBodyWeight()
    var span by rememberSaveable { mutableStateOf(MuscleSpan.Week) }
    val shown = LocalTabShown.current.value
    // Each figure solves its balance once per launch: now, off the main thread, not mid-scroll on the first fling.
    LaunchedEffect(shown) {
        if (shown) withContext(Dispatchers.Default) { for (m in state.moves.keys) { ensureActive(); Motions.resolve(m)?.let(Motions::of) } }
    }
    LazyScreenFrame(bottom = { BottomBar { PillButton("Log weight", onLogWeight, Modifier.weight(1f), primary = true, icon = Icons.plus) } }, state = list) {
        item(key = "top") { Column {
            Spacer(Modifier.height(52.dp))
            Txt("Exercises", Type.largeTitle)
            Spacer(Modifier.height(Space.md))
        } }
        stickyHeader(key = "find") {
            TitleAbove(list, "Exercises")
            val edge = with(LocalDensity.current) { (if (p.glass) ScrollEdgeFade else Space.sm).toPx() }
            val bar = with(LocalDensity.current) { 44.dp.toPx() } + edge
            fun push() = list.layoutInfo.visibleItemsInfo.firstOrNull { it.key == "find" }?.let { (bar - it.offset).coerceAtLeast(0f) } ?: 0f
            Column(
                Modifier.fillMaxWidth().graphicsLayer { translationY = push() }.drawBehind {
                    val up = push().coerceAtMost(edge)
                    drawRect(p.bg, Offset(0f, -up), Size(size.width, size.height + up))
                }.padding(bottom = Space.sm),
            ) {
                SearchField(query, onQuery)
                Spacer(Modifier.height(Space.sm))
                FilterPills(filter, { byMuscle = it; picking = true }, { onFilter(LibraryFilter()) })
            }
        }
        if (!finding) item(key = "map") { TitleAbove(list, "Exercises"); Column {
            Spacer(Modifier.height(Space.lg))
            // A new span fades in through a short blur in place; the map never slides.
            AnimatedContent(span, transitionSpec = { fadeIn(tween(200)) togetherWith fadeOut(tween(130)) }, label = "span") { s ->
                val blur by transition.animateDp({ tween(200) }, label = "blur") { if (it == EnterExitState.Visible) 0.dp else 8.dp }
                val window = muscleWindow(today, s)
                val work = state.muscleWork(window.first, window.second)
                val days = baselineDays(s, window)
                Column(Modifier.blur(blur, BlurredEdgeTreatment.Unbounded)) {
                    MuscleChart(work, days, female, Modifier.fillMaxWidth().height(340.dp))
                    Spacer(Modifier.height(Space.sm))
                    MuscleScale(work, days, Modifier.align(Alignment.CenterHorizontally))
                }
            }
            // The span switch sits with the map it changes, under its scale.
            Spacer(Modifier.height(Space.md))
            Segmented(MuscleSpan.entries.map { it.name }, span.ordinal, { span = MuscleSpan.entries[it] })
            Spacer(Modifier.height(Space.xxl))
            Group {
                GroupRow(first = true, onClick = onBodyWeight) {
                    Column(Modifier.weight(1f)) {
                        Txt("Body weight", Type.headline, maxLines = 1)
                        Txt(
                            sevenDayAverage(daily).lastEntry()?.let { "7-day average ${Fmt.lb(it.value)}" } ?: "No weigh-ins yet",
                            Type.footnote, color = p.fg2, maxLines = 1,
                        )
                    }
                    daily.lastEntry()?.let { (day, lb) ->
                        Column(Modifier.padding(start = Space.sm), horizontalAlignment = Alignment.End) {
                            Txt(Fmt.lb(lb), Type.subhead.tabular())
                            Txt(Fmt.shortDate(day), Type.caption, color = p.fg2)
                        }
                    }
                    Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
                }
                // Strength shows once a competition lift is logged: before that there is nothing to rank.
                val lifts = state.ratedLifts()
                if (lifts.isNotEmpty()) GroupRow(first = false, onClick = onStrength) {
                    val total = state.peer(female, birthYear, today)?.let { overall(lifts.mapValues { it.value.lb }, it) }
                    Column(Modifier.weight(1f)) {
                        Txt("Strength", Type.headline, maxLines = 1)
                        Txt(
                            total?.let { "Total ${it.lb} lb among lifters like you" } ?: "Your lifts among lifters like you",
                            Type.footnote, color = p.fg2, maxLines = 1,
                        )
                    }
                    if (total != null) Txt(ordinal(total.rank), Type.subhead.tabular(), Modifier.padding(start = Space.sm))
                    Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
                }
            }
        } }
        if (finding && mine.isEmpty() && rest.isEmpty()) item(key = "none") {
            Column(Modifier.fillMaxWidth().padding(top = Space.x4), horizontalAlignment = Alignment.CenterHorizontally) {
                Txt(if (searching) "No exercises match \u201c${query.trim()}\u201d" else "No exercises match these filters", Type.headline, align = TextAlign.Center)
                if (filter.any) {
                    Txt(if (searching) "Clear the filters to search every exercise." else "Clear them to see every exercise.", Type.subhead, Modifier.padding(top = Space.xs), p.fg2, align = TextAlign.Center)
                    Spacer(Modifier.height(Space.lg))
                    PillButton("Clear filters", { onFilter(LibraryFilter()) })
                } else Txt("Check the spelling, or try part of the name.", Type.subhead, Modifier.padding(top = Space.xs), p.fg2, align = TextAlign.Center)
            }
        }
        if (mine.isNotEmpty()) {
            // "est. 1RM" once, its right edge on the values' right edge (row padding plus the chevron).
            item(key = "mine") {
                TitleAbove(list, "Exercises")
                Row(Modifier.fillMaxWidth().padding(start = Space.lg, end = Space.lg + Space.xs + 20.dp, top = Space.xxl, bottom = Space.sm)) {
                    Txt("Lifts", Type.footnote, Modifier.weight(1f), p.fg2)
                    Txt("Estimated 1RM", Type.footnote, color = p.fg2)
                }
            }
            itemsIndexed(mine, key = { _, log -> "log/" + log.id }) { i, log ->
                TitleAbove(list, "Exercises")
                val e1rm = remember(log) { log.bests.takeIf { it.isNotEmpty() }?.let { recentBests(it).last().e1rm } }
                val set = remember(log) { log.recentBestSet() }
                val held = remember(log) { log.holds().maxWithOrNull(compareBy({ it.topReps }, { it.topWeight })) }
                GroupSlice(i, mine.size) {
                    FigureRow(
                        log.id, state.name(log.id),
                        set?.let { "Best ${Fmt.lb(it.lb)} × ${Fmt.reps(it.text)}, ${Fmt.shortDate(it.at)}" }
                            ?: held?.let { "Best ${Fmt.lb(it.topWeight)} × ${Fmt.reps(it.reps)}, ${Fmt.shortDate(it.at)}" } ?: Fmt.shortDate(log.last.first.startedAt),
                        i == 0, { onOpen(log.id) },
                    ) { if (e1rm != null) Txt(Fmt.lb(e1rm), Type.subhead.tabular(), Modifier.padding(start = Space.sm)) }
                }
            }
        }
        if (rest.isNotEmpty()) {
            item(key = "library") { TitleAbove(list, "Exercises"); GroupHeader(if (logs.isEmpty()) "All exercises" else "More exercises") }
            itemsIndexed(rest, key = { _, m -> "move/" + m.id }) { i, m ->
                TitleAbove(list, "Exercises")
                GroupSlice(i, rest.size) { FigureRow(m.id, m.name, primaryMuscles(m.id), i == 0, { onOpen(m.id) }) }
            }
        }
    }
    Sheet(picking, { picking = false }) {
        if (byMuscle) FilterSheet("Muscle", "All muscles", choices.first.map { it to it.label }, filter.muscle) { onFilter(filter.copy(muscle = it)); picking = false }
        else FilterSheet("Equipment", "All equipment", choices.second.map { it to it.label }, filter.equipment) { onFilter(filter.copy(equipment = it)); picking = false }
    }
}

/**
 * One exercise's page, whether he has logged it or not: its name in full, its figure under it at the left, playing and slowly turning (tap for the
 * full viewer), its name beside it; how it is done and the muscles it works; Add to split and Quick log; then, once logged,
 * his estimated and tested 1RM over time, where he stands, what comes next and his last workout of it.
 */
@Composable
fun ExerciseScreen(
    state: AppState,
    id: String,
    onBack: () -> Unit,
    onLogWeight: () -> Unit,
    initialRelative: Boolean = false,
    onSaveMeta: ((ExerciseMeta) -> Unit)? = null,
    female: Boolean = false,
    birthYear: Int? = null,
    today: LocalDate = LocalDate.now(),
    onStrength: () -> Unit = {},
    initialView: Int = if (initialRelative) 1 else 0,
    now: () -> OffsetDateTime = { OffsetDateTime.now() },
    onQuickLog: (name: String, sets: Int, reps: Int, weight: Int?, right: Int?) -> Unit = { _, _, _, _, _ -> },
    onAddToSplit: (split: String, day: String, name: String) -> Unit = { _, _, _ -> },
    onNewSplit: () -> Unit = {},
    onOpen: (String) -> Unit = {},
) {
    val p = LocalPalette.current
    val log = remember(state, id) { state.exerciseLogs().firstOrNull { it.id == id } }
    val name = state.name(id)
    val moving = remember(id) { Motions.resolve(id) }
    val context = LocalContext.current
    var animate by remember { mutableStateOf(animatorsEnabled(context.contentResolver)) }
    LifecycleResumeEffect(Unit) { animate = animatorsEnabled(context.contentResolver); onPauseOrDispose {} }
    var viewing by rememberSaveable { mutableStateOf(false) }
    var adding by rememberSaveable { mutableStateOf(false) }
    var logging by rememberSaveable { mutableStateOf(false) }
    var quickLogs by rememberSaveable { mutableStateOf(0) }
    // Record a max opens the same quick log on one set of one rep.
    var single by rememberSaveable { mutableStateOf(false) }
    var added by rememberSaveable { mutableStateOf<String?>(null) }
    // A split he makes from here opens this sheet again on its days, so the day he came to pick is one tap away.
    var making by remember { mutableStateOf(false) }
    val splits = state.customPrograms.size
    LaunchedEffect(splits) { if (making && splits > 0) { making = false; adding = true } }
    // Quick log is for stats between workouts: the log takes none while one runs.
    val canQuickLog = state.started && state.active == null && state.cardioActive == null

    val steps = Ladders.of(id)
    val from = remember(id) { ladderTap?.takeIf { it.step == id }.also { ladderTap = null } }
    val scroll = rememberScrollState(from?.scroll ?: 0)
    val title = rememberSaveable(id, saver = titleSaver) { LargeTitle().apply { if (from != null) { text = name; top = from.top; bottom = from.bottom; back = from.back } } }
    ScreenFrame(scroll = scroll, title = title) {
        NavRow(onBack)
        // TalkBack starts on the name, the page's title, before its Back button, as the page grows in.
        // Grown out of its row, it hands over to the row's own name as the page closes onto it.
        val grown = LocalZoomGrown.current
        Tallest(steps?.map(state::name), Type.largeTitle) {
            Txt(
                name, Type.largeTitle,
                Modifier.graphicsLayer { if (grown != null) alpha = zoomTitleAlpha(grown()) }.semantics { heading(); paneTitle = name; traversalIndex = -1f },
            )
        }
        Spacer(Modifier.height(Space.md))
        // One he made has no figure to turn, so its plain dumbbell opens nothing.
        if (moving == null) FigureWell(id, Modifier.fillMaxWidth().aspectRatio(16f / 10f))
        else Pressable(
            { viewing = true }, Modifier.fillMaxWidth().aspectRatio(16f / 10f).semantics { contentDescription = "Show $name in 3D" },
            RoundedCornerShape(Radius.md), label = "Show in 3D", scale = SMALL_PRESS,
        ) { FigureWell(id, Modifier.fillMaxSize(), playing = animate) }
        Descriptions.of(id)?.let {
            GroupHeader("How to do it", inset = 0.dp)
            Tallest(steps?.mapNotNull(Descriptions::of), Type.body) { Txt(it, Type.body) }
        }
        steps?.let { Ladder(it, id, state::name) { step -> ladderTap = LadderTap(step, scroll.value, title); onOpen(step) } }
        targetWork(id)?.let { work ->
            GroupHeader("Muscles worked", inset = 0.dp)
            MuscleChart(work, 1, female, Modifier.fillMaxWidth().height(260.dp), say = ::targetSay, outlined = work.filterValues { it.sets == 1 }.keys)
            Spacer(Modifier.height(Space.sm))
            TargetKey(Modifier.align(Alignment.CenterHorizontally))
        }
        Spacer(Modifier.height(Space.xl))
        PillPair(
            "Add to split", { adding = true }, "Quick log", { single = false; quickLogs++; logging = true },
            icon = Icons.plus, enabled = canQuickLog, onSurface = false, gap = Space.sm,
        )
        added?.let { GroupFooter("Added to $it.") }
        if (!canQuickLog && state.started) GroupFooter("Quick log opens again once this workout ends.")
        // His own numbers, once he has some, after what the exercise is and the two ways to put it in his log.
        if (log != null) {
            // Opened on one of their views (Strength's link opens Percentile), the page starts at them, just below the small
            // bar (44 dp) that then covers the top. Asking for all of them from there lines their top up with the bar's bottom.
            val numbers = remember { BringIntoViewRequester() }
            var tall by remember { mutableIntStateOf(0) }
            val bar = with(LocalDensity.current) { 44.dp.toPx() }
            // Once: a page restored where he had scrolled it (after a rotation) stays there.
            var placed by rememberSaveable { mutableStateOf(initialView == 0) }
            if (!placed) LaunchedEffect(Unit) { withFrameNanos {}; numbers.bringIntoView(Rect(0f, -bar, 1f, tall.toFloat())); placed = true }
            Column(Modifier.fillMaxWidth().onSizeChanged { tall = it.height }.bringIntoViewRequester(numbers)) {
                Logged(state, log, onLogWeight, onSaveMeta, female, birthYear, today, onStrength, initialView, canQuickLog) {
                    single = true; quickLogs++; logging = true
                }
            }
        }
    }

    if (moving != null) Sheet(viewing, { viewing = false }) {
        SheetTitle(name, "Drag to turn it, double-tap to reset.")
        Spacer(Modifier.height(Space.md))
        val motion = remember(moving) { Motions.of(moving) }
        FormView(
            motion, Modifier.fillMaxWidth().height(380.dp).clip(RoundedCornerShape(Radius.lg)).background(p.fill),
            focus = Worked.of(id),
            time = if (animate) ({ figureSeconds(id) }) else null,
        )
        Spacer(Modifier.height(Space.md))
        PillButton("Close", { viewing = false }, Modifier.fillMaxWidth(), onSurface = true)
    }
    Sheet(adding, { adding = false }) {
        AddToSplitSheet(
            state.customPrograms.values.toList(), id, name,
            onPick = { split, day ->
                onAddToSplit(split.id, day, name)
                added = "${split.day(day)?.title} in ${split.name}"
                adding = false
            },
            onNewSplit = { adding = false; making = true; onNewSplit() },
        )
    }
    Sheet(logging, { logging = false }) {
        // Keyed on each opening, so a quick log starts from this exercise but keeps its fields while the sheet slides away.
        key(quickLogs) {
            QuickLogSheet(state, now, exercise = id, single = single) { n, sets, reps, w, right ->
                logging = false
                onQuickLog(n, sets, reps, w, right)
            }
        }
    }
}

/**
 * The [step] a row under Learn in this order was tapped for, where its page was scrolled to then, and where its large title
 * was. The step's page opens there, and as every step's page takes the room of the ladder's longest name and How to do it
 * ([Tallest]), the ladder and the figure stay where they were, and a small bar showing stays up.
 */
private class LadderTap(val step: String, val scroll: Int, title: LargeTitle) {
    val top = title.top
    val bottom = title.bottom
    val back = title.back
}

private var ladderTap: LadderTap? = null

/** [content], a [Txt] in [style], given the room the tallest of [texts] would take in its place; with no [texts], just [content]. */
@Composable
private fun Tallest(texts: List<String>?, style: androidx.compose.ui.text.TextStyle, content: @Composable () -> Unit) {
    if (texts == null) return content()
    Box {
        androidx.compose.runtime.CompositionLocalProvider(LocalLargeTitle provides null) {
            for (t in texts) Txt(t, style, Modifier.drawWithContent {}.clearAndSetSemantics {})
        }
        content()
    }
}

/** The ladder [id] sits on, easiest first: the step to master before it and the one that comes next are named, and each other step opens its page. */
@Composable
private fun Ladder(steps: List<String>, id: String, name: (String) -> String, onOpen: (String) -> Unit) {
    val p = LocalPalette.current
    val at = steps.indexOf(Ladders.step(id))
    GroupHeader("Learn in this order")
    Group {
        steps.forEachIndexed { i, step ->
            GroupRow(first = i == 0, onClick = if (step == id) null else ({ onOpen(step) })) {
                Txt("${i + 1}", Type.body.tabular(), Modifier.width(Space.xl), color = p.fg2)
                Txt(name(step), if (i == at) Type.headline else Type.body, Modifier.weight(1f), color = if (i == at) p.fg else p.fg2)
                when (i) {
                    at - 1 -> "Master first"
                    at -> if (step == id) "This one" else if (id.startsWith("weighted_")) "Without weight" else "Without help"
                    at + 1 -> "Next"
                    else -> null
                }?.let { Txt(it, Type.subhead, color = if (i == at) p.accent else p.fg2) }
                if (step != id) Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
            }
        }
    }
}

/**
 * The page's half from his log: his estimated and tested 1RM over time, or against body weight or other lifters, then what
 * comes next and his last workout. [onRecordMax] opens a quick log of one single, while [canQuickLog].
 */
@Composable
private fun ColumnScope.Logged(
    state: AppState, log: ExerciseLog, onLogWeight: () -> Unit, onSaveMeta: ((ExerciseMeta) -> Unit)?,
    female: Boolean, birthYear: Int?, today: LocalDate, onStrength: () -> Unit, initialView: Int,
    canQuickLog: Boolean, onRecordMax: () -> Unit,
) {
    val p = LocalPalette.current
    val isBodyweight = isCalisthenics(log.id)
    // Each session's best of the two weeks up to it, so a light day (GZCLP's T2) never reads as lost strength.
    val own = log.bests
    val bests = recentBests(own)
    // 0 Weight, 1 Per body weight, 2 Percentile, which only the competition lifts have.
    var view by rememberSaveable { mutableStateOf(initialView) }
    val normLift = NormLift.of(log.id)
    val relative = view == 1
    val factor = bodyweightFactor(log.id, state.exerciseMeta[log.id]) ?: 1.0
    val defaultFactor = defaultBodyweightFactor(log.id) ?: 1.0
    var editingFactor by rememberSaveable { mutableStateOf(false) }
    var factorInput by rememberSaveable { mutableStateOf((factor * 100).roundToInt().toString()) }

        if (log.id in Catalog.hold) HoldProgress(log)
        if (bests.isNotEmpty()) {
            GroupHeader("Progress", inset = 0.dp)
            Segmented(listOfNotNull("Weight", "Per body weight", normLift?.let { "Percentile" }), view, { view = it })
        }
        val current = rated(log)
        if (normLift != null && current != null && view == 2) LiftStanding(normLift, current, state.peer(female, birthYear, today), onLogWeight, onStrength)
        else if (bests.isNotEmpty() && relative) RelativeStrength(state, bests, own, onLogWeight)
        else if (bests.isNotEmpty()) {
            val first = bests.first()
            val last = bests.last()
            val delta = last.e1rm - first.e1rm
            val change = when {
                bests.size == 1 -> null
                delta > 0 -> "up $delta lb since ${Fmt.shortDate(first.at)}"
                delta < 0 -> "down ${-delta} lb since ${Fmt.shortDate(first.at)}"
                else -> "same as ${Fmt.shortDate(first.at)}"
            }
            val tested = testedMax(log)
            Spacer(Modifier.height(Space.lg))
            if (tested == null) Row(verticalAlignment = Alignment.Bottom) {
                Txt(Fmt.lb(last.e1rm), Type.title1)
                Spacer(Modifier.width(Space.sm))
                Txt("estimated 1RM" + (change?.let { ", $it" } ?: ""), Type.subhead, Modifier.padding(bottom = 4.dp), p.fg2)
            } else Row {
                // Side by side, each named in full: an estimate from reps is not a weight he has lifted.
                MaxStat(Fmt.lb(last.e1rm), "Estimated 1RM", change, Modifier.weight(1f))
                MaxStat(Fmt.lb(tested.lb), "Tested 1RM", "Heaviest single, ${Fmt.shortDate(tested.at)}", Modifier.weight(1f))
            }
            Spacer(Modifier.height(Space.md))
            val maxes = testedMaxes(log, bests.map { it.at })
            LineChart(
                listOfNotNull(
                    bests.map { Pt(it.at, it.e1rm.toFloat()) } to p.accent, bests.map { Pt(it.at, it.topWeight.toFloat()) } to p.fg2,
                    maxes.takeIf { it.isNotEmpty() }?.let { m -> m.map { Pt(it.at, it.lb.toFloat()) } to p.fg },
                ),
                listOfNotNull("Est.", "Top", "Tested".takeIf { maxes.isNotEmpty() }),
                title = "Estimated 1RM",
                rings = bests.filter { it.topOnly }.mapTo(HashSet()) { it.at },
                // Each workout's own numbers stay in the readout, where the line shows a better day before it.
                note = { t ->
                    val (b, o) = bests.zip(own).first { it.first.at == t }
                    if (b.e1rm == o.e1rm && b.topWeight == o.topWeight) null else "That workout: Est. ${Fmt.lb(o.e1rm)}, Top ${Fmt.lb(o.topWeight)}"
                },
            )
            if (bests.size > 1) GroupFooter("Each point is your best of the two weeks up to it, so a light day does not pull it down.")
            if (!isBodyweight) {
                Spacer(Modifier.height(Space.lg))
                PillButton("Record a max", onRecordMax, Modifier.fillMaxWidth(), icon = Icons.plus, enabled = canQuickLog)
                GroupFooter(if (canQuickLog) "Log a single: your heaviest is your tested 1RM." else "Opens again once this workout ends.")
            }
        }

        if (isBodyweight && log.id !in Catalog.hold) {
            GroupHeader("Bodyweight factor")
            Group {
                if (editingFactor) {
                    GroupRow(first = true) {
                        Column(Modifier.weight(1f)) {
                            Txt("Factor (%)", Type.headline)
                            Txt("Default ${(defaultFactor * 100).roundToInt()}%", Type.footnote, color = p.fg2)
                        }
                        BasicTextField(
                            value = factorInput,
                            onValueChange = { factorInput = it.filter { ch -> ch.isDigit() } },
                            textStyle = Type.subhead.tabular().copy(color = p.fg, textAlign = TextAlign.End),
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Done),
                            keyboardActions = KeyboardActions(onDone = {
                                val pct = factorInput.toIntOrNull()
                                if (pct != null && pct > 0) {
                                    val newFactor = pct / 100.0
                                    onSaveMeta?.invoke(ExerciseMeta(exercise = log.id, bodyweightFactor = newFactor))
                                }
                                editingFactor = false
                            }),
                            modifier = Modifier.width(60.dp),
                        )
                    }
                    GroupRow(first = false, onClick = {
                        val pct = factorInput.toIntOrNull()
                        if (pct != null && pct > 0) {
                            val newFactor = pct / 100.0
                            onSaveMeta?.invoke(ExerciseMeta(exercise = log.id, bodyweightFactor = newFactor))
                        }
                        editingFactor = false
                    }) {
                        Txt("Save factor", Type.body, color = p.accent)
                    }
                } else {
                    GroupRow(first = true, onClick = { editingFactor = true }) {
                        Txt("Bodyweight factor", Type.headline, Modifier.weight(1f))
                        Txt("${(factor * 100).roundToInt()}%", Type.subhead.tabular(), color = p.fg2)
                        Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
                    }
                }
            }
        }

        val now = buildList {
            addAll(nextTime(state, log.id))
            if (isBodyweight && log.id !in Catalog.hold) {
                val prog = calisthenicsProgression(log.id, log.last.second, state.exerciseMeta[log.id])
                add("Progression" to prog.suggestion)
            }
        }
        if (now.isNotEmpty()) {
            GroupHeader("Next time")
            Group {
                now.forEachIndexed { i, (k, v) ->
                    GroupRow(first = i == 0) {
                        Txt(k, Type.body, Modifier.weight(1f), maxLines = 1)
                        Txt(v, Type.body.tabular(), color = p.fg2)
                    }
                }
            }
        }

        val (session, sets) = log.last
        GroupHeader("Last workout · ${session.title}, ${Fmt.date(session.startedAt)}")
        // A top-sets line is one set and a count, never that many sets at its weight.
        val top = sets.singleOrNull()?.takeIf { it.sets != null }
        if (top == null) SetList(sets.sortedWith(compareBy({ it.tier }, { it.setIndex })))
        else Group {
            GroupRow(first = true) {
                Txt("Top set", Type.body, Modifier.weight(1f))
                Txt("${Fmt.lb(top.weight)} × ${Fmt.reps(top.reps)}", Type.body.tabular(), color = p.fg2)
            }
            GroupRow(first = false) {
                Txt("Sets", Type.body, Modifier.weight(1f))
                Txt("${top.sets}", Type.body.tabular(), color = p.fg2)
            }
        }
}

/** A hold's progress: its longest hold of each workout in seconds, the weight held in each point's readout. */
@Composable
private fun HoldProgress(log: ExerciseLog) {
    val p = LocalPalette.current
    val holds = remember(log) { log.holds() }
    val last = holds.lastOrNull() ?: return
    GroupHeader("Progress", inset = 0.dp)
    Spacer(Modifier.height(Space.lg))
    Row(verticalAlignment = Alignment.Bottom) {
        Txt("${last.topReps}\u00A0s", Type.title1)
        Spacer(Modifier.width(Space.sm))
        Txt("longest hold last workout, at ${Fmt.lb(last.topWeight)}", Type.subhead, Modifier.padding(bottom = 4.dp), p.fg2)
    }
    Spacer(Modifier.height(Space.md))
    LineChart(
        listOf(holds.map { Pt(it.at, it.topReps.toFloat()) } to p.accent), listOf("Held"), unit = "", value = { "${it.roundToInt()}\u00A0s" }, title = "Longest hold",
        rings = holds.filter { it.topOnly }.mapTo(HashSet()) { it.at },
        note = { t -> holds.firstOrNull { it.at == t }?.let { "At ${Fmt.lb(it.topWeight)}" } },
    )
}

/** One of the page's two maxes: its weight, what it is, and a line under that. Read aloud as one, named first. */
@Composable
private fun MaxStat(value: String, what: String, note: String?, modifier: Modifier) {
    val p = LocalPalette.current
    Column(modifier.clearAndSetSemantics { contentDescription = listOfNotNull("$what $value", note).joinToString(", ") }) {
        Txt(value, Type.title1)
        Txt(what, Type.subhead, color = p.fg2, maxLines = 1)
        if (note != null) Txt(note, Type.footnote, color = p.fg2, maxLines = 1)
    }
}

/** A single he logged: [lb] lifted once in the session at [at]. */
data class Single(val at: OffsetDateTime, val lb: Int)

/**
 * Each session's heaviest single of [log], oldest first: a set of one rep with weight on the bar. None for a bodyweight move,
 * whose set weight is not its load. The log cannot tell a max attempt from a programmed single (GZCLP's 10×1+), so both count.
 */
fun singles(log: ExerciseLog): List<Single> =
    if (isCalisthenics(log.id)) emptyList()
    else log.sessions.mapNotNull { (s, sets) -> sets.filter { it.actualReps == 1 && it.weight > 0 }.maxOfOrNull { it.weight }?.let { Single(s.startedAt, it) } }

/** His tested 1RM: the heaviest single he has logged, on the first day he lifted it. */
fun testedMax(log: ExerciseLog): Single? = singles(log).fold(null as Single?) { best, s -> if (best == null || s.lb > best.lb) s else best }

/**
 * His tested 1RM over time, at each of [times] (the chart's sessions) from his first single on: it holds until a heavier
 * single beats it, so its line runs to the latest session beside the others.
 */
fun testedMaxes(log: ExerciseLog, times: List<OffsetDateTime>): List<Single> {
    val singles = singles(log)
    return times.mapNotNull { t -> singles.filter { !it.at.isAfter(t) }.maxOfOrNull { it.lb }?.let { Single(t, it) } }
}

/** What a standing ranks: [lb], from his heaviest recent single when [tested], else his best estimated 1RM. */
data class Rated(val lb: Int, val tested: Boolean) {
    /** "Tested 1RM 315 lb" or "Estimated 1RM 320 lb". */
    val what: String get() = "${if (tested) "Tested" else "Estimated"} 1RM $lb lb"
}

/**
 * The number [log]'s standing ranks, from its last [STANDING_DAYS] days: the higher of his heaviest single and the best
 * estimated 1RM of his sets of two or more. A single counts as the weight lifted, as the peers' judged singles do, where Epley
 * would add a thirtieth; and the higher one, so a light programmed single never pulls him under what his reps show.
 */
fun rated(log: ExerciseLog): Rated? {
    val from = log.bests.lastOrNull()?.at?.minusDays(STANDING_DAYS) ?: return null
    val done = log.sessions.filter { !it.first.startedAt.isBefore(from) }.flatMap { it.second }.filter { it.actualReps > 0 }
    val single = done.filter { it.actualReps == 1 && it.weight > 0 }.maxOfOrNull { it.weight }
    val estimate = done.filter { it.actualReps > 1 }.maxOfOrNull { epley(it.weight, it.actualReps) }
    return if (single != null && single >= (estimate ?: 0)) Rated(single, true) else estimate?.let { Rated(it, false) }
}

/** Each competition lift's [rated] number; a lift never logged is left out. */
fun AppState.ratedLifts(): Map<NormLift, Rated> {
    val logs = exerciseLogs().associateBy { it.id }
    return NormLift.lifts.mapNotNull { l -> logs[l.id]?.let(::rated)?.let { l to it } }.toMap()
}

/** What [ex] does next in the program being run: GZCLP's tiers, a split's waves, or the preset cycle; other programs' progress stays hidden. */
fun nextTime(state: AppState, ex: String): List<Pair<String, String>> = buildList {
    val program = state.program
    when {
        program.gzclp -> listOf(Tier.T1, Tier.T2, Tier.T3).forEach { t ->
            state.gz[ex to t]?.let { add("GZCLP ${t.label}" to "${Schemes.of(t)[it.stage].display} at ${Fmt.lb(it.weight)}") }
        }
        // A split's cycle per sets × reps, labeled by its wave, e.g. "5 × 8·6·5".
        program.custom -> state.custom.filterKeys { it.first == ex }.forEach { (k, c) ->
            val wave = Wave.of(k.second) ?: return@forEach
            add(wave.display to "Week ${c.week + 1} of ${wave.weeks.size}, ${wave.weeks[c.week].display} at ${Fmt.lb(Cycle.weight(c, state.step(ex)))}")
        }
        else -> state.cycle[ex]?.let { c ->
            add("Cycle" to "Week ${c.week + 1} of ${Cycle.weeks.size}, ${Cycle.weeks[c.week].display} at ${Fmt.lb(Cycle.weight(c, state.step(ex)))}")
        }
    }
}

/** The lift's estimated 1RM as a multiple of body weight over time. */
@Composable
private fun RelativeStrength(state: AppState, bests: List<SessionBest>, own: List<SessionBest>, onLogWeight: () -> Unit) {
    val p = LocalPalette.current
    val daily = state.dailyBodyWeight()
    val rs = ratios(bests, daily)
    val owns = ratios(own, daily).associateBy { it.at }
    Spacer(Modifier.height(Space.lg))
    if (rs.isEmpty()) {
        Txt("No body weight yet", Type.headline)
        Txt(
            if (daily.isNotEmpty()) "All before your first weigh-in on ${Fmt.shortDate(state.weighIns().first().at)}" else "Log your body weight to see this lift per body weight.",
            Type.subhead, Modifier.padding(top = Space.xs), p.fg2,
        )
        Spacer(Modifier.height(Space.lg))
        PillButton("Log weight", onLogWeight, Modifier.fillMaxWidth(), icon = Icons.plus)
        return
    }
    val first = rs.first()
    val last = rs.last()
    val delta = last.ratio - first.ratio
    Column {
        Txt(Fmt.ratio(last.ratio), Type.title1)
        Txt(
            "body weight" + when {
                rs.size == 1 -> ""
                delta >= 0.005 -> ", up ${"%.2f".format(delta)} since ${Fmt.shortDate(first.at)}"
                delta <= -0.005 -> ", down ${"%.2f".format(-delta)} since ${Fmt.shortDate(first.at)}"
                else -> ", same as ${Fmt.shortDate(first.at)}"
            },
            Type.subhead, color = p.fg2,
        )
    }
    Spacer(Modifier.height(Space.md))
    LineChart(
        listOf(rs.map { Pt(it.at, it.ratio.toFloat()) } to p.accent), listOf(""), title = "Estimated 1RM per body weight", unit = "×", minSpan = 0.3f, value = { Fmt.ratio(it.toDouble()) },
        note = { t -> owns[t]?.takeIf { o -> Fmt.ratio(o.ratio) != Fmt.ratio(rs.first { it.at == t }.ratio) }?.let { "That workout: ${Fmt.ratio(it.ratio)}" } },
    )
    GroupFooter("Estimated 1RM ${Fmt.lb(last.e1rm)} at ${Fmt.lb(last.bodyWeight)} body weight")
    val left = bests.size - rs.size
    if (left > 0) GroupFooter("$left earlier ${if (left == 1) "workout" else "workouts"} before your first weigh-in")
}

/** An accent "+ label" row at the end of a group. */
@Composable
fun AddRow(text: String, first: Boolean, onClick: () -> Unit) {
    val p = LocalPalette.current
    GroupRow(first = first, onClick = onClick) {
        Icon(Icons.plus, p.accent, 20.dp)
        Spacer(Modifier.width(Space.sm))
        Txt(text, Type.body, color = p.accent)
    }
}

@Composable
fun BodyWeightScreen(
    state: AppState, today: LocalDate, onBack: () -> Unit, onLog: () -> Unit, onEdit: (BodyWeight) -> Unit,
    deleting: Deletion? = null, onDelete: (Deletion) -> Unit = {},
) {
    val p = LocalPalette.current
    val entries = state.weighIns()
    val daily = state.dailyBodyWeight()
    ScreenFrame(bottom = { BottomBar { PillButton("Log weight", onLog, Modifier.weight(1f), primary = true, icon = Icons.plus) } }) {
        NavRow(onBack)
        Txt("Body weight", Type.largeTitle)
        if (entries.isEmpty()) {
            Spacer(Modifier.height(Space.lg))
            Txt("No weigh-ins yet", Type.headline)
            Txt("Log your first weigh-in to see your trend.", Type.subhead, Modifier.padding(top = Space.xs), p.fg2)
            return@ScreenFrame
        }
        val avg = sevenDayAverage(daily)
        // The chart plots each day at its counted weigh-in's time.
        val dayAt = entries.groupBy { it.at.toLocalDate() }.mapValues { it.value.first().at }
        val firstAvg = avg.firstEntry()
        val lastAvg = avg.lastEntry()
        if (firstAvg != null && lastAvg != null) {
            val delta = lastAvg.value - firstAvg.value
            Spacer(Modifier.height(Space.lg))
            Column {
                Txt(Fmt.lb(lastAvg.value), Type.title1)
                Txt(
                    "7-day average" + when {
                        avg.size == 1 -> ""
                        delta >= 0.05 -> ", up ${Fmt.tenths(delta)} lb since ${Fmt.shortDate(dayAt.getValue(firstAvg.key))}"
                        delta <= -0.05 -> ", down ${Fmt.tenths(-delta)} lb since ${Fmt.shortDate(dayAt.getValue(firstAvg.key))}"
                        else -> ", same as ${Fmt.shortDate(dayAt.getValue(firstAvg.key))}"
                    },
                    Type.subhead, color = p.fg2,
                )
            }
        }
        Spacer(Modifier.height(Space.md))
        LineChart(
            listOf(
                daily.map { (d, v) -> Pt(dayAt.getValue(d), v.toFloat()) } to p.fg2,
                avg.map { (d, v) -> Pt(dayAt.getValue(d), v.toFloat()) } to p.accent,
            ),
            listOf("Day", "Avg"), title = "Body weight", minSpan = 6f, value = { Fmt.tenths(it.toDouble()) }, widths = listOf(1.5.dp, 2.5.dp),
        )
        GroupHeader("Weigh-ins")
        Group {
            entries.asReversed().forEachIndexed { i, w ->
                val counted = dayAt[w.at.toLocalDate()] == w.at
                val target = Deletion.WeighIn(w.id)
                key(target) {
                    SwipeToDelete("Delete", deleting == target, { onDelete(target) }) {
                        GroupRow(first = i == 0, onClick = { onEdit(w) }) {
                            Column(Modifier.weight(1f)) {
                                Txt(Fmt.weighInTime(w.at, today), Type.body, maxLines = 1)
                                if (!counted) Txt("Later that day, not counted", Type.footnote, color = p.fg2, maxLines = 1)
                            }
                            Txt(Fmt.lb(w.lb), Type.body.tabular(), Modifier.padding(start = Space.sm))
                            Icon(Icons.chevronRight, p.fg3, 20.dp, Modifier.padding(start = Space.xs))
                        }
                    }
                }
            }
        }
    }
}
