package dev.gzclp.tracker.ui

import androidx.compose.ui.graphics.graphicsLayer

import androidx.compose.animation.core.tween
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.RowScope

import androidx.compose.animation.core.EaseOutCubic

import androidx.compose.animation.core.Animatable

import dev.gzclp.tracker.log.bestSoFar
import dev.gzclp.tracker.log.effectiveLoad
import dev.gzclp.tracker.log.snapshotBodyweight
import dev.gzclp.tracker.log.pastBest
import dev.gzclp.tracker.log.isRecord
import dev.gzclp.tracker.log.repsText
import dev.gzclp.tracker.log.count
import dev.gzclp.tracker.log.holdRecord
import androidx.compose.runtime.withFrameNanos
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.launch

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.layout.ime
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.font.FontWeight
import dev.gzclp.tracker.log.shouldSuggest
import dev.gzclp.tracker.log.strengthSuggestion
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Progression
import dev.gzclp.tracker.engine.Cycle
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.engine.Warmup
import dev.gzclp.tracker.log.SetLogged
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Exercise
import dev.gzclp.tracker.log.SetKey
import dev.gzclp.tracker.ui.Type.tabular
import java.time.Duration
import java.time.OffsetDateTime

/**
 * A full-height screen: scrolling content below the status bar, optional bottom bar; [scroll] is where it is scrolled to, and
 * [title] its large title's place, which shows it small in a bar once it has scrolled away.
 */
@Composable
fun ScreenFrame(
    bottom: (@Composable () -> Unit)? = null,
    scroll: androidx.compose.foundation.ScrollState = rememberScrollState(),
    title: LargeTitle = rememberSaveable(saver = titleSaver) { LargeTitle() },
    content: @Composable ColumnScope.() -> Unit,
) = Frame(bottom, title) {
    Column(
        Modifier.fillMaxSize().verticalScroll(scroll).padding(horizontal = Space.lg).padding(top = LocalTopInset.current, bottom = Space.x3 + LocalBottomInset.current),
        content = content,
    )
}

/** Where the title was, kept with the scroll: a page back from under a pushed one shows its bar from its first frame, not fading in over the rows. */
internal val titleSaver = androidx.compose.runtime.saveable.listSaver<LargeTitle, Any>(
    { listOf(it.text, it.bottom, it.top) },
    { l -> LargeTitle().apply { text = l[0] as String; bottom = l[1] as Float; top = l[2] as Float } },
)

/** A [ScreenFrame] whose items compose only as they scroll into view, for a page with a long list below the fold. */
@Composable
fun LazyScreenFrame(bottom: (@Composable () -> Unit)? = null, state: androidx.compose.foundation.lazy.LazyListState = androidx.compose.foundation.lazy.rememberLazyListState(), content: LazyListScope.() -> Unit) =
    // A list whose place outlives it (a tab's, hoisted above a pushed page) comes back with the bar as it left it.
    Frame(bottom, remember(state) { bars.getOrPut(state, ::LargeTitle) }) {
    LazyColumn(Modifier.fillMaxSize(), state, contentPadding = PaddingValues(start = Space.lg, top = LocalTopInset.current, end = Space.lg, bottom = Space.x3 + LocalBottomInset.current), content = content)
}

/**
 * Tells the bar the large title is above the screen once [list] has scrolled past it, named [title]: come back to a list scrolled down and
 * the title's item is not composed to say so itself, and the bar would stay hidden.
 */
@Composable
internal fun TitleAbove(list: androidx.compose.foundation.lazy.LazyListState, title: String) {
    val bar = LocalLargeTitle.current ?: return
    val past by remember(list) { derivedStateOf { list.firstVisibleItemIndex > 0 } }
    if (past) SideEffect { if (bar.text.isEmpty()) bar.text = title; bar.bottom = Float.NEGATIVE_INFINITY }
}

/**
 * Each kept list's [LargeTitle], which its [Frame]'s inline bar goes by, for as long as its state is held: so a list composed
 * again where it was left starts with its bar as it was, whole, not fading in over the rows. Only a later scroll past the
 * title fades it.
 */
private val bars = java.util.WeakHashMap<androidx.compose.foundation.lazy.LazyListState, LargeTitle>()

/** Whether the small bar shows the title (and Back): it has scrolled under the bar, outside a page of [Pages], whose fixed header holds the bar. */
@Composable
private fun LargeTitle.inBar(): Boolean {
    val under by remember(this) { androidx.compose.runtime.derivedStateOf { bottom < top } }
    return under && LocalPages.current == null
}

@Composable
private fun Frame(bottom: (@Composable () -> Unit)?, title: LargeTitle, scroller: @Composable () -> Unit) {
    val p = LocalPalette.current
    val barPx = with(androidx.compose.ui.platform.LocalDensity.current) { 44.dp.toPx() }
    val inline = title.inBar()
    // Liquid Glass floats the bottom bar over the page, which scrolls on under it and under the tab bar below.
    val b = rememberBackdrop()
    val below = LocalBottomInset.current
    var bar by remember { androidx.compose.runtime.mutableIntStateOf(0) }
    val density = androidx.compose.ui.platform.LocalDensity.current
    // With no bottom bar of its own, the page still clears what floats below it: without this a tab's last rows stopped under the tab bar.
    val inset = if (b == null || bottom == null) below else with(density) { bar.toDp() }
    // Status bar inset outside the scroll, so content clips below it instead of scrolling under the clock.
    Column(Modifier.fillMaxSize().page().windowInsetsPadding(WindowInsets.statusBars).imePadding()) {
        Box(Modifier.weight(1f).fillMaxWidth().onGloballyPositioned { title.top = it.positionInRoot().y + barPx }) {
            Box(Modifier.matchParentSize().backdropSource(b)) {
                androidx.compose.runtime.CompositionLocalProvider(
                    LocalLargeTitle provides title, LocalBottomInset provides inset,
                    content = scroller,
                )
            }
            androidx.compose.runtime.CompositionLocalProvider(LocalBackdrop provides b) {
                // Once the large title scrolls under it, the title shows small in a bar, as iOS collapses it, with the page's Back
                // where its own was; not in a page of [Pages], whose fixed header above already holds the screen's bar.
                androidx.compose.animation.AnimatedVisibility(inline, enter = androidx.compose.animation.fadeIn(), exit = androidx.compose.animation.fadeOut()) {
                    Column(Modifier.fillMaxWidth().then(if (b != null) Modifier.scrollEdge() else Modifier.background(p.bg))) {
                        val back = title.back
                        Box(Modifier.fillMaxWidth().height(44.dp)) {
                            // Clear of Back on both sides, so the title stays centred.
                            Box(Modifier.matchParentSize().padding(horizontal = if (back == null) Space.x4 else Space.lg + 44.dp + Space.xs), contentAlignment = Alignment.Center) {
                                Txt(title.text, Type.headline, maxLines = 1)
                            }
                            if (back != null) IconButton(Icons.chevronLeft, "Back", back, Modifier.align(Alignment.CenterStart).padding(start = Space.lg))
                        }
                        // In Liquid Glass a scroll edge fades the page out under the bar instead of a hairline.
                        if (b != null) Spacer(Modifier.height(ScrollEdgeFade)) else Box(Modifier.fillMaxWidth().height(1.dp).background(p.separator))
                    }
                }
                // One scroll edge from above the bar down to the screen's edge: the page fades out above the bar's glass buttons, and the
                // floating tab bar sits on the wallpaper, not on a second pane of glass.
                if (b != null && bottom != null) Column(
                    Modifier.align(Alignment.BottomCenter).fillMaxWidth().onSizeChanged { bar = it.height }.scrollEdge(up = true),
                ) {
                    Spacer(Modifier.height(ScrollEdgeFade))
                    bottom()
                    Spacer(Modifier.height(below))
                }
            }
        }
        if (b == null) bottom?.invoke()
    }
}

