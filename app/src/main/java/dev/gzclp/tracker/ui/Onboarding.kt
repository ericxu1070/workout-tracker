package dev.gzclp.tracker.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.Prefs
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.form.Figure
import dev.gzclp.tracker.form.Motions
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.weighIns
import dev.gzclp.tracker.log.weighInScale
import dev.gzclp.tracker.ui.Type.tabular
import java.time.LocalDate

/**
 * The first-run setup's steps, in the order they are asked. Restore comes first because a restored log ends the setup; the program
 * before its starting weights, which it reads; the body before the weigh-in, and the weigh-in before the goals, since the water goal
 * follows body weight; the look last, since nothing after it depends on it. A step is stored by name, so a new one (an account, a
 * workout plan) slots in wherever it belongs without moving anyone who is part way through.
 */
enum class OnboardingStep { Restore, Account, Program, StartingWeights, Body, BodyWeight, Goals, Reminders, Look }

/**
 * Where the first-run setup stands, kept in [prefs] as it changes, so a rotation or a killed app comes back to the same step. Only an
 * install without a log ([AppState.started]: it holds a program start, set up or restored) is shown it; the first launch decides,
 * so an existing user never sees it and a new one keeps it after a step starts the log.
 */
class Onboarding(private val prefs: Prefs, hasLog: Boolean) {
    /** The step on screen; null once the setup is over. */
    var step by mutableStateOf(resume(prefs, hasLog))
        private set

    /** Whether the last move went forward, so the next step slides in from the side it lies on. */
    var forward = true
        private set

    private fun go(to: OnboardingStep?) {
        forward = to == null || step == null || to > step!!
        step = to
        prefs.onboarding = to?.name ?: Prefs.ONBOARDED
    }

    fun next() = step?.let { go(OnboardingStep.entries.getOrNull(it.ordinal + 1)) }
    fun back() = step?.let { if (it.ordinal > 0) go(OnboardingStep.entries[it.ordinal - 1]) }

    /** Ends the setup for good, finished or left part way. */
    fun leave() = go(null)

    companion object {
        fun resume(prefs: Prefs, hasLog: Boolean): OnboardingStep? {
            val saved = prefs.onboarding ?: (if (hasLog) Prefs.ONBOARDED else OnboardingStep.entries.first().name).also { prefs.onboarding = it }
            if (saved == Prefs.ONBOARDED) return null
            // A step this version no longer has starts the setup again rather than skipping it.
            return OnboardingStep.entries.firstOrNull { it.name == saved } ?: OnboardingStep.entries.first()
        }
    }
}

/**
 * The first-run setup, one question a screen. Each step writes through the same code its Settings control does, the moment it is
 * answered, so Back finds the answer kept and leaving keeps every answer given. [onDone] runs once it is finished or left.
 */
