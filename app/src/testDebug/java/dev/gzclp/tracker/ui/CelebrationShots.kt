package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import dev.gzclp.tracker.log.milestoneStep
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.food.FoodLog
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.DayNeeds
import dev.gzclp.tracker.log.FoodEstimate
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.Store
import dev.gzclp.tracker.log.Streak
import dev.gzclp.tracker.log.WaterLogged
import dev.gzclp.tracker.log.streak
import org.junit.Assume.assumeNotNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.LocalDate
import java.time.ZoneOffset

/**
 * The streak row on the Workout tab and the still celebrations, from demo data, and the emulator's test logs (one entry
 * short of a milestone); runs only when -PgzclpShots is set.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class CelebrationShots {
    @get:Rule val rule = createComposeRule()

    private fun out(): String = System.getProperty("gzclp.shots").also { assumeNotNull(it) }!!

    private val today = Demo.now.toLocalDate().minusDays(1)
    private fun demoStreak(d: LocalDate): Streak = streak(Demo.state.copy(active = null), (0L..60L).flatMap { Demo.meals(today.minusDays(it)) }, d)

    // One setContent per test: each shot swaps what it shows.
    private var shown by mutableStateOf<(@Composable () -> Unit)?>(null)
    private fun show(content: @Composable () -> Unit) {
        if (shown == null) rule.setContent { shown?.invoke() }
        shown = content
    }

    private fun home(p: Palette, name: String, streakOf: (LocalDate) -> Streak) {
        System.getProperty("gzclp.fontScale")?.let { org.robolectric.RuntimeEnvironment.setFontScale(it.toFloat()) }
        show { GzTheme(p) { TabFrame(Tab.Workout, {}) { HomeScreen(Demo.state.copy(active = null), {}, {}, streakOf = streakOf) } } }
        rule.waitForIdle()
        rule.onRoot().captureRoboImage(File(out(), "${p.id}-$name.png").path)
    }

    @Test fun streakRow() {
        for (p in listOf(Palettes.light, Palettes.dark)) home(p, "streak-row") { demoStreak(today) }
    }

    @Test fun streakRowStates() {
        val d = today
        val states = mapOf(
            "needs" to Streak(12, DayNeeds(d, true, false, false, false), null),
            "done" to Streak(13, DayNeeds(d, true, true, true, true), null),
            "ended" to Streak(0, DayNeeds(d, false, false, false, false), 12),
            "none" to Streak(0, DayNeeds(d, false, false, false, false), null),
        )
        for ((name, s) in states) home(Palettes.light, "streak-$name") { s }
    }

    private fun still(p: Palette, name: String, c: Celebration) {
        val cs = Celebrations()
        rule.mainClock.autoAdvance = true
        show {
            GzTheme(p) {
                Box(Modifier.fillMaxSize()) {
                    TabFrame(Tab.Workout, {}) { HomeScreen(Demo.state.copy(active = null), {}, {}, streakOf = { demoStreak(it) }) }
                    CelebrationOverlay(cs, Party.Still)
                }
            }
        }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        if (c is Celebration.Milestone) cs.streak(Streak(c.days, DayNeeds(today, true, true, true, false), null)) else cs.record(c.words, (c as Celebration.Record).at)
        androidx.compose.runtime.snapshots.Snapshot.sendApplyNotifications()
        rule.mainClock.advanceTimeBy(500)
        rule.onRoot().captureRoboImage(File(out(), "${p.id}-$name.png").path)
    }

    @Test fun stillMilestone() {
        for (p in listOf(Palettes.light, Palettes.dark)) still(p, "still-112", Celebration.Milestone(112, 4, ""))
    }

    @Test fun stillRecord() {
        for (p in listOf(Palettes.light, Palettes.dark)) still(p, "still-record", Celebration.Record("New record: Squat 245 lb", Offset(960f, 900f)))
    }

    /**
     * Frames of each celebration at 12 a second, for the PR's GIFs: milestones 7 to 112 over the Workout tab and a record over a
     * workout, in Loaded and Performance, light and dark, under <shots>/frames/<theme>-<mode>-<name>/NNN.png. About a thousand
     * captures, so only with GZCLP_FRAMES=1 in the environment.
     */
    @Test fun frames() {
        org.junit.Assume.assumeTrue(System.getenv("GZCLP_FRAMES") == "1")
        val home = Demo.state.copy(active = null)
        for (p in listOf(Palettes.light, Palettes.dark)) for (party in listOf(Party.Loaded, Party.Performance)) {
            val loaded = party == Party.Loaded
            val names = listOf(7, 14, 28, 56, 112).map { it.toString() } + "record"
            for (name in names) {
                val cs = Celebrations()
                val motion = Motion(effectsFor(loaded, true))
                rule.mainClock.autoAdvance = false
                show {
                    GzTheme(if (loaded) p.withGlass(true) else p) {
                        CompositionLocalProvider(LocalMotion provides motion) {
                            RippleClock(motion.water)
                            Box(Modifier.fillMaxSize().ripples(motion.ripples)) {
                                if (name == "record") WorkoutScreen(Demo.state, Demo.now, null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false)
                                else TabFrame(Tab.Workout, {}) { HomeScreen(home, {}, {}, streakOf = { demoStreak(it) }) }
                                CelebrationOverlay(cs, party, motion)
                            }
                        }
                    }
                }
                rule.mainClock.advanceTimeBy(500)
                val ms = if (name == "record") {
                    cs.record("New record: Squat 245 lb", Offset(960f, 1100f))
                    Ladder.record.durationMs
                } else {
                    val days = name.toInt()
                    cs.streak(Streak(days, DayNeeds(today, true, true, true, false), null))
                    Ladder.milestone(milestoneStep(days)!!).durationMs
                }
                androidx.compose.runtime.snapshots.Snapshot.sendApplyNotifications()
                val dir = File(out(), "frames/${p.id}-${party.name.lowercase()}-$name").apply { deleteRecursively(); mkdirs() }
                for (k in 0..(ms + 400) / 83) {
                    rule.mainClock.advanceTimeBy(83)
                    rule.onRoot().captureRoboImage(File(dir, "%03d.png".format(k)).path)
                }
            }
        }
    }

    /**
     * Logs for the emulator, dated to end on [gzclp.today] at [gzclp.offset]: a finished workout of every lift (so any heavier
     * set is a record), and N - 1 full days then today with a meal and water but no weigh-in, for N in 7, 14, 28, 56, 112.
     */
    @Test fun emulatorLogs() {
        val dir = File(out(), "logs").apply { mkdirs() }
        val end = LocalDate.parse(System.getProperty("gzclp.today") ?: LocalDate.now().toString())
        val off = System.getProperty("gzclp.offset")?.let(ZoneOffset::of) ?: java.time.OffsetDateTime.now().offset
        for (n in listOf(7, 14, 28, 56, 112)) {
            val f = File(dir, "log-$n.jsonl").apply { delete() }
            val store = Store(f)
            val first = end.minusDays(n + 3L).atTime(7, 0).atOffset(off)
            store.dispatch(first) { Commands.setup(mapOf(Lift.SQUAT to 245, Lift.BENCH to 175, Lift.DEADLIFT to 295, Lift.OHP to 115), Programs.GZCLP) }
            while (true) {
                val missing = Commands.missingWeight(store.state.value) ?: break
                store.dispatch(first) { Commands.startingWeight(it, missing, 95) }
            }
            // Two days of workouts, so the day due next holds lifts with a best.
            for (k in 0..3) {
                val t = first.plusHours(2L + 3 * k)
                while (true) {
                    val missing = Commands.missingWeight(store.state.value) ?: break
                    store.dispatch(first) { Commands.startingWeight(it, missing, 95) }
                }
                store.dispatch(t) { Commands.start(it, t) }
                for (ex in store.state.value.sessionExercises()) store.dispatch(t) { Commands.logSet(it, ex, 1, ex.scheme.reps, 95, t, Tier.entries.associateWith { r -> r.defaultRestSec }, null) }
                store.dispatch(t.plusMinutes(40)) { Commands.end(it, t.plusMinutes(40), null) }
            }
            for (i in 0 until n) {
                val day = end.minusDays(n - 1L - i)
                val t = day.atTime(8, 0).atOffset(off)
                store.dispatch(t) { listOf(WaterLogged("w$i", LogCodec.TS.format(t), 500)) }
                store.dispatch(t) { listOf(FoodEstimate(FoodLog.name(t.withHour(12)), "Rice bowl", 500, 700, confirmed = true)) }
                if (i < n - 1) store.dispatch(t) { Commands.logBodyWeight(it, null, t, 180.0 - i * 0.05) }
            }
        }
    }
}