@Composable
fun NavRow(onBack: (() -> Unit)? = null, trailing: @Composable () -> Unit = {}) {
    val title = LocalLargeTitle.current
    // The small bar has this Back too, once the title has scrolled under it; then this one, under the bar or above the screen, is
    // left out for TalkBack, so Back is one button.
    val inBar = title != null && onBack != null && title.inBar()
    if (title != null && onBack != null) androidx.compose.runtime.DisposableEffect(title, onBack) {
        title.back = onBack
        onDispose { if (title.back === onBack) title.back = null }
    }
    Row(Modifier.fillMaxWidth().height(52.dp).padding(top = Space.xs), verticalAlignment = Alignment.CenterVertically) {
        if (onBack != null) IconButton(Icons.chevronLeft, "Back", onBack, Modifier.padding(start = 0.dp).then(if (inBar) Modifier.clearAndSetSemantics {} else Modifier))
        Spacer(Modifier.weight(1f))
        trailing()
    }
}

@Composable
fun SetupScreen(onStart: (Map<Lift, Int>, String) -> Unit, onRestore: () -> Unit, message: String?, initial: Map<Lift, String> = emptyMap(), initialProgram: String = Programs.GZCLP) {
    val p = LocalPalette.current
    val values = remember { mutableStateMapOf<Lift, String>().apply { putAll(initial) } }
    var program by rememberSaveable { mutableStateOf(initialProgram) }
    val parsed = parseFiveRms(values)
    val ready = parsed.values.all { it != null }
    ScreenFrame(bottom = {
        BottomBar {
            PillButton("Restore log", onRestore, Modifier.weight(1f))
            PillButton("Start program", { onStart(parsed.mapValues { it.value!! }, program) }, Modifier.weight(1f), primary = true, enabled = ready)
        }
    }) {
        Spacer(Modifier.height(Space.x4))
        Txt("Starting weights", Type.largeTitle)
        Spacer(Modifier.height(Space.sm))
        Txt(
            "Enter a recent 5RM for each lift.",
            Type.body, color = p.fg2,
        )
        Spacer(Modifier.height(Space.xxl))
        FiveRmRows(values, program)
        if (message != null) GroupFooter(message, color = p.red)
        else if (!ready) GroupFooter("Enter all four 5RMs to start.")
        GroupHeader("Program")
        ProgramPicker(program) { program = it }
    }
}

/** Each lift's typed 5-rep max when it is one, a whole number of pounds from 20 to 1500; null where it is missing or out of range. */
fun parseFiveRms(values: Map<Lift, String>): Map<Lift, Int?> = Lift.entries.associateWith { values[it]?.toIntOrNull()?.takeIf { v -> v in 20..1500 } }

/** A recent 5-rep max typed into [values] for each lift, each row showing what [program] starts that lift at. */
@Composable
fun FiveRmRows(values: MutableMap<Lift, String>, program: String) {
    val p = LocalPalette.current
    val parsed = parseFiveRms(values)
    val gzclp = Programs.of(program).gzclp
    Group {
        Lift.entries.forEachIndexed { i, lift ->
            GroupRow(first = i == 0) {
                // Two lines tall even before a 5RM is typed, so the row keeps its height and the name stays centered.
                val twoLines = with(androidx.compose.ui.platform.LocalDensity.current) { Type.headline.lineHeight.toDp() + Type.footnote.lineHeight.toDp() }
                Column(Modifier.weight(1f).heightIn(min = twoLines), verticalArrangement = Arrangement.Center) {
                    Txt(lift.label, Type.headline)
                    val rm = parsed[lift]
                    if (rm != null) Txt(
                        if (gzclp) "T1 ${Fmt.lb(Progression.t1FromFiveRm(rm))} · T2 ${Fmt.lb(Progression.t2FromFiveRm(rm))}"
                        else "Week 1 at ${Fmt.lb(Cycle.baseFromFiveRm(rm))}",
                        Type.footnote, color = p.fg2,
                    )
                }
                NumberField(values[lift].orEmpty(), { v -> values[lift] = v.filter(Char::isDigit).take(4) }, last = i == Lift.entries.lastIndex, placeholder = "5RM", label = "${lift.label} 5-rep max")
                Txt(" lb", Type.body, color = p.fg2)
            }
        }
    }
}

@Composable
fun ProgramPicker(selected: String, onSelect: (String) -> Unit) {
    val p = LocalPalette.current
    Group {
        Programs.all.forEachIndexed { i, prog ->
            GroupRow(first = i == 0, onClick = { onSelect(prog.id) }) {
                Column(Modifier.weight(1f)) {
                    Txt(prog.name, Type.body)
                    Txt("${prog.days.size} days · " + if (prog.gzclp) "T1, T2, T3 progression" else "3-week cycle", Type.footnote, color = p.fg2)
                }
                if (prog.id == selected) Icon(Icons.check, p.accent, 20.dp)
            }
        }
    }
}