@Composable
fun OnboardingScreen(
    flow: Onboarding,
    model: AppModel,
    state: AppState,
    onRestore: () -> Unit,
    onProgram: (String) -> Unit,
    onSetup: (Map<Lift, Int>, String) -> Unit,
    onWeighInReminder: (Boolean) -> Unit,
    onMealReminder: (Boolean) -> Unit,
    onStretchReminder: (Boolean) -> Unit,
    onWaterReminder: (Boolean) -> Unit,
    onAllowNotifications: () -> Unit,
    onTheme: (String) -> Unit,
    onLoaded: (Boolean) -> Unit,
    onDone: () -> Unit,
    today: LocalDate = LocalDate.now(),
    onSignIn: () -> Unit = {},
) {
    val step = flow.step ?: return
    val p = LocalPalette.current
    fun next() {
        flow.next()
        if (flow.step == null) onDone()
    }
    fun leave() {
        flow.leave()
        onDone()
    }
    BackHandler(step.ordinal > 0) { flow.back() }

    Column(Modifier.fillMaxSize().page().windowInsetsPadding(WindowInsets.statusBars)) {
        Row(Modifier.fillMaxWidth().height(52.dp).padding(top = Space.xs, start = Space.lg, end = Space.lg), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(44.dp)) { if (step.ordinal > 0) IconButton(Icons.chevronLeft, "Back", { flow.back() }) }
            StepMeter(step, Modifier.weight(1f).padding(horizontal = Space.lg))
            IconButton(Icons.x, "Leave setup", ::leave)
        }
        val animate = model.animatorsOn
        AnimatedContent(
            step, Modifier.weight(1f), label = "onboarding",
            transitionSpec = {
                if (!animate) ContentTransform(EnterTransition.None, ExitTransition.None)
                else {
                    // Forward slides the next step in from the right; Back brings the last one in from the left.
                    val sign = if (flow.forward) 1 else -1
                    slideInHorizontally(tween(300, easing = StepEase)) { sign * it } togetherWith slideOutHorizontally(tween(300, easing = StepEase)) { -sign * it / 3 }
                }
            },
        ) { shown ->
            when (shown) {
                OnboardingStep.Restore -> {
                    var restoring by rememberSaveable { mutableStateOf(false) }
                    // A restored log answers the rest, so the setup ends; a failed one says why under the button.
                    LaunchedEffect(restoring, state.started) { if (restoring && state.started) leave() }
                    // A folder is chosen and its log is still being read: a long log takes seconds, and starting fresh meanwhile would race it.
                    // Not saved, so a process killed mid-read comes back with both buttons free rather than waiting on a read that is gone.
                    // shortcut: a rotation mid-read frees them too, which only lets Start fresh run ahead of a read that still lands; move
                    // the in-flight flag into AppModel if that matters.
                    var asked by androidx.compose.runtime.remember { mutableStateOf(false) }
                    val reading = asked && model.sync.folder != null && model.notice == null && !state.started
                    StepFrame(
                        "Have a log already?", "Restore it from your sync folder and pick up where you left off.",
                        bottom = {
                            if (!state.started) PillButton("Restore log", { restoring = true; asked = true; onRestore() }, Modifier.weight(1f), enabled = !reading)
                            PillButton(if (state.started) "Continue" else "Start fresh", ::next, Modifier.weight(1f), primary = true, enabled = !reading)
                        },
                    ) {
                        // Plain notes under the question, so they line up with it rather than with a group's rows.
                        val failed = model.notice?.takeIf { restoring }
                        if (reading) Txt("Restoring from ${model.sync.folder}.", Type.body)
                        if (failed != null) Txt(failed, Type.body, color = p.red)
                        if (reading || failed != null) Spacer(Modifier.height(Space.lg))
                        Txt("Every answer in this setup can be changed later in Settings.", Type.footnote, color = p.fg2)
                    }
                }

                OnboardingStep.Account -> {
                    val ui = model.account.ui
                    var restoring by rememberSaveable { mutableStateOf(false) }
                    // A notice answers this step, so it does not follow the user into Settings.
                    DisposableEffect(Unit) { onDispose(model.account::clearNotice) }
                    // Restoring the backup answers the rest, as a restored folder log does.
                    LaunchedEffect(restoring, state.started) { if (restoring && state.started) leave() }
                    val offer = ui.signedIn && !state.started && ui.backup == BackupState.Diverged
                    StepFrame(
                        "Account", "Sign in to back up and add friends.",
                        bottom = {
                            when {
                                !ui.signedIn -> {
                                    PillButton("Skip", ::next, Modifier.weight(1f), enabled = ui.busy == null)
                                    PillButton(ui.busy?.label ?: "Sign in", onSignIn, Modifier.weight(1f), primary = true, enabled = ui.busy == null)
                                }
                                offer -> {
                                    PillButton("Start fresh", ::next, Modifier.weight(1f), enabled = ui.busy == null)
                                    PillButton(ui.busy?.label ?: "Restore backup", { restoring = true; model.account.restore() }, Modifier.weight(1f), primary = true, enabled = ui.busy == null)
                                }
                                // Continue waits for the look for a backup, so a new phone cannot walk past the offer to restore it.
                                else -> PillButton(if (ui.busy == AccountBusy.BackingUp) "Looking for a backup…" else "Continue", ::next, Modifier.weight(1f), primary = true, enabled = ui.busy == null)
                            }
                        },
                    ) {
                        if (ui.signedIn) {
                            Group {
                                GroupRow(first = true) {
                                    Column(Modifier.weight(1f)) {
                                        Txt(ui.name ?: ui.email ?: "Signed in", Type.body, maxLines = 1)
                                        if (ui.name != null && ui.email != null) Txt(ui.email, Type.footnote, color = p.fg2, maxLines = 1)
                                    }
                                    Icon(Icons.check, p.accent, 20.dp)
                                }
                            }
                            GroupFooter(if (offer) backupLine(ui, started = false) else "Your log is backed up as you train.")
                        } else {
                            Txt("Uses your Google account. Optional: everything works without one, and you can sign in later in Settings.", Type.footnote, color = p.fg2)
                        }
                        ui.notice?.let {
                            Spacer(Modifier.height(Space.lg))
                            Txt(it, Type.body, color = p.red)
                        }
                    }
                }

                OnboardingStep.Program -> StepFrame("Program", "What each workout is built from.", bottom = { Continue(::next) }) {
                    ProgramPicker(state.programId, onProgram)
                    GroupFooter("You can build your own split once you have started.")
                }

                OnboardingStep.StartingWeights -> {
                    val values = rememberSaveable(saver = listSaver({ m -> Lift.entries.map { m[it].orEmpty() } }, { l -> mutableStateMapOf(*Lift.entries.zip(l).toTypedArray()) })) {
                        mutableStateMapOf<Lift, String>()
                    }
                    val parsed = parseFiveRms(values)
                    val ready = parsed.values.all { it != null }
                    StepFrame(
                        "Starting weights", "A recent 5-rep max for each lift. Your first workouts are worked out from these.",
                        bottom = {
                            if (state.started) Continue(::next)
                            else {
                                PillButton("Skip", ::next, Modifier.weight(1f))
                                PillButton("Continue", { onSetup(parsed.mapValues { it.value!! }, state.programId); next() }, Modifier.weight(1f), primary = true, enabled = ready)
                            }
                        },
                    ) {
                        if (state.started) {
                            Group {
                                Lift.entries.forEachIndexed { i, lift ->
                                    GroupRow(first = i == 0) {
                                        Txt(lift.label, Type.body, Modifier.weight(1f), maxLines = 1)
                                        Txt(state.fiveRm[lift.id]?.let(Fmt::lb) ?: "", Type.body.tabular(), color = p.fg2)
                                    }
                                }
                            }
                            GroupFooter("Change a lift's weight from the Workout tab.")
                        } else {
                            FiveRmRows(values, state.programId)
                            GroupFooter("Skip, and the app asks for them before your first workout.")
                        }
                    }
                }

                OnboardingStep.Body -> StepFrame("Your body", "The figure that shows each exercise, and who your lifts are compared with.", bottom = { Continue(::next) }) {
                    // Solved for the body chosen, so a tap below redraws the figure; it stands still while animations are off.
                    val motion = androidx.compose.runtime.remember(model.bodyFemale, model.bodyBuild) { Motions.of("squat") }
                    FormView(
                        motion,
                        Modifier.fillMaxWidth().height(280.dp).clip(RoundedCornerShape(Radius.lg)).background(p.card),
                        still = if (animate) null else 0f,
                    )
                    GroupHeader("Gender")
                    Segmented(listOf("Male", "Female"), if (model.bodyFemale) 1 else 0, { model.chooseBodyFemale(it == 1) })
                    // As in Settings, the build shapes only the mesh figure.
                    if (Figure.on) {
                        GroupHeader("Build")
                        val builds = listOf("athletic" to "Athletic", "bodybuilder" to "Bodybuilder", "normal" to "Normal")
                        Segmented(builds.map { it.second }, builds.indexOfFirst { it.first == model.bodyBuild }.coerceAtLeast(0), { model.chooseBodyBuild(builds[it].first) })
                    }
                    Spacer(Modifier.height(Space.xxl))
                    Group { BirthYearRows(model.birthYear, today, first = true, model::chooseBirthYear) }
                    GroupFooter("Optional: compares your lifts with lifters your age.")
                }

                OnboardingStep.BodyWeight -> {
                    // Back to this step edits the weigh-in it saved, around its own weight. Read once as the step opens: the one it
                    // saves would recenter the scale under the slider while the step slides away.
                    val last = androidx.compose.runtime.remember { state.weighIns().lastOrNull()?.takeIf { it.at.toLocalDate() == today } }
                    val scale = weighInScale(last, today)
                    var stop by rememberSaveable { mutableIntStateOf(scale.start) }
                    val lb = scale.lb(stop)
                    StepFrame(
                        "Body weight", "A first weigh-in, for your strength percentiles and water goal.",
                        bottom = {
                            PillButton("Skip", ::next, Modifier.weight(1f))
                            PillButton("Save ${Fmt.lb(lb)}", {
                                model.dispatchWeighIn { Commands.logBodyWeight(it, last?.id, last?.at ?: model.now(), lb) }
                                next()
                            }, Modifier.weight(1f), primary = true)
                        },
                    ) {
                        Spacer(Modifier.height(Space.x3))
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            MiniStep(Icons.minus, "Lighter", enabled = stop > 0) { stop-- }
                            Txt(Fmt.tenths(lb), Type.display, Modifier.weight(1f), align = TextAlign.Center, maxLines = 1)
                            MiniStep(Icons.plus, "Heavier", enabled = stop < scale.count) { stop++ }
                        }
                        Txt("lb", Type.body, Modifier.fillMaxWidth(), p.fg2, align = TextAlign.Center)
                        Spacer(Modifier.height(Space.xxl))
                        StepSlider(stop, scale.count, { stop = it }, "Weight", from = scale.start.takeIf { scale.centered })
                    }
                }

                OnboardingStep.Goals -> StepFrame("Goals", "What your week and your day count toward.", bottom = { Continue(::next) }) {
                    GoalRows(model.cardioGoalMin, model::chooseCardioGoal, model.waterGoalMl(state, today), model::chooseWaterGoal)
                    GroupFooter("The water goal follows your body weight and activity until you change it.")
                }

                OnboardingStep.Reminders -> StepFrame("Reminders", "A notification when it is time.", bottom = { Continue(::next) }) {
                    ReminderRows(
                        Reminders(model.weighInReminder, model.weighInMinutes, model.mealReminder, model.stretchReminder, model.stretchReminderMinutes, model.waterReminder),
                        model.notificationsAllowed, onWeighInReminder, model::chooseWeighInTime, onMealReminder, onStretchReminder, model::chooseStretchReminderTime,
                        onWaterReminder, onAllowNotifications,
                    )
                    GroupFooter("Turning one on asks to allow notifications.")
                }

                OnboardingStep.Look -> StepFrame("Look", "Each choice shows here as you make it.", bottom = { Continue(::next, "Done") }) {
                    var showMore by rememberSaveable { mutableStateOf(false) }
                    GroupHeader("Motion")
                    MotionRows(model.loaded, onLoaded)
                    GroupFooter("Loaded wears Liquid Glass and moves more. Performance is quicker.")
                    GroupHeader("Theme")
                    ThemeRows(model.theme, model.laptop, model.hasFolder(), showMore, { showMore = !showMore }, onTheme)
                }
            }
        }
    }
}

