package dev.gzclp.tracker.account

import android.app.Activity
import android.app.Application
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.sync.Mirror
import dev.gzclp.tracker.ui.BackupState
import dev.gzclp.tracker.ui.Demo
import kotlinx.coroutines.runBlocking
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
        AppModel::class.java.getDeclaredField("instance").run {
            isAccessible = true
            set(null, null)
        }
        AccountModel.transport = server
        AccountModel.google = { GoogleId(server.idToken("lifter@example.com", GoogleSignIn.sha256("raw")), "raw") }
        AccountModel.forget = { forgot++ }
    }

    @After fun reset() {
        // The next test class may share this sandbox: leave no model behind for it.
        AppModel::class.java.getDeclaredField("instance").run {
            isAccessible = true
            set(null, null)
        }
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
        runBlocking { account.signIn(activity) }
        settle()
    }

    private fun weighIn() = model.dispatch { listOf(BodyWeightLogged(UUID.randomUUID().toString(), "2026-11-30T07:00:00-08:00", 181.0)) }
    private fun lines() = model.store.bytes().decodeToString().lines().filter { it.isNotBlank() }
    private fun backedUp() = server.log("u1").values.toList()
    private fun posts() = server.requests.count { it == "POST rest/v1/log_lines" }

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
        assertTrue(server.requests.isEmpty())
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
        assertTrue(server.requests.isEmpty())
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

    @Test fun keepingThisPhonesLogReplacesTheBackup() {
        open()
        server.log("u1")[1] = """{"v":2,"seq":1,"other":"phone"}"""
        signIn()
        assertEquals(BackupState.Diverged, account.ui.backup)
        account.keepPhone()
        settle()
        assertEquals(BackupState.Idle, account.ui.backup)
        assertEquals(lines(), backedUp())
    }

    @Test fun deletingTheBackupStopsBackingUpUntilBackUpNow() {
        open()
        signIn()
        account.deleteBackup()
        settle()
        assertTrue(backedUp().isEmpty())
        assertEquals(BackupState.Off, account.ui.backup)
        assertNull(account.ui.lastBackup)
        weighIn()
        model.refresh()
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMinutes(1))
        Thread.sleep(50)
        assertTrue(backedUp().isEmpty())
        account.backUp()
        settle()
        assertEquals(lines(), backedUp())
    }

    @Test fun deletingWithNoNetworkDeletesNothingAndSaysSo() {
        open()
        signIn()
        server.offline = true
        account.deleteBackup()
        settle()
        assertEquals("No connection, so nothing was deleted.", account.ui.notice)
        assertEquals(lines(), backedUp())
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
        assertEquals("Sign-in failed: Nonces mismatch", account.ui.notice)
        server.offline = true
        AccountModel.google = { GoogleId(server.idToken("lifter@example.com", GoogleSignIn.sha256("raw")), "raw") }
        signIn()
        assertEquals("No connection, so you are not signed in.", account.ui.notice)
    }
}