/** A number in a filled field, [width] wide or wider when large text or a long number needs it, with [CARET] room for the caret. */
@Composable
fun NumberField(
    value: String,
    onChange: (String) -> Unit,
    last: Boolean = true,
    modifier: Modifier = Modifier,
    placeholder: String = "0",
    width: Dp = 88.dp,
    color: Color = LocalPalette.current.fg,
    onCommit: () -> Unit = {},
    label: String? = null,
    keyboardType: KeyboardType = KeyboardType.Number,
    fill: Color = LocalPalette.current.fill,
    mark: String? = null,
) {
    val p = LocalPalette.current
    val focus = LocalFocusManager.current
    var focused by remember { mutableStateOf(false) }
    // Re-asks as the keyboard slides up, so the field ends in the shrunken viewport, not behind a bottom bar.
    val bring = remember { BringIntoViewRequester() }
    val ime = WindowInsets.ime.getBottom(LocalDensity.current)
    LaunchedEffect(focused, ime) { if (focused) bring.bringIntoView() }
    val markWidth = if (mark != null) markWidth() else 0.dp
    val need = textWidth(value.ifEmpty { placeholder }, Type.body.tabular()) + Space.md * 2 + CARET + markWidth
    Box(modifier.bringIntoViewRequester(bring).width(maxOf(width, need)).heightIn(min = 44.dp).clip(RoundedCornerShape(Radius.md)).background(fill).padding(horizontal = Space.md), contentAlignment = Alignment.CenterEnd) {
        if (mark != null) Txt(mark, Type.footnote, Modifier.align(Alignment.CenterStart).clearAndSetSemantics {}, p.fg2, maxLines = 1)
        if (value.isEmpty()) Txt(placeholder, Type.body.tabular(), color = p.fg3, align = TextAlign.End)
        BasicTextField(
            value, onChange,
            Modifier.fillMaxWidth().padding(start = markWidth)
                .onFocusChanged { if (focused && !it.isFocused) onCommit(); focused = it.isFocused }
                .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier),
            textStyle = Type.body.tabular().copy(color = color, textAlign = TextAlign.End),
            singleLine = true, cursorBrush = SolidColor(p.accent),
            keyboardOptions = KeyboardOptions(keyboardType = keyboardType, imeAction = if (last) ImeAction.Done else ImeAction.Next),
            keyboardActions = KeyboardActions(onDone = { focus.clearFocus() }),
        )
    }
}

/** "T1 · 5×3+" or "Week 2 of 3 · 3×10". */
fun Exercise.detail(): String =
    if (tier.cyclic) "Week ${(week ?: 0) + 1} of ${weeks.size} · ${scheme.display}" else "${tier.label} · ${scheme.display}"

/** Warm-ups go before a GZCLP T1 lift and before a split's barbell lift on a week of 6 reps or fewer. */
fun Exercise.warmsUp(): Boolean = tier == Tier.T1 || (tier == Tier.CUSTOM && id in Catalog.barbell && scheme.reps <= 6)

@Composable
fun HomeScreen(
    state: AppState,
    onStart: () -> Unit,
    onEditWeight: (Exercise) -> Unit,
    onUseSuggestion: (Exercise, Int) -> Unit = { e, _ -> onEditWeight(e) },
    onStartOpen: () -> Unit = {},
    onStartTop: () -> Unit = {},
    onQuickLog: (name: String, sets: Int, reps: Int, weight: Int?, right: Int?) -> Unit = { _, _, _, _, _ -> },
    now: () -> java.time.OffsetDateTime = java.time.OffsetDateTime::now,
    onUpcoming: () -> Unit = {},
    /** The streak on a day; null shows no streak row. */
    streakOf: ((java.time.LocalDate) -> dev.gzclp.tracker.log.Streak)? = null,
) {
    val p = LocalPalette.current
    val day = state.nextDay
    val exercises = state.exercises(day).map(LocalPlates.current::prescribe)
    var showOpenSessionSheet by remember { mutableStateOf(false) }
    var showQuickLog by remember { mutableStateOf(false) }
    var quickLogs by remember { mutableStateOf(0) }
    val menu = remember { StartMenu() }
    ScreenFrame(bottom = { BottomBar { StartMenuButton(menu, Modifier.weight(1f)) } }) {
        Spacer(Modifier.height(Space.xxl))
        Txt(day.title, Type.largeTitle)
        if (streakOf != null) {
            Spacer(Modifier.height(Space.xs))
            StreakRow(streakOf)
        }
        Spacer(Modifier.height(Space.xxl))
        Group {
            exercises.forEachIndexed { i, ex ->
                val plan = ex.weight
                val suggested = if (plan != null) state.strengthSuggestion(ex) else null
                GroupRow(first = i == 0, onClick = { onEditWeight(ex) }) {
                    Column(Modifier.weight(1f)) {
                        Row {
                            Column(Modifier.weight(1f)) {
                                Txt(ex.name, Type.headline, maxLines = 2)
                                Txt(ex.detail(), Type.footnote, color = p.fg2, maxLines = 1)
                            }
                            Txt(ex.weight?.let(Fmt::lb) ?: "Set weight", Type.headline.tabular(), color = p.accent)
                        }
                        if (plan != null && suggested != null && state.shouldSuggest(ex, suggested)) {
                            Spacer(Modifier.height(Space.xs))
                            StrengthSuggestion(suggested, { onUseSuggestion(ex, suggested) })
                        }
                    }
                }
            }
        }
        Spacer(Modifier.height(Space.xxl))
        UpcomingRow(state, now().toLocalDate(), onUpcoming)
    }
    // Three ways into the day and a quick log off it: the workout itself last, where the button was and the thumb rests.
    StartMenuOptions(
        menu, "Start workout", onStart,
        listOf(
            StartOption("Quick log", "Counts toward your stats, never your program.") { quickLogs++; showQuickLog = true },
            StartOption("Log top sets", "Your best set of each exercise, no clock.", onStartTop),
            StartOption("Open workout", "Train freely, then choose if it counts.") { showOpenSessionSheet = true },
        ),
    )
    Sheet(showOpenSessionSheet, { showOpenSessionSheet = false }) {
        OpenSessionStartSheet(
            state = state,
            onStartFromToday = {
                showOpenSessionSheet = false
                OpenSessionManager.start(fromToday = true, state, onStartOpen)
            },
            onStartBlank = {
                showOpenSessionSheet = false
                OpenSessionManager.start(fromToday = false, state, onStartOpen)
            },
            onDismiss = { showOpenSessionSheet = false },
        )
    }
    Sheet(showQuickLog, { showQuickLog = false }) {
        // Keyed on each opening, so a quick log starts blank but keeps its fields while the sheet slides away.
        androidx.compose.runtime.key(quickLogs) {
            QuickLogSheet(state, now) { name, sets, reps, weight, right ->
                showQuickLog = false
                onQuickLog(name, sets, reps, weight, right)
            }
        }
    }
}
/** What the rest card needs; null when not resting. */
data class RestUi(val remainingSec: Long, val totalSec: Int, val label: String)

