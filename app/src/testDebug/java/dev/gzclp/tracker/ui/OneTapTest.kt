package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import dev.gzclp.tracker.engine.Activities
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.food.Product
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.CardioRun
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.weighInScale
import dev.gzclp.tracker.log.StretchLogged
import dev.gzclp.tracker.stretch.StretchMoves
import dev.gzclp.tracker.stretch.StretchPlayerState
import dev.gzclp.tracker.stretch.StretchRoutine
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.OffsetDateTime

/** A fast second tap on a button that writes to the log runs it once; a tap after [ONCE_MS] runs it again. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class OneTapTest {
    @get:Rule val rule = createComposeRule()

    private val now = OffsetDateTime.parse("2026-11-25T08:00:00-08:00")
    private val setup = Commands.setup(Lift.entries.associateWith { 100 }, Programs.GZCLP).fold(AppState()) { s, e -> s.apply(Entry(0, now, e)) }

    private fun clickLabel(label: String) = SemanticsMatcher("click label $label") { it.config.getOrNull(SemanticsActions.OnClick)?.label == label }

    private fun SemanticsNodeInteraction.doubleTap() = rule.tapTwice({ this }, { this })

    @Test fun aTapAfterTheWindowRunsAgain() {
        val logged = mutableListOf<Int>()
        rule.setContent { InteractiveCup(350, { logged += it }) }
        val cup = rule.onNodeWithContentDescription("Log one cup")
        rule.tapTwice({ cup }, { cup }, gapMs = ONCE_MS)
        assertEquals(listOf(350, 350), logged)
    }

    @Test fun aDoubleTapOnTheCupLogsOneCup() {
        val logged = mutableListOf<Int>()
        rule.setContent { InteractiveCup(350, { logged += it }) }
        rule.onNodeWithContentDescription("Log one cup").doubleTap()
        assertEquals(listOf(350), logged)
    }

    @Test fun aDoubleTapOnTheWaterPagesButtonLogsOneCup() {
        val logged = mutableListOf<Int>()
        rule.setContent { WaterScreen(AppState(), now.toLocalDate(), now.toLocalDate(), { java.time.LocalTime.NOON }, cupSizeMl = 250, onLogWater = { logged += it }, pace = false) }
        rule.onNodeWithText("Log 250 ml").doubleTap()
        assertEquals(listOf(250), logged)
    }

    /** A top set's check logs on the first tap; a fast second tap must not clear it again. */
    @Test fun aDoubleTapOnATopSetsCheckLogsItOnce() {
        val events = mutableListOf<Event>()
        var state by mutableStateOf(Commands.startTop(setup, now).fold(setup) { s, e -> s.apply(Entry(1, now, e)) })
        fun write(e: List<Event>) {
            events += e
            state = e.fold(state) { s, ev -> s.apply(Entry(2, now, ev)) }
        }
        rule.setContent {
            TopSetsScreen(
                state,
                { ex, w, r, n, right -> write(Commands.logSet(state, ex, 1, r, w, now, emptyMap(), sets = n, right = right)) },
                { ex -> write(Commands.clearSet(state, ex, 1)) },
                {},
            )
        }
        val first = topLines(state, emptyList()).first()
        rule.tapTwice({ rule.onNode(clickLabel("Log ${first.name} top set")) }, { rule.onNode(clickLabel("Clear ${first.name} top set")) })
        assertEquals(1, events.size)
        assertEquals(1, state.active!!.sets.size)
    }

    @Test fun aDoubleTapOnSaveCardioSavesOnce() {
        val run = CardioRun("", "running", Activities.of("running")!!.name, now.minusHours(1))
        assertSheetConfirmsOnce(SheetState.CardioStop(run, 3600, 1800, now = now), "Save cardio")
    }

    @Test fun aDoubleTapOnSaveWeighInSavesOnce() {
        assertSheetConfirmsOnce(SheetState.BodyWeight(null, weighInScale(null, now.toLocalDate()), now, now.toLocalDate()), "Save", substring = true)
    }

    @Test fun aDoubleTapOnAddScannedFoodAddsOnce() {
        val product = Product("0123456789012", "Oat bar", null, 200, "1 bar")
        assertSheetConfirmsOnce(SheetState.Scan(now.toLocalDate(), ScanStage.Found(product)), "Add 200 kcal")
    }

    private fun assertSheetConfirmsOnce(start: SheetState, button: String, substring: Boolean = false) {
        val saved = mutableListOf<SheetState>()
        rule.setContent {
            var s by remember { mutableStateOf(start) }
            Column { SheetContent(s, setup, { s = it }, {}, { saved += it }) }
        }
        rule.onNodeWithText(button, substring = substring).doubleTap()
        assertEquals(1, saved.size)
    }

    @Test fun aDoubleTapOnQuickLogLogsOnce() {
        var logs = 0
        rule.setContent { Column { QuickLogSheet(setup, { now }, exercise = "squat") { _, _, _, _, _ -> logs++ } } }
        rule.onNodeWithText("Log ", substring = true).doubleTap()
        assertEquals(1, logs)
    }

    @Test fun aDoubleTapOnLogRoutineLogsOnce() {
        val move = StretchMoves.BUTTERFLY_STRETCH.copy(holdSec = 2)
        val logged = mutableListOf<StretchLogged>()
        rule.mainClock.autoAdvance = false
        rule.setContent { GuidedStretchPlayerScreen(StretchRoutine("t", "Test", "", "", listOf(move)), {}, { logged += it }) }
        rule.mainClock.advanceTimeBy((StretchPlayerState.READY_SEC + move.holdSec + 1) * 1000L + 500)
        rule.mainClock.autoAdvance = true
        rule.onNodeWithText("Log routine").doubleTap()
        assertEquals(1, logged.size)
    }
}
