package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.account.AccountModel
import dev.gzclp.tracker.account.FakeSupabase
import dev.gzclp.tracker.account.GoogleId
import dev.gzclp.tracker.account.GoogleSignIn
import dev.gzclp.tracker.account.Http
import dev.gzclp.tracker.account.Transport
import dev.gzclp.tracker.sync.Mirror
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.util.concurrent.CountDownLatch

/** Social on the real app, against a fake server: nothing is read for it until its tab shows, and the tab works from signed out to a friend. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class SocialAppTest {
    @get:Rule val rule = createEmptyComposeRule()
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val server = FakeSupabase()
    private var scenario: ActivityScenario<MainActivity>? = null
    /** While set, a friend request waits on the server until it is counted down. */
    @Volatile private var hold: CountDownLatch? = null
    private val model get() = AppModel.get(app)

    @Before fun fresh() {
        AppModel::class.java.getDeclaredField("instance").run {
            isAccessible = true
            set(null, null)
        }
        android.provider.Settings.Global.putFloat(app.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 0f)
        AccountModel.transport = Transport { method, url, headers, body ->
            if ("rpc/request_friend" in url) hold?.await()
            server.send(method, url, headers, body)
        }
        AccountModel.google = { GoogleId(server.idToken("sam.lifter@gmail.com", GoogleSignIn.sha256("raw")), "raw") }
        AccountModel.forget = {}
        Demo.build(File(app.filesDir, Mirror.NAME))
        scenario = ActivityScenario.launch(MainActivity::class.java)
        rule.waitForIdle()
    }

    @After fun close() {
        scenario?.close()
        AppModel::class.java.getDeclaredField("instance").run {
            isAccessible = true
            set(null, null)
        }
        AccountModel.transport = Http
        AccountModel.google = GoogleSignIn::request
        AccountModel.forget = GoogleSignIn::forget
    }

    /** Until the account's and Social's work is done and the screen has caught up. */
    private fun settle() {
        val until = System.currentTimeMillis() + 5000
        while (true) {
            rule.waitForIdle()
            val s = model.account.social.ui
            if (model.account.ui.busy == null && s.busy == null && !s.loading) break
            check(System.currentTimeMillis() < until) { "Still busy: ${model.account.ui} $s" }
            Thread.sleep(5)
        }
        rule.waitForIdle()
    }

    private fun tab(name: String) {
        rule.onNode(hasText(name) and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)).performClick()
        settle()
    }

    private fun tap(text: String) {
        val node = rule.onAllNodesWithText(text).onFirst()
        runCatching { node.performScrollTo() }
        node.performClick()
        settle()
    }

    private fun shows(text: String) = assertTrue("\"$text\" not shown", rule.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty())

    /** What only Social reads; the backup's own `lifts` calls (its keys, its uploads) are expected. */
    private fun socialReads() = server.requests.filter {
        it.contains("rest/v1/profiles") || it.contains("rest/v1/friend_codes") || it.contains("rest/v1/friendships") ||
            it.contains("rpc/request_friend") || it.startsWith("GET rest/v1/lifts?user_id=in.") ||
            (it.startsWith("GET rest/v1/lifts?user_id=eq.") && !it.contains("select=session_id,exercise"))
    }

    @Test fun signedInWithTheSocialTabKeptButHiddenNothingIsReadForIt() {
        // Seen once signed out, the Social tab stays composed behind the others (as every tab is, soon after launch).
        tab("Social")
        shows("Add friends by code to see each other's lifts and compare your best sets.")
        assertTrue(server.requests.isEmpty())
        tab("Workout")
        rule.onNodeWithContentDescription("Settings").performClick()
        rule.waitForIdle()
        tap("Account")
        tap("Sign in with Google")
        shows("sam.lifter@gmail.com")
        assertTrue(server.requests.any { it.startsWith("POST rest/v1/lifts") })
        assertEquals(emptyList<String>(), socialReads())
        // Back on the tabs, every tab is composed again soon after, Social behind Workout: still nothing is read for it.
        scenario!!.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        settle()
        scenario!!.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        settle()
        rule.onNodeWithContentDescription("Settings").assertExists()
        rule.mainClock.advanceTimeBy(2000)
        settle()
        assertEquals(emptyList<String>(), socialReads())
        // Shown, it reads.
        tab("Social")
        shows("Choose the name friends see beside your lifts.")
        assertTrue(socialReads().isNotEmpty())
    }

    @Test fun fromSignedOutToAFriendsLifts() {
        server.users["ben"] = "ben@example.com"
        server.profile("ben", "Ben", "7K3M9QAZ")
        tab("Social")
        tap("Sign in with Google")
        shows("Choose the name friends see beside your lifts.")
        tap("Save name")
        val me = model.account.account.session!!.userId
        assertEquals("Sam Lifter", server.profiles[me])
        shows("Friend code")
        tap("Add a friend")
        shows("The person with this code will see when you train")
        rule.onNodeWithContentDescription("Friend code").performClick()
        rule.onNodeWithContentDescription("Friend code").performTextInput("7k3m 9qaz")
        // Sent, the sheet slides away still saying so: its button is not offered again on the way out.
        val held = CountDownLatch(1)
        hold = held
        rule.onNode(hasText("Send request") and hasClickAction()).performClick()
        rule.waitForIdle()
        shows("Sending…")
        rule.mainClock.autoAdvance = false
        held.countDown()
        val until = System.currentTimeMillis() + 5000
        while (model.account.social.ui.busy != null) {
            check(System.currentTimeMillis() < until) { "Still sending" }
            Thread.sleep(5)
            rule.waitForIdle()
        }
        rule.mainClock.advanceTimeByFrame()
        shows("Sending…")
        assertTrue(rule.onAllNodesWithText("Send request").fetchSemanticsNodes().isEmpty())
        rule.mainClock.autoAdvance = true
        settle()
        shows("7K3M-9QAZ")
        assertEquals("pending", server.friendships[me to "ben"])
        // Ben accepts on his phone, then the tab is looked at again.
        server.friendships[me to "ben"] = "accepted"
        tab("Workout")
        tab("Social")
        shows("Ben")
        tap("Ben")
        shows("Remove friend")
        tap("Remove friend")
        shows("You stop seeing each other's lifts at once. ⁨Ben⁩ can send you")
        // The sheet's button, not the page's row behind it.
        val both = rule.onAllNodesWithText("Remove friend")
        assertEquals(2, both.fetchSemanticsNodes().size)
        both[1].performClick()
        settle()
        assertTrue(server.friendships.isEmpty())
        shows("Add a friend")
    }
}
