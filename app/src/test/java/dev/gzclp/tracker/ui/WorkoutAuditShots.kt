package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.LocalInspectionMode
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.weighIns
import dev.gzclp.tracker.log.weighInScale
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.OffsetDateTime

/**
 * The workout screens and sheets at the sizes a design review checks: a 411 dp phone, a 320 dp one, and each at 200% font
 * scale, in Performance (dark) and Liquid Glass. Run with ./gradlew recordRoborazziDebug --tests '*WorkoutAuditShots*'.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class WorkoutAuditShots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots")
    private val looks = listOf(Palettes.dark, Palettes.glass)
    private val sizes = listOf(
        Triple("w411", 411, 1f), Triple("w360", 360, 1f), Triple("w320", 320, 1f), Triple("w411-x1.3", 411, 1.3f), Triple("w411-x2", 411, 2f), Triple("w320-x2", 320, 2f),
    )

    private fun AppState.then(at: OffsetDateTime, build: (AppState) -> List<Event>): AppState =
        build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, at, e)) }

    private fun shots(name: String, content: @Composable () -> Unit) {
        out.mkdirs()
        for (p in looks) for ((size, w, scale) in sizes) {
            RuntimeEnvironment.setQualifiers("w${w}dp-h891dp-420dpi")
            RuntimeEnvironment.setFontScale(scale)
            captureRoboImage(File(out, "${p.id}-$name-$size.png").path) {
                CompositionLocalProvider(LocalInspectionMode provides true) { GzTheme(p) { Box(Modifier.fillMaxSize()) { content() } } }
            }
        }
        RuntimeEnvironment.setQualifiers("w411dp-h891dp-420dpi")
        RuntimeEnvironment.setFontScale(1f)
    }

    @Composable
    private fun workoutTab(screen: @Composable () -> Unit) = TabFrame(Tab.Workout, {}) { WorkoutPages(0, {}, {}) { if (it == 0) screen() } }

    @Test fun workout() {
        val live = Demo.state
        val now = Demo.now
        val ex = live.exercises(live.active!!.program, live.active!!.day)
        shots("workout-rest") { workoutTab { WorkoutScreen(live, now, RestUi(67, 90, restLabel(ex[1], 1)), { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}) } }
        shots("workout-end") { workoutTab { WorkoutScreen(live, now, null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}) } }
    }

    @Test fun topSets() {
        val idle = Demo.state.copy(active = null)
        val now = Demo.now
        val top = idle.then(now) { Commands.startTop(it, now) }.let { s ->
            s.sessionExercises().take(2).fold(s) { st, e -> st.then(now) { Commands.logSet(it, e, 1, e.scheme.reps, e.weight ?: 100, now, emptyMap(), sets = e.scheme.sets) } }
        }
        shots("top-sets") { workoutTab { TopSetsScreen(top, { _, _, _, _, _ -> }, {}, {}) } }
    }

    @Test fun openSession() {
        val idle = Demo.state.copy(active = null)
        val now = Demo.now
        var open = idle.then(now) { Commands.startOpen(it, now) }
        OpenSessionManager.reset()
        OpenSessionManager.start(fromToday = true, idle) {}
        val first = OpenSessionManager.exercises.first().exercise
        open = open.then(now) { Commands.logSet(it, first, 1, first.scheme.reps, first.weight ?: 100, now, Tier.entries.associateWith { t -> t.defaultRestSec }) }
        shots("open-workout") { workoutTab { OpenSessionScreen(open, now.plusMinutes(3), { _, _, _, _, _, _ -> }, { _, _ -> }, {}) } }
        shots("open-workout-rest") { workoutTab { OpenSessionScreen(open, now.plusMinutes(3), { _, _, _, _, _, _ -> }, { _, _ -> }, {}, RestUi(67, 90, restLabel(first, 1))) } }
        OpenSessionManager.reset()
    }

    @Test fun weighIn() {
        val idle = Demo.state.copy(active = null)
        val now = Demo.now
        val today = now.toLocalDate()
        val last = idle.weighIns().last()
        shots("log-weight-sheet") {
            Box(Modifier.fillMaxSize()) {
                BodyWeightScreen(idle, today, {}, {}, {})
                Sheet(true, {}) { SheetContent(SheetState.BodyWeight(null, weighInScale(last, today), now, today).let { it.copy(stop = it.stop - 6) }, idle, {}, {}, {}) }
            }
        }
        shots("edit-weight-sheet") {
            Box(Modifier.fillMaxSize()) {
                BodyWeightScreen(idle, today, {}, {}, {})
                Sheet(true, {}) { SheetContent(SheetState.BodyWeight(last.id, weighInScale(last, last.at.toLocalDate()), last.at, today), idle, {}, {}, {}) }
            }
        }
        val live = Demo.state
        val ex = live.sessionExercises()
        shots("start-from-sheet") { Box(Modifier.fillMaxSize()) { BodyWeightScreen(idle, Demo.today, {}, {}, {}); Sheet(true, {}) { SheetContent(SheetState.NewSplit(), idle, {}, {}, {}) } } }
        shots("split-name-sheet") { Box(Modifier.fillMaxSize()) { BodyWeightScreen(idle, Demo.today, {}, {}, {}); Sheet(true, {}) { SheetContent(SheetState.SplitName("x", null, "", add = true), idle, {}, {}, {}) } } }
        shots("swap-sheet") { Box(Modifier.fillMaxSize()) { BodyWeightScreen(idle, Demo.today, {}, {}, {}); Sheet(true, {}) { SheetContent(SheetState.Swap(ex.last(), "fly"), live, {}, {}, {}) } } }
        shots("end-confirm-sheet") { Box(Modifier.fillMaxSize()) { BodyWeightScreen(idle, Demo.today, {}, {}, {}); Sheet(true, {}) { SheetContent(SheetState.EndConfirm(3), live, {}, {}, {}) } } }
    }

    @Test fun setupAndSheets() {
        val idle = Demo.state.copy(active = null)
        val live = Demo.state
        val ex = live.sessionExercises()
        shots("setup") {
            SetupScreen({ _, _ -> }, {}, null, mapOf(dev.gzclp.tracker.engine.Lift.SQUAT to "245", dev.gzclp.tracker.engine.Lift.BENCH to "175", dev.gzclp.tracker.engine.Lift.DEADLIFT to "295"), initialProgram = "ppl")
        }
    }

    @Test fun homeAndVolume() {
        val idle = Demo.state.copy(active = null)
        shots("home") { workoutTab { HomeScreen(idle, {}, {}) } }
        val day = generateSequence(Demo.today) { it.minusDays(7) }.take(20).first { d -> idle.weeklyMuscleGroupSets(d).values.any { it > 0 } }
        val counts = idle.weeklyMuscleGroupSets(day)
        val top = counts.maxBy { it.value }.key
        shots("weekly-volume") {
            androidx.compose.foundation.layout.Column(Modifier.fillMaxSize().background(LocalPalette.current.bg).padding(Space.lg)) {
                WeeklyVolumeSection(idle, targets = mapOf(top to ((counts[top] ?: 2) / 2).coerceAtLeast(1)), date = day)
            }
        }
    }

    @Test fun lowItems() {
        val idle = Demo.state.copy(active = null)
        val today = Demo.today
        val last = idle.weighIns().last()
        val run = dev.gzclp.tracker.log.CardioRun("c1", "running", "Running", Demo.now.minusMinutes(30))
        fun over(sheet: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) = @Composable { Box(Modifier.fillMaxSize()) { BodyWeightScreen(idle, today, {}, {}, {}); Sheet(true, {}) { sheet() } } }
        shots("duration-sheet", over { SheetContent(SheetState.SessionTime("s", Demo.now, 22 * 60L), idle, {}, {}, {}) })
        shots("weigh-in-tick", over { SheetContent(SheetState.BodyWeight(null, weighInScale(last, today), Demo.now, today), idle, {}, {}, {}) })
        shots("wave-sheet", over { SheetContent(SheetState.SplitWave("x", null, null, "Wave", dev.gzclp.tracker.engine.Wave(3, listOf(10, 8, 6))), idle, {}, {}, {}) })
        shots("cardio-sheet", over { CardioStopSheet(SheetState.CardioStop(run, 1800), idle, {}, {}, {}, {}, {}) })
        shots("activities") { ActivitiesScreen(idle, {}, {}) }
        shots("exercise-page") { ExerciseScreen(idle, "squat", {}, {}, today = today) }
    }

    @Test fun undoAndSetRow() {
        val live = Demo.state
        shots("undo-bar") {
            Box(Modifier.fillMaxSize()) {
                workoutTab { WorkoutScreen(live, Demo.now, null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}) }
                UndoBar("Cleared Barbell bench press set 4", {}, Modifier.padding(bottom = tabBarHeight(true) + Space.lg))
            }
        }
        val logged = live.active!!.sets.values.first().event.copy(rpe = 8.5)
        shots("rpe-open") {
            androidx.compose.foundation.layout.Column(Modifier.fillMaxSize().background(LocalPalette.current.bg).padding(horizontal = Space.lg).padding(top = 80.dp)) {
                StepPillHost(LocalPalette.current.bg) {
                    SetRow(1, false, logged.actualReps, logged.weight, logged, false, "Squat", null, null, { _, _, _, _ -> }, {}, rpeTucked = true, rpeShown = true)
                }
            }
        }
        shots("set-row-heavy") {
            androidx.compose.foundation.layout.Column(Modifier.fillMaxSize().padding(horizontal = Space.lg).padding(top = 80.dp)) {
                StepPillHost(LocalPalette.current.bg) {
                    SetRow(1, false, 5, 1225, null, true, "Deadlift", null, null, { _, _, _, _ -> }, {})
                }
            }
        }
    }
}
