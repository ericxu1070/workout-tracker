package dev.gzclp.tracker.ui

import android.app.Activity
import android.app.Application
import android.os.Looper
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onRoot
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.Prefs
import dev.gzclp.tracker.account.AccountModel
import dev.gzclp.tracker.account.FakeSupabase
import dev.gzclp.tracker.account.GoogleId
import dev.gzclp.tracker.account.GoogleSignIn
import dev.gzclp.tracker.account.Http
import dev.gzclp.tracker.engine.Increments
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.engine.Tier
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * Settings, Account in every state, its four questions, the Settings row, and the setup's Account step, in the Performance look
 * and Liquid Glass, light and dark: `./gradlew recordRoborazziDebug --tests '*AccountShots' -PgzclpShots=build/review/account`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class AccountShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "account").apply { mkdirs() }
    private val looks = listOf(Palettes.light, Palettes.dark, Palettes.light.glassed, Palettes.dark.glassed)
    private var look by mutableStateOf(Palettes.light)
    private val signedIn = AccountUi(signedIn = true, email = "sam.lifter@gmail.com", name = "Sam Lifter", lastBackup = "Mon, Nov 30, 6:56 PM")

    private fun show(content: @Composable () -> Unit) {
        rule.setContent { GzTheme(look) { Box(Modifier.fillMaxSize()) { content() } } }
    }

    private fun each(name: String) {
        for (p in looks) {
            look = p
            rule.waitForIdle()
            rule.onRoot().captureRoboImage(File(out, "${p.id}-$name.png").path)
        }
    }

    @Composable
    private fun Settings(ui: AccountUi, page: SettingsPage? = SettingsPage.Account, started: Boolean = true) = SettingsScreen(
        started, Programs.GZCLP, Increments(), "tokyo", null, Tier.entries.associateWith { it.defaultRestSec },
        SyncUi(null, null, null), true, true, 7 * 60, HealthUi(false, null), Plates(),
        {}, {}, { _, _ -> }, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, page = page, account = ui,
    )

    @Test fun page() {
        val states = listOf(
            "signed-out" to AccountUi(),
            "signing-in" to AccountUi(busy = AccountBusy.SigningIn),
            "signed-in" to signedIn,
            "backing-up" to signedIn.copy(busy = AccountBusy.BackingUp),
            "offline" to signedIn.copy(backup = BackupState.Offline),
            "paused" to signedIn.copy(backup = BackupState.Unavailable),
            "server-full" to signedIn.copy(backup = BackupState.ServerBusy),
            "full" to signedIn.copy(backup = BackupState.Full),
            "expired" to signedIn.copy(backup = BackupState.Expired),
            "diverged" to signedIn.copy(backup = BackupState.Diverged, seq = 1204),
            "stuck" to signedIn.copy(backup = BackupState.Stuck, seq = 318),
            "off" to signedIn.copy(backup = BackupState.Off, lastBackup = null),
            "delete-offline" to signedIn.copy(backup = BackupState.Offline, notice = "No connection, so nothing was deleted."),
            "deleted" to AccountUi(notice = "Your account was deleted. Your log stays on this phone."),
        )
        var ui by mutableStateOf(states.first().second)
        show { Settings(ui) }
        for ((name, s) in states) {
            ui = s
            each("page-$name")
        }
    }

    @Test fun questions() {
        var ask by mutableStateOf(AccountAsk.Restore)
        show {
            Settings(signedIn.copy(backup = BackupState.Diverged, seq = 1204))
            Sheet(true, {}) { AccountSheet(ask, {}, {}) }
        }
        for (a in AccountAsk.entries) {
            ask = a
            each("ask-${a.name.lowercase()}")
        }
    }

    @Test fun settingsRow() {
        var ui by mutableStateOf(AccountUi())
        show { Settings(ui, page = null) }
        each("root-signed-out")
        ui = signedIn
        each("root-signed-in")
        ui = signedIn.copy(backup = BackupState.Diverged)
        each("root-check-backup")
        ui = signedIn.copy(backup = BackupState.Expired)
        each("root-expired")
    }
}

/** The setup's Account step on the app's own model, its states reached the way the app reaches them, against a fake server. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class AccountStepShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "account").apply { mkdirs() }
    private val looks = listOf(Palettes.light, Palettes.dark, Palettes.light.glassed, Palettes.dark.glassed)
    private var look by mutableStateOf(Palettes.light)
    private val server = FakeSupabase()

    @Before fun fake() {
        AppModel::class.java.getDeclaredField("instance").run {
            isAccessible = true
            set(null, null)
        }
        AccountModel.transport = server
        AccountModel.google = { GoogleId(server.idToken("sam.lifter@gmail.com", GoogleSignIn.sha256("raw")), "raw") }
        AccountModel.forget = {}
    }

    @After fun real() {
        // The next test class may share this sandbox: leave no model behind for it.
        AppModel::class.java.getDeclaredField("instance").run {
            isAccessible = true
            set(null, null)
        }
        AccountModel.transport = Http
        AccountModel.google = GoogleSignIn::request
        AccountModel.forget = GoogleSignIn::forget
    }

    private fun step(): AppModel {
        val model = AppModel.get(app)
        val flow = Onboarding(Prefs(app), false).apply { next() }
        rule.setContent {
            GzTheme(look) {
                Box(Modifier.fillMaxSize()) {
                    OnboardingScreen(flow, model, model.store.state.value, {}, {}, { _, _ -> }, {}, {}, {}, {}, {}, {}, {}, {}, onSignIn = {})
                }
            }
        }
        return model
    }

    private fun signIn(model: AppModel) {
        runBlocking { model.account.signIn(Robolectric.buildActivity(Activity::class.java).get()) }
        val until = System.currentTimeMillis() + 5000
        while (model.account.ui.busy != null && System.currentTimeMillis() < until) {
            shadowOf(Looper.getMainLooper()).idle()
            Thread.sleep(5)
        }
    }

    private fun each(name: String) {
        for (p in looks) {
            look = p
            rule.waitForIdle()
            rule.onRoot().captureRoboImage(File(out, "${p.id}-$name.png").path)
        }
    }

    @Test fun signedOut() {
        step()
        each("step-signed-out")
    }

    @Test fun signedIn() {
        val model = step()
        signIn(model)
        each("step-signed-in")
    }

    @Test fun backupFound() {
        val model = step()
        val demo = File(app.cacheDir, "demo.jsonl").also { Demo.build(it) }.readLines().filter { it.isNotBlank() }
        server.users["u1"] = "sam.lifter@gmail.com"
        demo.forEachIndexed { i, l -> server.log("u1")[i + 1L] = l }
        signIn(model)
        each("step-backup-found")
    }

    @Test fun failed() {
        val model = step()
        server.offline = true
        signIn(model)
        each("step-no-connection")
    }
}