@Composable
fun WorkoutScreen(
    state: AppState,
    now: OffsetDateTime,
    rest: RestUi?,
    onLog: (Exercise, Int, Int, Int, Double?, Int?) -> Unit,
    onClear: (Exercise, Int) -> Unit,
    onEditWeight: (Exercise) -> Unit,
    onSwap: (Exercise) -> Unit,
    onSkipRest: () -> Unit,
    onEnd: () -> Unit,
    warmups: Boolean = true,
    onUseSuggestion: (Exercise, Int) -> Unit = { e, _ -> onEditWeight(e) },
    onFinishOpen: (counts: Boolean) -> Unit = { onEnd() },
    onLogTop: (Exercise, weight: Int, reps: Int, sets: Int, right: Int?) -> Unit = { _, _, _, _, _ -> },
    onFinishTop: (added: List<String>) -> Unit = { onEnd() },
) {
    val p = LocalPalette.current
    val a = state.active ?: return
    if (a.top) {
        TopSetsScreen(state, onLogTop, { onClear(it, 1) }, onFinishTop)
        return
    }
    if (a.open) {
        LaunchedEffect(a.id, OpenSessionManager.isActive) { OpenSessionManager.attach(state) }
        OpenSessionScreen(
            state = state,
            now = now,
            onLog = onLog,
            onClear = onClear,
            rest = rest,
            onSkipRest = onSkipRest,
            onFinish = { counts ->
                OpenSessionManager.reset()
                onFinishOpen(counts)
            },
        )
        return
    }
    // The rest timer lives in the fixed bar, never in the list, so logging a set moves no row under the thumb.
    ScreenFrame(bottom = {
        BottomBar {
            RestOr(rest, onSkipRest) { PillButton("End workout", onEnd, it) }
        }
    }) {
        Spacer(Modifier.height(Space.xxl))
        Txt(a.day.title, Type.largeTitle, maxLines = 2)
        Spacer(Modifier.height(Space.xs))
        Txt(Fmt.minutes(Duration.between(a.startedAt, now).seconds), Type.subhead.tabular(), color = p.fg2)
        val exercises = state.sessionExercises().map(LocalPlates.current::prescribe)
        val next = exercises.firstNotNullOfOrNull { ex -> (1..ex.scheme.sets).map { SetKey(ex.id, ex.tier, it) }.firstOrNull { it !in a.sets } }
        // Loaded: a workout just started rises into place, the set pill with its rows. Drawn only, so every row takes a tap from
        // the first frame.
        val motion = LocalMotion.current
        val rise = remember(a.id) { Animatable(if (Effect.Bookends in motion && Duration.between(a.startedAt, now).seconds < 3) 0f else 1f) }
        LaunchedEffect(a.id) {
            if (rise.value < 1f) {
                motion.feel?.lift()
                rise.animateTo(1f, tween(640, easing = EaseOutCubic))
            }
        }
        // One pill for the whole session, so it springs from the last set of one exercise to the first of the next.
        StepPillHost(
            p.bg,
            bleed = Space.sm,
            modifier = Modifier.fillMaxWidth().then(
                if (Effect.Bookends !in motion) Modifier else Modifier.graphicsLayer {
                    translationY = (1f - rise.value) * 56.dp.toPx()
                    alpha = rise.value
                },
            ),
        ) {
            Column {
                exercises.forEach { ex ->
                    Spacer(Modifier.height(Space.x3))
                    ExerciseBlock(state, ex, next, onLog, onClear, onEditWeight, onSwap, warmups, onUseSuggestion)
                }
            }
        }
    }
}

/**
 * The bottom bar's one control: [RestBar] while [rest] runs, else [idle]. They cross-fade, opacity only, 120 ms in over 80 ms out;
 * with Remove animations on the swap is a cut.
 */
@Composable
fun RowScope.RestOr(rest: RestUi?, onSkipRest: () -> Unit, idle: @Composable (Modifier) -> Unit) {
    var last by remember { mutableStateOf(rest) }
    if (rest != null) last = rest
    AnimatedContent(
        rest != null && rest.remainingSec > 0, Modifier.weight(1f),
        transitionSpec = { fadeIn(tween(120)) togetherWith fadeOut(tween(80)) using null }, label = "rest",
    ) { resting ->
        val r = last
        if (resting && r != null) RestBar(r, onSkipRest, Modifier.fillMaxWidth()) else idle(Modifier.fillMaxWidth())
    }
}

/** The running rest in the bottom bar: time left over a draining bar, and Skip rest. Above 130% text the label runs the full width under the time and Skip rest. */
@Composable
fun RestBar(rest: RestUi, onSkip: () -> Unit, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    val clock = Fmt.clock(rest.remainingSec)
    val bar = @Composable {
        Spacer(Modifier.height(Space.sm))
        val frac = (rest.remainingSec.toFloat() / rest.totalSec.coerceAtLeast(1)).coerceIn(0f, 1f)
        if (loaded(Effect.RestLiquid)) LiquidChannel(frac, rest.remainingSec, Modifier.fillMaxWidth().height(8.dp))
        else Box(Modifier.fillMaxWidth().height(4.dp).clip(CircleShape).background(p.fillPressed)) {
            Box(Modifier.fillMaxWidth(frac).fillMaxHeight().background(p.accent))
        }
    }
    if (LocalDensity.current.fontScale > 1.3f) Column(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Space.lg)) {
            Txt(clock, Type.title2.tabular(), Modifier.weight(1f))
            PillButton("Skip rest", onSkip)
        }
        Txt(rest.label, Type.footnote, color = p.fg2)
        bar()
    } else Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Space.lg)) {
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.Bottom) {
                Txt(clock, Type.title2.tabular(), Modifier.alignByBaseline())
                Spacer(Modifier.width(Space.sm))
                Txt(rest.label, Type.footnote, Modifier.weight(1f).alignByBaseline(), p.fg2, maxLines = 2)
            }
            bar()
        }
        PillButton("Skip rest", onSkip)
    }
}

