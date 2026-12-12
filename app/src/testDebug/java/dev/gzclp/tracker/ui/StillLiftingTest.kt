package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.SessionDiscard
import dev.gzclp.tracker.log.SessionEnd
import dev.gzclp.tracker.log.SetCleared
import dev.gzclp.tracker.log.Store
import dev.gzclp.tracker.sync.Mirror
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.time.Duration

/** The demo's open workout, opened four hours after its last set: the app asks, and Finish ends it at that set without losing one. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class StillLiftingTest {
    private val log get() = File(ApplicationProvider.getApplicationContext<Application>().filesDir, Mirror.NAME)

    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            AppModel.reset()
            Demo.build(log)
            AppModel.clock = { Demo.now.plusHours(4) }
        }

        override fun after() = AppModel.reset()
    }
    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private fun entries() = log.readLines().filter { it.isNotBlank() }.mapNotNull { LogCodec.decode(it) }

    @Test fun finishEndsTheWorkoutAtItsLastSetAndKeepsEverySet() {
        val a = Store(log).state.value.active!!
        val last = a.sets.values.maxOf { it.ts }
        val before = entries().size
        rule.onNodeWithText("Still lifting?").assertExists()
        rule.onNodeWithText("Finish workout").performClick()
        rule.waitForIdle()
        val added = entries().drop(before)
        val end = added.single { it.event is SessionEnd }
        assertTrue("only progression lines and the end: ${added.map { it.event }}", added.all { it.ts.isEqual(last) })
        assertTrue(added.none { it.event is SetCleared })
        assertEquals(Duration.between(a.startedAt, last).seconds, (end.event as SessionEnd).durationSec)
        val s = Store(log).state.value
        assertNull(s.active)
        assertEquals(a.sets.values.map { it.event }.toSet(), s.sessions.single { it.id == a.id }.sets.toSet())
        rule.onAllNodesWithText("Still lifting?").assertCountEquals(0)
    }

    @Test fun keepGoingLeavesTheWorkoutOpenAndDoesNotAskAgain() {
        val before = entries().size
        rule.onNodeWithText("Keep going").performClick()
        rule.waitForIdle()
        assertEquals(before, entries().size)
        assertEquals(Store(log).state.value.active?.id, AppModel.get(rule.activity).store.state.value.active?.id)
        rule.onAllNodesWithText("Still lifting?").assertCountEquals(0)
    }
}

/** The demo's open workout with every set cleared, opened four hours on: Finish discards it, as End workout does a workout with no set. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class StillLiftingNoSetTest {
    private val log get() = File(ApplicationProvider.getApplicationContext<Application>().filesDir, Mirror.NAME)

    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            AppModel.reset()
            Demo.build(log)
            Store(log).dispatch(Demo.now) { s -> s.active!!.let { a -> a.sets.keys.map { SetCleared(a.id, it.exercise, it.tier.id, it.setIndex) } } }
            AppModel.clock = { Demo.now.plusHours(4) }
        }

        override fun after() = AppModel.reset()
    }
    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    @Test fun finishWritesADiscardAndKeepsNoSession() {
        val a = Store(log).state.value.active!!
        assertTrue(a.sets.isEmpty())
        val before = log.readLines().count { it.isNotBlank() }
        rule.onNodeWithText("Started, no sets logged", substring = true).assertExists()
        rule.onNodeWithText("Finish workout").performClick()
        rule.waitForIdle()
        val added = log.readLines().filter { it.isNotBlank() }.drop(before).mapNotNull { LogCodec.decode(it)?.event }
        assertEquals(listOf<Any>(SessionDiscard(a.id)), added)
        val s = Store(log).state.value
        assertNull(s.active)
        assertTrue(s.sessions.none { it.id == a.id })
    }
}
