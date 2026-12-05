package dev.gzclp.tracker.ui

import android.app.Application
import java.time.Duration
import org.robolectric.shadows.ShadowNetwork
import org.robolectric.Shadows.shadowOf
import androidx.lifecycle.Lifecycle
import android.os.Looper
import android.net.ConnectivityManager
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.account.Account
import dev.gzclp.tracker.account.AccountModel
import dev.gzclp.tracker.account.FakeSupabase
import dev.gzclp.tracker.account.GoogleId
import dev.gzclp.tracker.account.GoogleSignIn
import dev.gzclp.tracker.account.Http
import dev.gzclp.tracker.log.BodyWeightLogged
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
import java.util.concurrent.ConcurrentLinkedQueue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** The account on the real app: the setup's step, Settings, Account, and each question, against a fake server. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class AccountUiTest {
    @get:Rule val rule = createEmptyComposeRule()
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val server = FakeSupabase()
    private var scenario: ActivityScenario<MainActivity>? = null
    private val model get() = AppModel.get(app)

    @Before fun fresh() {
        AppModel.reset()
        android.provider.Settings.Global.putFloat(app.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 0f)
        AccountModel.transport = server
        AccountModel.google = { GoogleId(server.idToken("sam.lifter@gmail.com", GoogleSignIn.sha256("raw")), "raw") }
        AccountModel.forget = {}
    }

    @After fun close() {
        scenario?.close()
        // The next test class may share this sandbox: leave no model behind for it.
        AppModel.reset()
        AccountModel.transport = Http
        AccountModel.google = GoogleSignIn::request
        AccountModel.forget = GoogleSignIn::forget
    }

    private fun launch(withLog: Boolean) {
        if (withLog) Demo.build(File(app.filesDir, Mirror.NAME))
        scenario = ActivityScenario.launch(MainActivity::class.java)
        rule.waitForIdle()
    }

    /** Until the account's own thread is done and the screen has caught up. */
    private fun settle() {
        val until = System.currentTimeMillis() + 5000
        while (true) {
            rule.waitForIdle()
            if (model.account.ui.busy == null) break
            check(System.currentTimeMillis() < until) { "Still busy: ${model.account.ui}" }
            Thread.sleep(5)
        }
        rule.waitForIdle()
    }

    private fun tap(text: String, last: Boolean = false) {
        val nodes = rule.onAllNodesWithText(text)
        val node = if (last) nodes.onLast() else nodes.onFirst()
        runCatching { node.performScrollTo() }
        node.performClick()
        settle()
    }
    private fun shows(text: String) = assertTrue("\"$text\" not shown", rule.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty())
    private fun gone(text: String) = assertTrue("\"$text\" still shown", rule.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isEmpty())
    private fun openAccount() {
        rule.onNodeWithContentDescription("Settings").performClick()
        rule.waitForIdle()
        tap("Account")
    }
    private fun weighIn() = rule.runOnIdle { model.dispatch { listOf(BodyWeightLogged(java.util.UUID.randomUUID().toString(), "2026-11-30T07:00:00-08:00", 181.0)) } }
    private fun lines() = model.store.bytes().decodeToString().lines().filter { it.isNotBlank() }

    @Test fun skippingTheAccountStepIsOneTapAndSendsNothing() {
        launch(withLog = false)
        shows("Sign in to restore your backup")
        tap("Skip")
        shows("What each workout is built from.")
        assertTrue(server.requests.isEmpty())
        assertTrue(app.getSharedPreferences(Account.FILE, 0).all.isEmpty())
    }

    /** Signs in on the setup's account step through [signIn], finds the backup made on another phone, and restores it; returns that backup's lines. */
    private fun restoreDuringSetup(signIn: () -> Unit = { tap("Sign in") }): List<String> {
        val demo = File(app.cacheDir, "demo.jsonl").also { Demo.build(it) }.readLines().filter { it.isNotBlank() }
        server.users["u1"] = "sam.lifter@gmail.com"
        demo.forEachIndexed { i, l -> server.log("u1")[i + 1L] = l }
        launch(withLog = false)
        signIn()
        shows("sam.lifter@gmail.com")
        shows("You have a backup of ${"%,d".format(demo.size)} entries.")
        tap("Restore backup")
        return demo
    }

    @Test fun signingInDuringSetupFindsABackupAndRestoringItEndsTheSetup() {
        val demo = restoreDuringSetup()
        gone("Sign in to restore your backup")
        assertTrue(model.store.state.value.started)
        assertEquals(demo, lines().take(demo.size))
    }

    /**
     * The test's coroutines resume on whatever thread wakes them, so a state the screen reads that is written from the network or disk
     * thread recomposes and lays out from there: views touched from the wrong thread, or a layout inside a layout. Sign-in is started
     * from a scope that always resumes that way, so its writes are checked every run rather than when the timing allows.
     */
    @Test fun signingInAndRestoringWriteWhatTheScreenReadsOnTheMainThread() {
        val offMain = ConcurrentLinkedQueue<String>()
        val watch = Snapshot.registerGlobalWriteObserver { if (Looper.myLooper() != Looper.getMainLooper()) offMain.add("${Thread.currentThread().name}: $it") }
        try {
            restoreDuringSetup {
                scenario!!.onActivity { CoroutineScope(Dispatchers.Unconfined).launch { model.account.signIn(it) } }
                settle()
            }
            gone("Sign in to restore your backup")
        } finally {
            watch.dispose()
        }
        assertTrue(offMain.joinToString("\n"), offMain.isEmpty())
    }

    @Test fun signingInDuringSetupWithNoBackupContinues() {
        launch(withLog = false)
        tap("Sign in")
        shows("Your log is backed up as you train.")
        tap("Continue")
        shows("What each workout is built from.")
    }

    @Test fun settingsShowsWhoIsSignedInAndWhenTheLogWentUp() {
        launch(withLog = true)
        rule.onNodeWithContentDescription("Settings").performClick()
        rule.waitForIdle()
        shows("Signed out")
        tap("Account")
        shows("Optional: signing in backs up your log")
        tap("Sign in with Google")
        shows("Sam Lifter")
        shows("sam.lifter@gmail.com")
        shows("Last backed up ")
        assertEquals(lines(), server.log("u1").values.toList())
    }

    /** The phone's connection comes back: every callback the app registered hears it, and backup tries again a moment later. */
    private fun connectionReturns(until: () -> Boolean) {
        val cm = app.getSystemService(ConnectivityManager::class.java)
        rule.runOnIdle { shadowOf(cm).networkCallbacks.forEach { it.onAvailable(ShadowNetwork.newInstance(1)) } }
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(AccountModel.RETRY_MS))
        rule.waitUntil(5000) { until() }
        rule.waitForIdle()
    }

    private fun showing(text: String) = rule.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty()

    @Test fun noNetworkAndAPausedProjectSayBackupWaitsAndLoggingGoesOn() {
        launch(withLog = true)
        openAccount()
        tap("Sign in with Google")
        server.offline = true
        weighIn()
        tap("Back up now")
        shows("Waiting for a connection. Your log is safe on this phone.")
        assertEquals(lines().size - 1, server.log("u1").size)
        rule.onNode(hasText("Back up now") and hasClickAction()).assertDoesNotExist()
        server.offline = false
        server.paused = true
        connectionReturns { showing("Waiting for the server.") }
        shows("Waiting for the server. Your log is safe on this phone.")
        server.paused = false
        connectionReturns { showing("Last backed up ") }
        assertEquals(lines(), server.log("u1").values.toList())
    }

    /** The server short of room holds backup for hours; the app coming to the front says so, and logging goes on. */
    @Test fun aServerShortOfRoomSaysBackupWaitsHours() {
        launch(withLog = true)
        openAccount()
        tap("Sign in with Google")
        server.serverFull = true
        weighIn()
        scenario!!.moveToState(Lifecycle.State.STARTED)
        scenario!!.moveToState(Lifecycle.State.RESUMED)
        rule.waitUntil(5000) { showing("The server is short of room") }
        shows("The server is short of room, so backup waits a few hours.")
        rule.onNode(hasText("Back up now") and hasClickAction()).assertDoesNotExist()
    }

    @Test fun deletingTheBackupAsksFirstAndSaysWhatGoes() {
        launch(withLog = true)
        openAccount()
        tap("Sign in with Google")
        tap("Delete backup")
        shows("Delete your backup?")
        shows("The copy of your log on the server is deleted, and friends stop seeing your lifts. Your log on this phone stays.")
        tap("Cancel")
        assertEquals(lines(), server.log("u1").values.toList())
        tap("Delete backup")
        tap("Delete backup", last = true)
        shows("Off since you deleted your backup.")
        assertTrue(server.log("u1").isEmpty())
        tap("Back up now")
        shows("Last backed up ")
        assertEquals(lines(), server.log("u1").values.toList())
    }

    @Test fun deletingTheAccountAsksFirstThenSignsOut() {
        launch(withLog = true)
        val before = model.store.bytes()
        openAccount()
        tap("Sign in with Google")
        tap("Delete account")
        shows("Your account, your backup, your friend code and your friends are deleted from the server")
        tap("Delete account", last = true)
        shows("Your account was deleted. Your log stays on this phone.")
        shows("Sign in with Google")
        assertTrue(before.contentEquals(model.store.bytes()))
    }

    @Test fun restoringFromTheBackupAsksFirst() {
        launch(withLog = true)
        openAccount()
        tap("Sign in with Google")
        tap("Restore from backup")
        shows("Everything logged on this phone is replaced by your backup.")
        tap("Restore backup")
        shows("Restored ")
        // The notice answers that tap: it is gone once the page is left and opened again.
        rule.onNodeWithContentDescription("Back").performClick()
        settle()
        tap("Account")
        gone("Restored ")
    }

    @Test fun twoLogsThatDifferOfferBothAndSettingsFlagsIt() {
        server.users["u1"] = "sam.lifter@gmail.com"
        server.log("u1")[1] = """{"v":2,"seq":1,"other":"phone"}"""
        launch(withLog = true)
        openAccount()
        tap("Sign in with Google")
        shows("This phone's log and your backup of 1 entry differ. Choose which to keep.")
        shows("Use the backup")
        tap("Keep this phone's log")
        shows("Your backup on the server is deleted, and this phone's log is backed up in its place.")
        tap("Replace backup")
        shows("Last backed up ")
        assertEquals(lines(), server.log("u1").values.toList())
    }

    @Test fun signingOutKeepsTheLogAndForgetsTheSession() {
        launch(withLog = true)
        openAccount()
        tap("Sign in with Google")
        tap("Sign out")
        shows("Sign in with Google")
        assertTrue(app.getSharedPreferences(Account.FILE, 0).all.isEmpty())
    }
}