@Composable
private fun ExerciseBlock(
    state: AppState,
    ex: Exercise,
    next: SetKey?,
    onLog: (Exercise, Int, Int, Int, Double?, Int?) -> Unit,
    onClear: (Exercise, Int) -> Unit,
    onEditWeight: (Exercise) -> Unit,
    onSwap: (Exercise) -> Unit,
    warmups: Boolean,
    onUseSuggestion: (Exercise, Int) -> Unit = { e, _ -> onEditWeight(e) },
) {
    val p = LocalPalette.current
    val sets = state.active?.sets.orEmpty()
    val plates = LocalPlates.current.takeIf { ex.id in Catalog.barbell }
    BesideOrUnder({
        Column {
            Txt(ex.name, Type.title3)
            Txt(ex.detail(), Type.footnote, color = p.fg2)
            ex.swappedFrom?.let { Txt("In place of ${state.name(it)}", Type.footnote, color = p.fg2, maxLines = 1) }
            if (plates != null && ex.weight != null) PlateLine(plates, ex.weight)
        }
    }) {
        if ((1..ex.scheme.sets).none { SetKey(ex.id, ex.tier, it) in sets }) SmallPill("Swap", { onSwap(ex) }, Modifier.padding(start = Space.sm))
        // A substitute has no prescription to edit: its weight is only a suggestion from last time.
        if (ex.swappedFrom != null) ex.weight?.let { Txt(Fmt.lb(it), Type.title3.tabular(), Modifier.padding(start = Space.lg), p.fg2) }
        else Pressable({ onEditWeight(ex) }, Modifier.height(44.dp), label = "Change ${ex.name} weight") {
            Txt(Fmt.lb(ex.weight ?: 0), Type.title3.tabular(), Modifier.padding(start = Space.lg), p.accent)
        }
    }
    FormToggle(ex.id)
    val plan = ex.weight
    val suggested = if (plan != null) state.strengthSuggestion(ex) else null
    if (plan != null && suggested != null && state.shouldSuggest(ex, suggested)) {
        Spacer(Modifier.height(Space.xs))
        StrengthSuggestion(suggested, { onUseSuggestion(ex, suggested) }, Modifier.padding(end = Space.sm))
    }
    Spacer(Modifier.height(Space.sm))
    var showRpe by rememberSaveable(ex.id, ex.tier) { mutableStateOf(false) }
    val oneSided = ex.id in Catalog.oneSided
    val hold = ex.id in Catalog.hold
    BoxWithConstraints { val tucked = rpeTucked(constraints.maxWidth, oneSided || hold)
    val cols = setCols(oneSided, hold)
    val rightTucked = rightTucked(constraints.maxWidth, cols, tucked, oneSided && hold)
    val timerTucked = oneSided && hold && timerTucked(constraints.maxWidth, cols, tucked)
    val leftTimer = oneSided && hold && !timerTucked
    val header = listOfNotNull(
        cols.set, cols.weight, cols.reps, CHECK.takeIf { leftTimer }, cols.reps.takeIf { oneSided && !rightTucked }, CHECK.takeIf { hold && !rightTucked },
        textWidth("Hide RPE", Type.subhead),
    )
    val toggleOwnRow = tucked && constraints.maxWidth < rowPx(header) + with(LocalDensity.current) { Space.sm.roundToPx() * 2 }
    Column {
    if (toggleOwnRow) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) { RpeToggle(showRpe, ex.name) { showRpe = !showRpe } }
    Row(Modifier.fillMaxWidth().padding(vertical = Space.xs), horizontalArrangement = Arrangement.spacedBy(Space.md), verticalAlignment = Alignment.CenterVertically) {
        Txt("Set", Type.caption, Modifier.width(cols.set), p.fg2, maxLines = 1)
        // Header labels end where the field digits end, inside the fields' horizontal padding.
        Txt("lb", Type.caption, Modifier.width(cols.weight).padding(end = Space.md), p.fg2, maxLines = 1, align = TextAlign.End)
        Txt(if (hold) "Sec" else "Reps", Type.caption, Modifier.width(cols.reps).padding(end = Space.md), p.fg2, maxLines = 1, align = TextAlign.End)
        if (leftTimer) Spacer(Modifier.width(CHECK))
        if (oneSided && !rightTucked) Spacer(Modifier.width(cols.reps))
        if (hold && !rightTucked) Spacer(Modifier.width(CHECK))
        if (!tucked) Txt("RPE", Type.caption, Modifier.width(cols.rpe).padding(end = Space.md), p.fg2, maxLines = 1, align = TextAlign.End)
        else if (!toggleOwnRow) {
            Spacer(Modifier.weight(1f))
            RpeToggle(showRpe, ex.name) { showRpe = !showRpe }
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(Space.sm)) {
        val allPlates = LocalPlates.current
        // A substitute never logged before has no weight to warm up to.
        if (warmups && ex.warmsUp() && ex.weight != null) Warmup.sets(ex.weight, allPlates.bar).map { (w, r) -> allPlates.round(w) to r }.distinctBy { it.first }.forEachIndexed { i, (w, r) ->
            WarmupRow(state.active?.id.orEmpty(), "${ex.name} warm-up ${i + 1}", w, r, allPlates)
        }
        // Every mode celebrates a record. Kept across the session's quarter-second tick, so the log is scanned once per finished workout.
        val past = remember(state.sessions, state.bodyWeights, state.exerciseMeta, ex.id) { state.pastBest(ex.id) }
        val dayBodyWeight = remember(state.bodyWeights, state.active?.startedAt) { state.active?.let { state.snapshotBodyweight(it.startedAt) } }
        val held = remember(state.sessions, ex.id) { if (hold) state.sessions.flatMap { s -> s.sets.filter { it.exercise == ex.id } } else emptyList() }
        for (i in 1..ex.scheme.sets) {
            val key = SetKey(ex.id, ex.tier, i)
            SetRow(
                index = i,
                amrap = ex.scheme.amrap && i == ex.scheme.sets,
                targetReps = ex.scheme.reps,
                defaultWeight = Commands.setWeight(state, ex, i),
                logged = sets[key]?.event,
                current = next == key,
                exName = ex.name,
                plates = plates,
                plateWeight = ex.weight,
                onLog = { w, r, rpe, right -> onLog(ex, i, w, r, rpe, right) },
                onClear = { onClear(ex, i) },
                last = i == ex.scheme.sets,
                best = past?.let { bestSoFar(it, sets, ex.id, key, state.exerciseMeta, dayBodyWeight) },
                loadOf = { w -> effectiveLoad(ex.id, w.toDouble(), null, dayBodyWeight, state.exerciseMeta[ex.id]) },
                rpeTucked = tucked,
                rpeShown = showRpe,
                oneSided = oneSided,
                rightTucked = rightTucked,
                timerTucked = timerTucked,
                holdRecord = if (!hold) null else { w, s -> holdRecord(held + (sets - key).values.map { it.event }.filter { it.exercise == ex.id }, w, s) },
            )
        }
    }
    }
    }
}