private val StepEase = CubicBezierEasing(0.32f, 0.72f, 0f, 1f)

/** One step's screen: its question as the title, a line of why, its controls, and its actions in the bottom bar. */
@Composable
private fun StepFrame(title: String, why: String, bottom: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit, content: @Composable () -> Unit) =
    ScreenFrame(bottom = { BottomBar(bottom) }) {
        Spacer(Modifier.height(Space.sm))
        Txt(title, Type.largeTitle, Modifier.semantics { heading() })
        Spacer(Modifier.height(Space.sm))
        Txt(why, Type.body, color = LocalPalette.current.fg2)
        Spacer(Modifier.height(Space.xxl))
        content()
    }

@Composable
private fun androidx.compose.foundation.layout.RowScope.Continue(onClick: () -> Unit, text: String = "Continue") =
    PillButton(text, onClick, Modifier.weight(1f), primary = true)

/** A short pill per step: those done and the current one in the accent, the rest a track. */
@Composable
private fun StepMeter(step: OnboardingStep, modifier: Modifier) {
    val p = LocalPalette.current
    val n = OnboardingStep.entries.size
    Row(modifier.semantics(mergeDescendants = true) { contentDescription = "Step ${step.ordinal + 1} of $n" }, horizontalArrangement = Arrangement.spacedBy(Space.xs)) {
        OnboardingStep.entries.forEach { s ->
            Box(Modifier.weight(1f).height(4.dp).clip(CircleShape).background(if (s <= step) p.accent else p.fill))
        }
    }
}
