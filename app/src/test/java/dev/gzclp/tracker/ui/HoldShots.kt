package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalInspectionMode
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.mondayOf
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * Issue 187's holds on every screen that asks for or prints them, at a 411 dp phone at 100% text and a 320 dp one at 200%, in
 * Performance and Liquid Glass. The log lines are JSON, so the same file renders on a tree that predates them (the "before"
 * stills, where the seconds are ignored): `./gradlew recordRoborazziDebug --tests '*HoldShots*' -PgzclpShots=<absolute dir>`
 * writes them to `<absolute dir>/holds`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class HoldShots {
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "holds")
    private val looks = listOf(Palettes.dark, Palettes.glass)
    private val sizes = listOf(Triple("w411", 411, 1f), Triple("w320-x2", 320, 2f))
    private val idle = Demo.state.copy(active = null)

    private fun shots(name: String, height: Int = 891, content: @Composable () -> Unit) {
        out.mkdirs()
        for (p in looks) for ((size, w, scale) in sizes) {
            RuntimeEnvironment.setQualifiers("w${w}dp-h${height}dp-420dpi")
            RuntimeEnvironment.setFontScale(scale)
            captureRoboImage(File(out, "${p.id}-$name-$size.png").path) {
                CompositionLocalProvider(LocalInspectionMode provides true) { GzTheme(p) { Box(Modifier.fillMaxSize()) { content() } } }
            }
        }
        RuntimeEnvironment.setQualifiers("w411dp-h891dp-420dpi")
        RuntimeEnvironment.setFontScale(1f)
    }

    private fun AppState.lines(vararg json: String): AppState = json.fold(this) { s, line ->
        val e = LogCodec.decode("""{"v":2,"seq":${s.lastSeq + 1},"ts":"2026-11-30T10:15:00-08:00",$line}""")!!
        s.apply(Entry(s.lastSeq + 1, e.ts, e.event))
    }

    private fun plank(i: Int, session: String) =
        """"type":"set","session_id":"$session","exercise":"plank","tier":"custom","stage":"3x45","set_index":$i,"target_reps":0,"actual_reps":0,"target_weight":0,"weight":25,"amrap":false,"added_lb":25.0,"bodyweight_lb":180.0,"seconds":45,"target_seconds":45"""

    /** Three planks at home this morning with a 25 lb plate, a quick log. */
    private val quickLines = arrayOf(
        """"type":"session_start","session_id":"q1","program":"${idle.programId}","day":"${idle.nextDay.id}","mode":"quick","counts":false""",
        plank(1, "q1"), plank(2, "q1"), plank(3, "q1"),
        """"type":"session_end","session_id":"q1","program":"${idle.programId}","day":"${idle.nextDay.id}","started_at":"2026-11-30T10:10:00-08:00","duration_sec":300,"counts":false""",
    )
    private val quick = idle.lines(*quickLines)

    private fun oldPlank(i: Int) =
        """"type":"set","session_id":"o1","exercise":"plank","tier":"custom","stage":"3x60","set_index":$i,"target_reps":60,"actual_reps":60,"target_weight":0,"weight":0,"amrap":false"""

    /** [quick] after three planks logged a week before the plank was a hold: a custom move's 60 reps and no seconds, read as 60 s. */
    private val withOld = idle.lines(
        """"type":"session_start","session_id":"o1","program":"${idle.programId}","day":"${idle.nextDay.id}","mode":"quick","counts":false""",
        oldPlank(1), oldPlank(2), oldPlank(3),
        """"type":"session_end","session_id":"o1","program":"${idle.programId}","day":"${idle.nextDay.id}","started_at":"2026-11-23T10:10:00-08:00","duration_sec":300,"counts":false""",
    ).lines(*quickLines)

    /** [s] with its T3 done as planks, the first held 45 seconds. */
    private fun planks(s: AppState): AppState {
        val a = s.active!!
        val t3 = s.sessionExercises().first { it.tier == Tier.T3 }
        return s.lines(
            """"type":"exercise_swap","session_id":"${a.id}","exercise":"${t3.id}","tier":"t3","substitute":"plank"""",
            """"type":"set","session_id":"${a.id}","exercise":"plank","tier":"t3","stage":"${t3.scheme.label}","set_index":1,"target_reps":0,"actual_reps":0,"target_weight":0,"weight":0,"amrap":false,"added_lb":0.0,"bodyweight_lb":180.0,"seconds":45,"target_seconds":${t3.scheme.reps}""",
        )
    }

    @Test fun workout() = shots("workout", height = 4000) {
        WorkoutScreen(planks(Demo.state), Demo.now, null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false)
    }

    /** A top-sets day with planks added, the best held 60 seconds with 25 lb. */
    @Test fun topSets() = shots("top-sets", height = 2000) {
        val top = idle.lines(
            """"type":"session_start","session_id":"t1","program":"${idle.programId}","day":"${idle.nextDay.id}","mode":"top","counts":true""",
            """"type":"set","session_id":"t1","exercise":"plank","tier":"custom","stage":"3x60","set_index":1,"target_reps":0,"actual_reps":0,"target_weight":0,"weight":25,"amrap":false,"added_lb":25.0,"bodyweight_lb":180.0,"sets":3,"seconds":60,"target_seconds":60""",
        )
        TopSetsScreen(top, { _, _, _, _, _ -> }, {}, {})
    }

    @Test fun quickLog() = shots("quick-log") {
        Column { Sheet(true, {}) { QuickLogSheet(quick, { Demo.now }, exercise = "plank") { _, _, _, _, _ -> } } }
    }

    @Test fun history() = shots("history") { SessionScreen(quick, quick.sessions.last(), {}, {}) }

    @Test fun exercisePage() = shots("exercise", height = 4000) { ExerciseScreen(quick, "plank", {}, {}, today = Demo.today) }

    @Test fun exerciseList() = shots("exercises", height = 1400) { ExercisesScreen(quick, {}, {}, {}, today = Demo.today) }

    @Test fun week() = shots("week", height = 3000) {
        TabFrame(Tab.History, {}) { HistoryScreen(quick, HistoryView.Week, {}, {}, {}, Demo.today) { WeekView(quick, emptyList(), mondayOf(Demo.today), Demo.today, {}, {}) } }
    }

    @Test fun oldHistory() = shots("old-history") { SessionScreen(withOld, withOld.sessions.first { it.id == "o1" }, {}, {}) }

    @Test fun oldExercisePage() = shots("old-exercise", height = 4000) { ExerciseScreen(withOld, "plank", {}, {}, today = Demo.today) }

    @Test fun oldExerciseList() = shots("old-exercises", height = 1400) { ExercisesScreen(withOld, {}, {}, {}, today = Demo.today) }

}