/**
 * How many pixels [parts] take in a set row, [Space.md] apart: each width and each gap rounded to whole pixels as the Row lays it
 * out, so a tuck decided against the row's `constraints.maxWidth` holds at any density.
 */
@Composable
fun rowPx(parts: List<Dp>): Int = with(LocalDensity.current) { parts.sumOf { it.roundToPx() } + Space.md.roundToPx() * (parts.size - 1) }

/**
 * Whether a set row [maxWidth] pixels wide keeps its RPE field behind [RpeToggle]: too narrow for every field, a [oneSided] move's
 * second reps field among them, or text above 130%.
 */
@Composable
fun rpeTucked(maxWidth: Int, oneSided: Boolean = false): Boolean =
    LocalDensity.current.fontScale > 1.3f || maxWidth < rowPx(listOfNotNull(SET_COL, WEIGHT_COL, REPS_COL, REPS_COL.takeIf { oneSided }, RPE_COL, CHECK))

/**
 * Whether a one-sided set row [maxWidth] pixels wide puts its R field on a line of its own: the row cannot hold both reps fields in
 * line, nor a one-sided [hold]'s timer after each.
 */
@Composable
fun rightTucked(maxWidth: Int, cols: SetCols, rpeTucked: Boolean, hold: Boolean = false): Boolean = maxWidth < rowPx(
    listOfNotNull(cols.set, cols.weight, cols.reps, cols.reps, CHECK, cols.rpe.takeIf { !rpeTucked }) + if (hold) listOf(CHECK, CHECK) else emptyList(),
)

/** Whether a one-sided hold's set row [maxWidth] pixels wide puts each side's timer on a line of its own under its field: L's line cannot hold L's timer before the check. */
@Composable
fun timerTucked(maxWidth: Int, cols: SetCols, rpeTucked: Boolean): Boolean =
    maxWidth < rowPx(listOfNotNull(cols.set, cols.weight, cols.reps, CHECK, CHECK, cols.rpe.takeIf { !rpeTucked }))

/** Add RPE, or Hide RPE while [shown]: puts each set row's RPE field on a line of its own under the row, for [exName]'s sets. */
@Composable
fun RpeToggle(shown: Boolean, exName: String, onToggle: () -> Unit) {
    val label = if (shown) "Hide RPE" else "Add RPE"
    Pressable(onToggle, Modifier.heightIn(min = 48.dp).semantics { contentDescription = "$label for $exName" }, CircleShape, label = "$label for $exName") {
        Txt(label, Type.subhead, Modifier.padding(horizontal = Space.sm), LocalPalette.current.accent, maxLines = 1)
    }
}

/** A heavier weight the recent sets support than the plan: a sentence and a button that takes it, under the sentence above 130% text. */
@Composable
fun StrengthSuggestion(suggested: Int, onUse: () -> Unit, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    if (LocalDensity.current.fontScale > 1.3f) Column(modifier, verticalArrangement = Arrangement.spacedBy(Space.xs)) {
        Txt("Recent sets were easy.", Type.footnote, color = p.fg2)
        SmallPill("Use ${Fmt.lb(suggested)}", onUse)
    } else Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        Txt("Recent sets were easy.", Type.footnote, Modifier.weight(1f), p.fg2)
        SmallPill("Use ${Fmt.lb(suggested)}", onUse, Modifier.padding(start = Space.sm))
    }
}

private val SET_COL = 32.dp
// Sized so the row fits a 360dp-wide phone with the RPE column.
private val WEIGHT_COL = 76.dp
private val REPS_COL = 60.dp
private val RPE_COL = 56.dp
val CHECK = 44.dp

/** The room a number field's L or R mark takes before its number. */
@Composable
fun markWidth(): Dp = textWidth("R", Type.footnote) + Space.xs

/** The room a text field keeps after its text for the caret. */
private val CARET = 2.dp

/** How wide [text] sets in [style] at the current font scale. */
@Composable
fun textWidth(text: String, style: TextStyle): Dp {
    val m = rememberTextMeasurer()
    val d = LocalDensity.current
    return remember(text, style, d) { with(d) { m.measure(text, style, maxLines = 1).size.width.toDp() } }
}

/** A set row's column widths: each its size at 100% text, grown to hold its widest number and its header at a larger font scale. */
data class SetCols(val set: Dp, val weight: Dp, val reps: Dp, val rpe: Dp)

/**
 * A [oneSided] move's reps fields hold their L or R mark, and an AMRAP set's "+", beside the number. The set column fits the set
 * number and its header only: the RPE line's label, under it, grows past it instead of widening every row.
 */
@Composable
fun setCols(oneSided: Boolean = false, hold: Boolean = false): SetCols = SetCols(
    maxOf(SET_COL, textWidth("0+", Type.headline.tabular()), textWidth("Set", Type.caption)),
    fieldCol(WEIGHT_COL, "000", "lb"),
    if (oneSided) fieldCol(REPS_COL, if (hold) "000" else "00+", "Reps") + markWidth() else fieldCol(REPS_COL, if (hold) "000" else "00", "Reps"),
    fieldCol(RPE_COL, "9.5", "RPE"),
)

/** A number field's column: [min] wide, or as wide as [sample] in the field or its [header] above it needs. */
@Composable
fun fieldCol(min: Dp, sample: String, header: String): Dp =
    maxOf(min, textWidth(sample, Type.body.tabular()) + Space.md * 2 + CARET, textWidth(header, Type.caption) + Space.md)

/** What the RPE field accepts while typing: empty, 1 to 9 with an optional .5, or 10. */
private val RPE_INPUT = Regex("(10|[1-9](\\.5?)?)?")

