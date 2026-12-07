package dev.gzclp.tracker.ui

import android.content.Context
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.DayNeeds
import dev.gzclp.tracker.log.Store
import dev.gzclp.tracker.log.Streak
import dev.gzclp.tracker.log.pastBest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.time.LocalDate
import java.time.OffsetDateTime

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class CelebrationTest {
    @get:Rule val rule = createComposeRule()

    private val t0 = OffsetDateTime.parse("2026-11-25T18:00:00-08:00")
    private fun clickLabel(label: String) = SemanticsMatcher("click label $label") { it.config.getOrNull(SemanticsActions.OnClick)?.label == label }

    /** A store with one finished workout of every lift at 50 lb, and a second one started: any heavier set is a record. */
    private fun store(): Store {
        val store = Store(File.createTempFile("gzclp", ".jsonl").apply { delete(); deleteOnExit() })
        store.dispatch(t0) { Commands.setup(mapOf(Lift.SQUAT to 245, Lift.BENCH to 175, Lift.DEADLIFT to 295, Lift.OHP to 115), Programs.GZCLP) }
        fun weigh() {
            while (true) {
                val missing = Commands.missingWeight(store.state.value) ?: break
                store.dispatch(t0) { Commands.startingWeight(it, missing, 50) }
            }
        }
        // Workouts of one set per exercise until the next day holds a lift done before.
        var t = t0
        repeat(4) {
            weigh()
            if (store.state.value.exercises(store.state.value.nextDay).any { store.state.value.pastBest(it.id) != null }) return@repeat
            store.dispatch(t) { Commands.start(it, t) }
            for (ex in store.state.value.sessionExercises()) store.dispatch(t) { Commands.logSet(it, ex, 1, ex.scheme.reps, 50, t, Tier.entries.associateWith { r -> r.defaultRestSec }, null) }
            store.dispatch(t.plusMinutes(40)) { Commands.end(it, t.plusMinutes(40), null) }
            t = t.plusDays(2)
        }
        weigh()
        store.dispatch(t) { Commands.start(it, t) }
        return store
    }

    /** The app's host: the workout screen with the overlay over it, as MainActivity stacks them. */
    private fun host(party: Party, celebrations: Celebrations, store: Store): String {
        var state by mutableStateOf(store.state.value)
        val ex = state.sessionExercises().first { store.state.value.pastBest(it.id) != null }
        rule.setContent {
            GzTheme(Palettes.dark) {
                CompositionLocalProvider(LocalCelebrations provides celebrations) {
                    Box(Modifier.fillMaxSize()) {
                        WorkoutScreen(
                            state, store.state.value.active!!.startedAt.plusMinutes(5), null,
                            onLog = { e, i, w, r, rpe, _ ->
                                store.dispatch(t0) { Commands.logSet(it, e, i, r, w, t0, Tier.entries.associateWith { t -> t.defaultRestSec }, rpe) }
                                state = store.state.value
                            },
                            onClear = { _, _ -> }, onEditWeight = {}, onSwap = {}, onSkipRest = {}, onEnd = {}, warmups = false,
                        )
                        CelebrationOverlay(celebrations, party)
                    }
                }
            }
        }
        return ex.name
    }

    @Test fun aRecordPlaysWhileTheNextSetTakesTaps() {
        val store = store()
        val celebrations = Celebrations()
        val name = host(Party.Loaded, celebrations, store)
        rule.mainClock.autoAdvance = false
        // Set 1 heavier than last time: a record.
        rule.onNodeWithContentDescription("$name set 1 weight").performTouchInput { click() }
        rule.onNodeWithContentDescription("$name set 1 weight").performTextInput("5")
        rule.mainClock.advanceTimeBy(100)
        rule.onNode(clickLabel("Log $name set 1")).performTouchInput { click() }
        rule.mainClock.advanceTimeBy(200)
        assertEquals(1, celebrations.queue.size)
        rule.onNodeWithTag(PARTY_TAG).assertExists()
        // Mid-party, a real touch on set 2's weight lands on it, and its check logs it.
        rule.onNodeWithContentDescription("$name set 2 weight").performTouchInput { click() }
        rule.mainClock.advanceTimeBy(50)
        rule.onNodeWithContentDescription("$name set 2 weight").assertIsFocused()
        rule.onNode(clickLabel("Log $name set 2")).performTouchInput { click() }
        rule.mainClock.advanceTimeBy(50)
        rule.onNode(clickLabel("Clear $name set 2")).assertExists()
        assertTrue("still playing when set 2 logged", celebrations.queue.isNotEmpty())
        rule.mainClock.advanceTimeBy(Ladder.record.durationMs.toLong() + 200)
        assertTrue(celebrations.queue.isEmpty())
        rule.onNodeWithTag(PARTY_TAG).assertDoesNotExist()
    }

    @Test fun removeAnimationsShowsTheStillVersion() {
        val celebrations = Celebrations()
        val name = host(Party.Still, celebrations, store())
        rule.mainClock.autoAdvance = false
        rule.onNodeWithContentDescription("$name set 1 weight").performTouchInput { click() }
        rule.onNodeWithContentDescription("$name set 1 weight").performTextInput("5")
        rule.onNode(clickLabel("Log $name set 1")).performTouchInput { click() }
        rule.mainClock.advanceTimeBy(200)
        rule.onNodeWithTag(STILL_TAG).assertExists()
        rule.onNodeWithTag(PARTY_TAG).assertDoesNotExist()
        rule.mainClock.advanceTimeBy(3000)
        rule.onNodeWithTag(STILL_TAG).assertDoesNotExist()
    }

    private fun streakOf(days: Int, through: LocalDate) = Streak(days, DayNeeds(through, true, true, true, false), null)

    @Test fun aMilestonePlaysOnceAcrossLaunches() {
        val prefs = ApplicationProvider.getApplicationContext<Context>().getSharedPreferences("celebration-test", Context.MODE_PRIVATE)
        val day = LocalDate.of(2026, 11, 29)
        val a = Celebrations(prefs)
        a.streak(streakOf(6, day))
        assertTrue(a.queue.isEmpty())
        a.streak(streakOf(7, day))
        a.streak(streakOf(7, day))
        assertEquals(listOf<Celebration>(Celebration.Milestone(7, 0, "2026-11-29:7")), a.queue.toList())
        // Killed before it played: the next launch plays it.
        val b = Celebrations(prefs)
        b.streak(streakOf(7, day))
        assertEquals(1, b.queue.size)
        b.started(b.queue.first())
        b.finished(b.queue.first())
        // Played once: never again, not even after a delete and re-log the same day, nor the next morning.
        val c = Celebrations(prefs)
        c.streak(streakOf(7, day))
        assertTrue(c.queue.isEmpty())
        // 14 days later, the next milestone.
        c.streak(streakOf(14, day.plusDays(7)))
        assertEquals(1, (c.queue.single() as Celebration.Milestone).step)
        c.started(c.queue.single())
        c.finished(c.queue.single())
        // A past meal deleted cuts that run to 7 days: no replay of 7.
        val d = Celebrations(prefs)
        d.streak(streakOf(7, day.plusDays(7)))
        assertTrue(d.queue.isEmpty())
        // That shortened run climbs back to 14: no replay of 14.
        d.streak(streakOf(14, day.plusDays(14)))
        assertTrue(d.queue.isEmpty())
        // A new run after a break plays 7 again.
        d.streak(streakOf(7, day.plusDays(30)))
        assertEquals(0, (d.queue.single() as Celebration.Milestone).step)
    }

    @Test fun aRecordOnAMilestoneDayPlaysFirstThenTheMilestone() {
        val c = Celebrations()
        rule.setContent { GzTheme(Palettes.light) { CelebrationOverlay(c, Party.Performance) } }
        rule.mainClock.autoAdvance = false
        rule.runOnUiThread {
            c.record("New record: Squat 245 lb", androidx.compose.ui.geometry.Offset(300f, 600f))
            c.streak(streakOf(7, LocalDate.of(2026, 11, 29)))
            // Off the UI's own handlers, the write reaches the paused test clock only when sent.
            androidx.compose.runtime.snapshots.Snapshot.sendApplyNotifications()
        }
        rule.mainClock.advanceTimeBy(300)
        rule.onNodeWithTag(PARTY_TAG).assertExists()
        assertTrue(c.queue.first() is Celebration.Record)
        rule.mainClock.advanceTimeBy(Ladder.record.durationMs.toLong() + 200)
        assertTrue(c.queue.single() is Celebration.Milestone)
        rule.mainClock.advanceTimeBy(Ladder.milestone(0).durationMs.toLong() + 200)
        assertTrue(c.queue.isEmpty())
    }

    @Test fun theStreakLineAsksAboutTheDayTheWorkoutTabsClockShows() {
        val pinned = OffsetDateTime.parse("2020-03-14T09:30:00-07:00")
        val asked = mutableListOf<LocalDate>()
        rule.setContent {
            GzTheme(Palettes.light) {
                HomeScreen(Demo.state.copy(active = null), {}, {}, now = { pinned }, streakOf = { asked += it; streakOf(3, it) })
            }
        }
        rule.waitForIdle()
        assertEquals(setOf(pinned.toLocalDate()), asked.toSet())
    }
}
