package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.account.AccountModel
import dev.gzclp.tracker.account.FakeSupabase
import dev.gzclp.tracker.account.GoogleId
import dev.gzclp.tracker.account.GoogleSignIn
import dev.gzclp.tracker.account.Http
import dev.gzclp.tracker.account.Push
import dev.gzclp.tracker.account.challengeRow
import dev.gzclp.tracker.account.rows
import dev.gzclp.tracker.account.standingRow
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
import java.time.LocalDate
import java.time.ZoneId

/** Challenges on the real app, against a fake server: the Social tab's dot comes on resume and goes once Social shows, and an invite is joined and its board opened. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ChallengesAppTest {
    @get:Rule val rule = createEmptyComposeRule()
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val server = FakeSupabase()
    private var scenario: ActivityScenario<MainActivity>? = null
    private val model get() = AppModel.get(app)
    private val id = "6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b"

    @Before fun fresh() {
        AppModel.reset()
        android.provider.Settings.Global.putFloat(app.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 0f)
        AccountModel.transport = server
        AccountModel.google = { GoogleId(server.idToken("sam.lifter@gmail.com", GoogleSignIn.sha256("raw")), "raw") }
        AccountModel.forget = {}
        Demo.build(File(app.filesDir, Mirror.NAME))
        scenario = ActivityScenario.launch(MainActivity::class.java)
        rule.waitForIdle()
    }

    @After fun close() {
        scenario?.close()
        Push.screen = null
        Push.resumed = false
        AppModel.reset()
        AccountModel.transport = Http
        AccountModel.google = GoogleSignIn::request
        AccountModel.forget = GoogleSignIn::forget
    }

    /**
     * Until two passes in a row find nothing loading or busy, a pass being: run everything queued on the account's one thread
     * ([dev.gzclp.tracker.AppModel]'s `account.net`), then let the screen go idle. A board read
     * ([dev.gzclp.tracker.account.ChallengesModel.open]) sets no flag, and the page's effect often queues it during a pass's idle,
     * after that pass's drain: the second pass runs it and puts its result on screen. Not covered: a request queued only when
     * another unflagged request's result is applied needs one more pass.
     */
    private fun settle() {
        val until = System.currentTimeMillis() + 5000
        var clear = 0
        while (clear < 2) {
            model.account.net.submit {}.get(5, java.util.concurrent.TimeUnit.SECONDS)
            rule.waitForIdle()
            val s = model.account.social.ui
            val c = model.account.challenges.ui
            clear = if (model.account.ui.busy == null && s.busy == null && !s.loading && c.busy == null && !c.loading) clear + 1 else 0
            check(System.currentTimeMillis() < until) { "Still busy: ${model.account.ui} $s $c" }
            if (clear == 0) Thread.sleep(5)
        }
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

    /** Ben in the start sheet, not Ben in the friends list behind it. */
    private fun sheetBen() {
        val all = rule.onAllNodesWithText("Ben")
        all[all.fetchSemanticsNodes().size - 1].performClick()
        settle()
    }

    private fun texts() = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.Text)).fetchSemanticsNodes()
        .flatMap { n -> n.config[SemanticsProperties.Text].map { it.text.replace("⁨", "").replace("⁩", "").replace(' ', ' ') } }

    private fun shows(text: String) = assertTrue("\"$text\" not shown in ${texts()}", texts().any { text in it })

    private fun dot() = rule.onAllNodesWithContentDescription("New", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    /** Away and back, as when the phone is unlocked: the app reads challenges on resume. */
    private fun resume() {
        scenario!!.moveToState(Lifecycle.State.STARTED)
        scenario!!.moveToState(Lifecycle.State.RESUMED)
        settle()
    }

    @Test fun anInviteLightsTheDotUntilSocialShowsItThenJoiningOpensTheBoard() {
        server.users["ben"] = "ben@example.com"
        server.profile("ben", "Ben", "7K3M9QAZ")
        tab("Social")
        tap("Sign in with Google")
        tap("Save name")
        val me = model.account.account.session!!.userId
        server.friendships[me to "ben"] = "accepted"
        tab("Workout")
        assertTrue("nothing to see yet", !dot())

        // Ben invites Sam to days lifted from tomorrow.
        val tomorrow = LocalDate.now(ZoneId.systemDefault()).plusDays(1)
        server.challengeLists[me] = rows(challengeRow(id, "invited", tomorrow, weeks = 1, members = 1, zone = ZoneId.systemDefault().id))
        resume()
        assertTrue("an invite lights the dot", dot())
        tab("Social")
        assertTrue("Social showing it clears the dot", !dot())
        shows("From Ben, 1 week, starts tomorrow")
        tab("Workout")
        resume()
        assertTrue("seen stays seen", !dot())

        // Join: the consent sheet, then the list shows it joined.
        tab("Social")
        tap("Join")
        shows("Join Ben's challenge?")
        shows("Everyone in the challenge sees your name and, as it goes, the days you lift.")
        server.challengeLists[me] = rows(challengeRow(id, "upcoming", tomorrow, weeks = 1, members = 2, zone = ZoneId.systemDefault().id))
        server.boards[id] = rows(standingRow("Ben", 0, 1), standingRow("Sam Lifter", 0, 1, true))
        rule.onAllNodes(hasText("Join") and hasClickAction()).fetchSemanticsNodes().let { assertEquals("the row's and the sheet's", 2, it.size) }
        rule.onAllNodes(hasText("Join") and hasClickAction())[1].performClick()
        settle()
        assertEquals(1, server.requests.count { it.endsWith("rpc/join_challenge") })
        shows("From Ben, starts tomorrow")
        tap("Days lifted")
        shows("Ben's challenge")
        shows("Joined")
        shows("Sam Lifter (you)")
        shows("Leave challenge")
    }

    /** A tapped notification opens its challenge, and a push about it while it shows reads it again instead of notifying. */
    @Test fun aTappedPushOpensItsChallengeAndOneForTheScreenInFrontReadsItAgain() {
        server.users["ben"] = "ben@example.com"
        server.profile("ben", "Ben", "7K3M9QAZ")
        tab("Social")
        tap("Sign in with Google")
        tap("Save name")
        val me = model.account.account.session!!.userId
        server.friendships[me to "ben"] = "accepted"
        val tomorrow = LocalDate.now(ZoneId.systemDefault()).plusDays(1)
        server.challengeLists[me] = rows(challengeRow(id, "upcoming", tomorrow, weeks = 1, members = 2, zone = ZoneId.systemDefault().id))
        server.boards[id] = rows(standingRow("Ben", 0, 1), standingRow("Sam Lifter", 0, 1, true))
        tab("Workout")

        model.account.opening = Push.challenge(id)
        settle()
        shows("Ben's challenge")
        assertEquals(Push.challenge(id), Push.screen)
        val joined = Push.note(mapOf("to" to me, "type" to "challenge_joined", "challenge" to id, "name" to "Ada", "mine" to "false"), me)!!
        assertTrue(Push.refreshes(joined))

        server.boards[id] = rows(standingRow("Ada", 0, 1), standingRow("Ben", 0, 1), standingRow("Sam Lifter", 0, 1, true))
        val boards = server.requests.count { it.endsWith("rpc/challenge_board") }
        model.account.reload()
        settle()
        assertEquals(boards + 1, server.requests.count { it.endsWith("rpc/challenge_board") })
        shows("Ada")
    }

    /** Ben removes Sam while Sam's invite shows: Join is refused, and the notice stands alone, with no Decline or Join under it. */
    @Test fun aJoinRefusedAsNotInvitedTakesTheInviteOffTheList() {
        server.users["ben"] = "ben@example.com"
        server.profile("ben", "Ben", "7K3M9QAZ")
        tab("Social")
        tap("Sign in with Google")
        tap("Save name")
        val me = model.account.account.session!!.userId
        server.friendships[me to "ben"] = "accepted"
        val tomorrow = LocalDate.now(ZoneId.systemDefault()).plusDays(1)
        server.challengeLists[me] = rows(challengeRow(id, "invited", tomorrow, weeks = 1, members = 1, zone = ZoneId.systemDefault().id))
        tab("Workout")
        tab("Social")
        shows("From Ben, 1 week, starts tomorrow")

        server.friendships.remove(me to "ben")
        server.challengeLists[me] = "[]"
        server.refuseChallenge = "not_invited"
        val reads = server.requests.count { it.endsWith("rpc/my_challenges") }
        tap("Join")
        rule.onAllNodes(hasText("Join") and hasClickAction())[1].performClick()
        settle()
        shows("This invite is no longer open: it was called off, or you and its starter are no longer friends.")
        assertEquals("the list is read again", reads + 1, server.requests.count { it.endsWith("rpc/my_challenges") })
        assertTrue(texts().none { "From Ben" in it || it == "Decline" || it == "Join" })
    }

    @Test fun startingAChallengeFromSocial() {
        server.users["ben"] = "ben@example.com"
        server.profile("ben", "Ben", "7K3M9QAZ")
        tab("Social")
        tap("Sign in with Google")
        tap("Save name")
        val me = model.account.account.session!!.userId
        server.friendships[me to "ben"] = "accepted"
        tab("Workout")
        tab("Social")
        tap("Start a challenge")
        shows("A point for each day you lift.")
        sheetBen()
        rule.onNode(hasText("Start") and hasClickAction()).performClick()
        settle()
        assertEquals(1, server.requests.count { it.endsWith("rpc/start_challenge") })
        assertTrue(rule.onAllNodesWithText("A point for each day you lift.", substring = true).fetchSemanticsNodes().isEmpty())

        // A refusal keeps the sheet open and says why.
        server.refuseChallenge = "too_many_challenges"
        tap("Start a challenge")
        sheetBen()
        rule.onNode(hasText("Start") and hasClickAction()).performClick()
        settle()
        shows("You are in 10 challenges that have not ended. Leave one first.")
        shows("A point for each day you lift.")
    }
}