/** Plates per side for [weight], or that the plates can't make it. */
@Composable
fun PlateLine(plates: Plates, weight: Int, modifier: Modifier = Modifier) {
    if (LocalShowPlates.current) Txt(plates.perSideLabel(weight) ?: "Not loadable with your plates", Type.footnote.tabular(), modifier, LocalPalette.current.fg2, maxLines = 1)
}

/**
 * One set: its own weight and reps, prefilled from the prescription, an optional RPE, and a check that logs or clears it.
 * Its plate line shows only when its weight differs from [plateWeight], the one the exercise header already loads.
 * With [rpeTucked] the RPE field leaves the row, which is then narrow enough for a 320dp phone or large text, and shows on a
 * line under it while [rpeShown] or once an RPE is logged. A [oneSided] move's reps are two fields, L and R, the right
 * starting from the left's value; with [rightTucked] the R field takes a line of its own under the L. A hold's [holdRecord]
 * is set: its reps are seconds, [targetReps] the target, and a timer beside them counts up, buzzes at the target and fills
 * them in when stopped. With [rightTucked] the timer takes the line under them. A one-sided hold has a timer per side, beside its
 * field or, with [timerTucked], on a line of its own under it; one runs at a time, so starting one stops the other, which keeps
 * the seconds it reached.
 */
@Composable
fun SetRow(
    index: Int,
    amrap: Boolean,
    targetReps: Int,
    defaultWeight: Int?,
    logged: SetLogged?,
    current: Boolean,
    exName: String,
    plates: Plates?,
    plateWeight: Int?,
    onLog: (weight: Int, reps: Int, rpe: Double?, right: Int?) -> Unit,
    onClear: () -> Unit,
    last: Boolean = false,
    best: Int? = null,
    loadOf: (weight: Int) -> Double? = { it.toDouble() },
    rpeTucked: Boolean = false,
    rpeShown: Boolean = false,
    oneSided: Boolean = false,
    rightTucked: Boolean = false,
    timerTucked: Boolean = false,
    holdRecord: ((weight: Int, seconds: Int) -> Boolean)? = null,
) {
    val p = LocalPalette.current
    val focus = LocalFocusManager.current
    val haptic = LocalHapticFeedback.current
    val motion = LocalMotion.current
    val celebrations = LocalCelebrations.current
    val scope = rememberCoroutineScope()
    val landing = remember { Landing() }
    var w by remember(logged?.weight, defaultWeight) { mutableStateOf((logged?.weight ?: defaultWeight)?.toString() ?: "") }
    val weightFocus = remember { FocusRequester() }
    val hold = holdRecord != null
    val unit = if (hold) "seconds" else "reps"
    val loggedLeft = logged?.left ?: logged?.count
    var r by remember(loggedLeft) { mutableStateOf(loggedLeft?.toString() ?: if (amrap) "" else targetReps.toString()) }
    var rr by remember(logged?.right) { mutableStateOf(logged?.right?.toString() ?: "") }
    fun weight() = w.toIntOrNull() ?: logged?.weight ?: defaultWeight
    var e by remember(logged?.rpe) { mutableStateOf(logged?.rpe?.let(Fmt::rpe) ?: "") }
    fun reps() = r.toIntOrNull() ?: loggedLeft ?: targetReps
    fun right() = if (oneSided) rr.toIntOrNull() ?: logged?.right ?: reps() else null
    val commit = {
        if (logged != null) {
            val (wt, rp, rpe) = Triple(weight() ?: logged.weight, reps(), e.toDoubleOrNull())
            if (wt != logged.weight || rp != loggedLeft || right() != logged.right || rpe != logged.rpe) haptic.performHapticFeedback(HapticFeedbackType.Confirm)
            onLog(wt, rp, rpe, right())
        }
    }
    val short = logged != null && logged.count < targetReps
    val name = "$exName set $index"
    var startedAt by remember { mutableStateOf<Long?>(null) }
    var timingRight by remember { mutableStateOf(false) }
    if (hold) LaunchedEffect(startedAt, timingRight) {
        val from = startedAt ?: return@LaunchedEffect
        val toRight = timingRight
        var buzzed = false
        while (true) {
            val held = ((withFrameNanos { it } - from) / 1_000_000_000L).toInt()
            if (toRight) { if (rr != "$held") rr = "$held" } else if (r != "$held") r = "$held"
            if (!buzzed && held >= targetReps) {
                buzzed = true
                motion.feel?.double() ?: haptic.performHapticFeedback(HapticFeedbackType.LongPress)
            }
        }
    }
    val fieldFill = pillFill(current)
    val cols = setCols(oneSided, hold)
    val twoTimers = oneSided && hold
    val timer = @Composable { right: Boolean ->
        val running = startedAt != null && timingRight == right
        val side = if (!twoTimers) "" else if (right) " right" else " left"
        val say = (if (running) "Stop timer, $name" else "Start timer, $name") + side
        Pressable(
            { if (running) startedAt = null else scope.launch { timingRight = right; startedAt = withFrameNanos { it } } },
            Modifier.size(CHECK).semantics { contentDescription = say }, CircleShape,
            fill = if (running) p.accent else fieldFill, pressedFill = p.fillPressed, label = say, scale = SMALL_PRESS,
        ) {
            Icon(if (running) Icons.pause else Icons.play, if (running) p.onAccent else p.fg2, 20.dp)
        }
    }
    val rpeField = @Composable { w: Dp, placeholder: String ->
        NumberField(
            e, { if (RPE_INPUT.matches(it)) e = it }, width = w, placeholder = placeholder,
            onCommit = commit, label = "$name RPE", keyboardType = KeyboardType.Decimal, fill = fieldFill,
        )
    }
    val rightField = @Composable {
        NumberField(
            rr, { rr = it.filter(Char::isDigit).take(3) }, width = cols.reps, placeholder = r.ifEmpty { if (amrap) "$targetReps+" else "$targetReps" },
            color = if (short) p.red else p.fg, onCommit = commit, label = "$name right $unit", fill = fieldFill, mark = "R",
        )
    }
    Column(Modifier.fillMaxWidth().stepPill(current), verticalArrangement = Arrangement.spacedBy(Space.sm)) {
    Row(Modifier.fillMaxWidth().then(if (motion.effects.isEmpty()) Modifier else Modifier.landingRing(landing, p.accent, 44.dp)), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Space.md)) {
        Txt(if (amrap) "$index+" else "$index", Type.headline.tabular(), Modifier.width(cols.set), if (current) p.fg else p.fg2, maxLines = 1)
        // No weight known (a first-time substitute) leaves the field empty; the check then asks for one instead of logging 0.
        NumberField(
            w, { w = it.filter(Char::isDigit).take(4) }, last = false, Modifier.focusRequester(weightFocus), placeholder = "",
            width = cols.weight, onCommit = commit, label = "$name weight", fill = fieldFill,
        )
        NumberField(
            r, { r = it.filter(Char::isDigit).take(3) }, width = cols.reps, placeholder = if (amrap) "$targetReps+" else "$targetReps",
            color = if (short) p.red else p.fg, onCommit = commit, label = if (oneSided) "$name left $unit" else "$name $unit", fill = fieldFill,
            mark = if (oneSided) "L" else null,
        )
        if (twoTimers && !timerTucked) timer(false)
        if (oneSided && !rightTucked) rightField()
        if (hold && !rightTucked) timer(twoTimers)
        if (!rpeTucked) rpeField(cols.rpe, "")
        val hit = logged != null && !short
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
        Pressable(
            {
                focus.clearFocus()
                val wt = weight()
                when {
                    logged != null -> {
                        haptic.performHapticFeedback(HapticFeedbackType.Reject)
                        onClear()
                    }
                    wt == null -> weightFocus.requestFocus()
                    else -> {
                        // Every mode celebrates a record; Loaded's landing also splashes.
                        val right = right()
                        val low = minOf(reps(), right ?: reps())
                        val pr = if (holdRecord != null) holdRecord(wt, low) else isRecord(best, loadOf(wt), low)
                        val count = "× ${repsText(reps(), reps().takeIf { right != null }, right, hold)}"
                        if (pr) celebrations.record("New record: $exName " + if (hold) (if (wt > 0) "${Fmt.lb(wt)} " else "") + count else if (wt > 0) Fmt.lb(wt) else count, motion.tap)
                        startedAt = null
                        val record = Effect.PrSplash in motion && pr
                        if (record || Effect.PlateDrop in motion) scope.launch { landing.play(record, last) }
                        val feel = motion.feel
                        when {
                            feel == null -> haptic.performHapticFeedback(HapticFeedbackType.Confirm)
                            record -> feel.double()
                            else -> feel.land(if (last) 0.45f else 0.3f)
                        }
                        onLog(wt, reps(), e.toDoubleOrNull(), right)
                    }
                }
            },
            Modifier.landingSquash(landing).size(CHECK).semantics { contentDescription = if (logged != null) "Clear $name" else "Log $name" }, CircleShape,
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
    }
    val underFields: @Composable (@Composable () -> Unit) -> Unit = { content ->
        Row(horizontalArrangement = Arrangement.spacedBy(Space.md), verticalAlignment = Alignment.CenterVertically) {
            Spacer(Modifier.width(cols.set + cols.weight + Space.md))
            content()
        }
    }
    if (twoTimers && timerTucked) underFields { timer(false) }
    if ((oneSided || hold) && rightTucked) underFields {
        if (oneSided) rightField()
        if (hold && !(twoTimers && timerTucked)) timer(twoTimers)
    }
    if (twoTimers && timerTucked) underFields { timer(true) }
    if (rpeTucked && (rpeShown || logged?.rpe != null)) Row(verticalAlignment = Alignment.CenterVertically) {
        Txt("RPE", Type.caption, Modifier.widthIn(min = cols.set + Space.md).padding(end = Space.xs), p.fg2, maxLines = 1)
        rpeField(cols.weight, "")
    }
    }
    val wt = weight()
    if (plates != null && wt != null && wt != plateWeight) PlateLine(plates, wt, Modifier.padding(start = cols.set + Space.md))
}

