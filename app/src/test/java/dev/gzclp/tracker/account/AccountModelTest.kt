package dev.gzclp.tracker.account

import android.app.Activity
import android.app.Application
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.sync.Mirror
import dev.gzclp.tracker.ui.AccountBusy
import dev.gzclp.tracker.ui.BackupState
import dev.gzclp.tracker.ui.Demo
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.File
import java.time.Duration
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** The account as the app runs it: what goes up when, what waits, and that the phone's log is never at risk. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class AccountModelTest {
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val server = FakeSupabase()
    private var forgot = 0
    private lateinit var model: AppModel
    private val account get() = model.account
    private val activity by lazy { Robolectric.buildActivity(Activity::class.java).get() }

    @Before fun start() {
        AppModel.reset()
        AccountModel.transport = server
        AccountModel.google = { GoogleId(server.idToken("lifter@example.com", GoogleSignIn.sha256("raw")), "raw") }
        AccountModel.forget = { forgot++ }
    }

    @After fun reset() {
        AppModel.reset()
        AccountModel.transport = Http
        AccountModel.google = GoogleSignIn::request
        AccountModel.forget = GoogleSignIn::forget
    }

    private fun open(withLog: Boolean = true) {
        if (withLog) Demo.build(File(app.filesDir, Mirror.NAME))
        model = AppModel.get(app)
    }

    /** Runs the main thread until [done], while the account's own thread works. */
    private fun settle(done: () -> Boolean = { account.ui.busy == null }) {
        val until = System.currentTimeMillis() + 5000
        while (true) {
            shadowOf(Looper.getMainLooper()).idle()
            if (done()) return
            check(System.currentTimeMillis() < until) { "Still waiting: ${account.ui}" }
            Thread.sleep(5)
        }
    }

    private fun signIn() {
        CoroutineScope(Dispatchers.Unconfined).launch { account.signIn(activity) }
        settle()
    }

    private fun weighIn() = model.dispatch { listOf(BodyWeightLogged(UUID.randomUUID().toString(), "2026-11-30T07:00:00-08:00", 181.0)) }
    private fun lines() = model.store.bytes().decodeToString().lines().filter { it.isNotBlank() }
    // The server's maps change on the account's thread, under the server's lock.
    private fun backedUp() = synchronized(server) { server.log("u1").values.toList() }
    private fun posts() = server.requests.count { it == "POST rest/v1/log_lines" }
    /** The lifts friends would see, by key, against what the phone's log makes of them. */
    private fun shared() = synchronized(server) { server.lifts("u1").keys.map { "${it.first}\t${it.second}" }.toSet() }
    private fun fromLog() = Lifts.rows(model.store.state.value, java.time.OffsetDateTime.now()).map { it.key }.toSet()

    @Test fun signedOutNothingIsEverSent() {
        open()
        weighIn()
        model.refresh()
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMinutes(5))
        Thread.sleep(50)
        assertTrue(server.requests.isEmpty())
        assertFalse(account.ui.signedIn)
    }

    @Test fun signingInBacksUpTheWholeLogAndShowsWhoAndWhen() {
        open()
        signIn()
        assertTrue(account.ui.signedIn)
        assertEquals("lifter@example.com", account.ui.email)
        assertEquals("Sam Lifter", account.ui.name)
        assertEquals(BackupState.Idle, account.ui.backup)
        assertNotNull(account.ui.lastBackup)
        assertEquals(lines(), backedUp())
        assertTrue(fromLog().size > 100)
        assertEquals(fromLog(), shared())
        // The session lives in its own file, never in the log or the sync folder's copy of it.
        val token = account.account.session!!.access
        assertFalse(model.store.bytes().decodeToString().contains(token))
        assertTrue(app.getSharedPreferences("gzclp", 0).all.values.none { it.toString().contains(token) })
    }

    @Test fun newLinesGoUpOnceLoggingPauses() {
        open()
        signIn()
        server.requests.clear()
        weighIn()
        weighIn()
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(AccountModel.QUIET_MS - 1000))
        Thread.sleep(50)
        assertEquals(0, posts())
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(2))
        settle { posts() == 1 && backedUp().size == lines().size }
        assertEquals(lines(), backedUp())
    }

    @Test fun noNetworkWaitsAndLoggingGoesOn() {
        open()
        signIn()
        server.offline = true
        weighIn()
        account.backUp()
        settle()
        assertEquals(BackupState.Offline, account.ui.backup)
        assertEquals(lines().size - 1, backedUp().size)
        server.offline = false
        model.refresh()
        settle { backedUp().size == lines().size }
        settle { account.ui.backup == BackupState.Idle }
    }

    @Test fun aPausedProjectWaits() {
        open()
        signIn()
        server.paused = true
        account.backUp()
        settle()
        assertEquals(BackupState.Unavailable, account.ui.backup)
    }

    @Test fun aFullServerWaitsHoursOnItsOwnButBackUpNowStillTries() {
        open()
        signIn()
        server.serverFull = true
        weighIn()
        account.backUp()
        settle()
        assertEquals(BackupState.ServerBusy, account.ui.backup)
        server.requests.clear()
        model.refresh()
        weighIn()
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMinutes(1))
        Thread.sleep(50)
        // Coming back reads challenges; the backup sends nothing.
        assertEquals(emptyList<String>(), server.requests.filterNot { it.endsWith("rpc/my_challenges") })
        server.serverFull = false
        account.backUp()
        settle()
        assertEquals(BackupState.Idle, account.ui.backup)
        assertEquals(lines(), backedUp())
    }

    @Test fun aFullBackupSaysSoAndStopsTrying() {
        open()
        server.maxLines = 3
        signIn()
        assertEquals(BackupState.Full, account.ui.backup)
        server.requests.clear()
        model.refresh()
        Thread.sleep(50)
        // Coming back reads challenges; the backup sends nothing.
        assertEquals(emptyList<String>(), server.requests.filterNot { it.endsWith("rpc/my_challenges") })
    }

    @Test fun anExpiredSessionAsksToSignInAgain() {
        open()
        signIn()
        server.logs.clear()
        // Signed out everywhere from another phone: both tokens are gone.
        server.send("POST", "x/auth/v1/logout?scope=global", mapOf("apikey" to "sb_publishable_x", "Authorization" to "Bearer ${account.account.session!!.access}"), "{}")
        account.backUp()
        settle()
        assertEquals(BackupState.Expired, account.ui.backup)
        assertTrue(account.ui.signedIn)
    }

    @Test fun restoringReplacesThePhonesLogKeepsTheOldOneAndBacksUpAfter() {
        open(withLog = false)
        signIn()
        val text = File(app.cacheDir, "demo.jsonl").also { Demo.build(it) }.readText()
        text.lines().filter { it.isNotBlank() }.forEachIndexed { i, l -> server.log("u1")[i + 1L] = l }
        weighIn()
        account.backUp()
        settle()
        assertEquals(BackupState.Diverged, account.ui.backup)
        account.restore()
        settle()
        assertTrue(model.store.state.value.started)
        assertTrue(account.ui.notice!!.startsWith("Restored "))
        assertTrue(app.filesDir.listFiles()!!.any { it.name.startsWith(Mirror.NAME + ".replaced-") })
        assertEquals(BackupState.Idle, account.ui.backup)
        assertEquals(lines(), backedUp())
        assertEquals(fromLog(), shared())
    }

    @Test fun anEmptyBackupRestoresNothing() {
        open()
        signIn()
        server.log("u1").clear()
        val before = model.store.bytes()
        account.restore()
        settle()
        assertEquals("Your backup is empty, so nothing changed.", account.ui.notice)
        assertTrue(before.contentEquals(model.store.bytes()))
    }

    @Test fun keepingThisPhonesLogReplacesTheBackupAndTheLifts() {
        open()
        server.log("u1")[1] = """{"v":2,"seq":1,"other":"phone"}"""
        server.lifts("u1")["other" to "squat"] = kotlinx.serialization.json.buildJsonObject { put("session_id", kotlinx.serialization.json.JsonPrimitive("other")) }
        signIn()
        assertEquals(BackupState.Diverged, account.ui.backup)
        // Until the user chooses, friends go on seeing what the other phone sent.
        assertEquals(0, server.requests.count { it.contains("rest/v1/lifts") })
        account.keepPhone()
        settle()
        assertEquals(BackupState.Idle, account.ui.backup)
        assertEquals(lines(), backedUp())
        assertEquals(fromLog(), shared())
    }

    @Test fun deletingTheBackupStopsBackingUpUntilBackUpNow() {
        open()
        signIn()
        account.deleteBackup()
        settle()
        assertTrue(backedUp().isEmpty())
        assertTrue("friends stop seeing the lifts", shared().isEmpty())
        assertEquals(BackupState.Off, account.ui.backup)
        assertNull(account.ui.lastBackup)
        weighIn()
        model.refresh()
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMinutes(1))
        Thread.sleep(50)
        assertTrue(backedUp().isEmpty())
        assertTrue(shared().isEmpty())
        account.backUp()
        settle()
        assertEquals(lines(), backedUp())
        assertEquals(fromLog(), shared())
    }

    @Test fun deletingWithNoNetworkDeletesNothingAndSaysSo() {
        open()
        signIn()
        server.offline = true
        account.deleteBackup()
        settle()
        assertEquals("No connection, so nothing was deleted.", account.ui.notice)
        assertEquals("the notice belongs to the delete rows", AccountBusy.Deleting, account.ui.noticeFrom)
        account.refresh()
        settle()
        assertEquals("No connection, so nothing was deleted.", account.ui.notice)
        assertEquals("coming back to the page keeps it there", AccountBusy.Deleting, account.ui.noticeFrom)
        assertEquals(lines(), backedUp())
        server.offline = false
        server.fails = IllegalStateException("Unexpected JSON token at offset 0")
        account.deleteBackup()
        settle()
        assertEquals("Could not finish, so nothing was deleted. Try again in a minute.", account.ui.notice)
        server.fails = null
        server.offline = true
        account.deleteAccount()
        settle()
        assertTrue(account.ui.signedIn)
        assertTrue("u1" in server.users)
    }

    @Test fun deletingTheAccountSignsOutAndKeepsThePhonesLog() {
        open()
        signIn()
        val before = model.store.bytes()
        account.deleteAccount()
        settle()
        assertFalse(account.ui.signedIn)
        assertFalse("u1" in server.users)
        assertEquals("Your account was deleted. Your log stays on this phone.", account.ui.notice)
        assertTrue(before.contentEquals(model.store.bytes()))
        assertEquals(1, forgot)
    }

    @Test fun signingOutForgetsTheSessionHereFirst() {
        open()
        signIn()
        account.signOut()
        assertFalse(account.ui.signedIn)
        assertTrue(app.getSharedPreferences(Account.FILE, 0).all.isEmpty())
        settle { forgot == 1 }
        assertTrue(server.requests.contains("POST auth/v1/logout?scope=local"))
    }

    @Test fun aCancelledOrFailedSignInChangesNothing() {
        open()
        AccountModel.google = { throw SignInCancelled() }
        signIn()
        assertFalse(account.ui.signedIn)
        assertNull(account.ui.notice)
        AccountModel.google = { GoogleId(server.idToken("lifter@example.com", GoogleSignIn.sha256("raw")), "other") }
        signIn()
        assertFalse(account.ui.signedIn)
        assertEquals("Could not sign in. Try again in a minute.", account.ui.notice)
        server.offline = true
        AccountModel.google = { GoogleId(server.idToken("lifter@example.com", GoogleSignIn.sha256("raw")), "raw") }
        signIn()
        assertEquals("No connection, so you are not signed in.", account.ui.notice)
    }
}