/** A warm-up: fixed weight and reps, and a check that only lives on screen (never logged). */
@Composable
private fun WarmupRow(sessionId: String, name: String, weight: Int, reps: Int, plates: Plates) {
    val p = LocalPalette.current
    var done by rememberSaveable(sessionId) { mutableStateOf(false) }
    // The plate line sits inside its own row, under the numbers, so it never reads as the next row's.
    val plateLine = if (LocalShowPlates.current) plates.perSideLabel(weight) else null
    val cols = setCols()
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Row(horizontalArrangement = Arrangement.spacedBy(Space.md)) {
                Txt("W", Type.headline, Modifier.width(cols.set), p.fg2)
                Txt("$weight", Type.body.tabular(), Modifier.width(cols.weight).padding(end = Space.md), p.fg2, align = TextAlign.End)
                Txt("$reps", Type.body.tabular(), Modifier.width(cols.reps).padding(end = Space.md), p.fg2, align = TextAlign.End)
            }
            plateLine?.let { Txt(it, Type.footnote.tabular(), Modifier.padding(start = cols.set + Space.md), p.fg2, maxLines = 1) }
        }
        Pressable(
            { done = !done }, Modifier.size(44.dp).semantics { contentDescription = if (done) "Undo $name" else "Done $name" }, CircleShape,
            fill = if (done) p.accent.copy(alpha = 0.18f) else p.fill,
            label = if (done) "Undo $name" else "Done $name",
            scale = SMALL_PRESS,
        ) {
            Icon(Icons.check, if (done) p.accent else p.fg3, 20.dp)
        }
    }
}

fun restLabel(ex: Exercise, setIndex: Int): String =
    "Rest after ${ex.name.lowercase()} " + // A no-break space keeps "set 3" whole when the label wraps.
        if (setIndex == ex.scheme.sets) "last\u00A0set" else "set\u00A0$setIndex"

/** Sets of the running session not yet logged: an open session's are its cards' rows, any other's its day's prescription. */
fun unloggedSets(state: AppState): Int {
    val a = state.active ?: return 0
    if (a.open) return OpenSessionManager.exercises.sumOf { o -> (1..o.setsCount).count { SetKey(o.exercise.id, o.exercise.tier, it) !in a.sets } }
    return state.sessionExercises().sumOf { ex -> Commands.reps(state, ex).count { it == null } }
}

/** Whether logging the set at [key] starts a rest: it is not logged yet, and another set is still to do after it. */
fun startsRest(state: AppState, key: SetKey): Boolean = state.active?.sets?.containsKey(key) == false && unloggedSets(state) > 1
