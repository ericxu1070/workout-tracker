package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalInspectionMode
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.Prefs
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.AppState
import org.junit.Rule
import org.junit.Test
import org.junit.rules.ExternalResource
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * Onboarding and Settings of design audit 4 in Performance and Liquid Glass: Appearance's swatches, the setup's first step and its
 * last, at 411 dp and at 320 dp with 200% text (`./gradlew recordRoborazziDebug --tests '*SetupAuditShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class SetupAuditShots {
    private val app = ApplicationProvider.getApplicationContext<Application>()
    @get:Rule val model = object : ExternalResource() {
        override fun before() = AppModel.reset()
        override fun after() = AppModel.reset()
    }
    private val looks = listOf("performance" to Palettes.darkBlue, "glass" to Palettes.darkBlue.glassed)
    private val sizes = listOf(Triple("411-100", "w411dp-h891dp-420dpi", 1f), Triple("320-200", "w320dp-h1000dp-320dpi", 2f))
    private fun out(): File = File(System.getProperty("gzclp.shots"), "setup")

    private fun each(name: String, content: @Composable (Palette) -> Unit) {
        for ((size, qualifiers, scale) in sizes) {
            RuntimeEnvironment.setQualifiers(qualifiers)
            RuntimeEnvironment.setFontScale(scale)
            for ((look, p) in looks) captureRoboImage(File(out(), "$name-$size-$look.png").path) {
                CompositionLocalProvider(LocalInspectionMode provides true) { GzTheme(p) { Box(Modifier.fillMaxSize()) { content(p) } } }
            }
        }
    }

    @Test fun appearance() = each("appearance") { p ->
        val idle = Demo.state.copy(active = null)
        SettingsScreen(
            true, idle.programId, idle.increments, Theme(Mode.Dark, Tint.Blue), Tier.entries.associateWith { it.defaultRestSec },
            SyncUi("GZCLP", "Mon, Nov 30, 7:42 AM", null), false, true, 7 * 60, HealthUi(true, null), Plates(),
            {}, {}, { _, _ -> }, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, loaded = p.glass, page = SettingsPage.Appearance,
        )
    }

    private fun step(name: String, step: OnboardingStep) = each("onboarding-$name") {
        Prefs(app).onboarding = step.name
        OnboardingScreen(Onboarding(Prefs(app), hasLog = false), AppModel.get(app), AppState(), {}, {}, { _, _ -> }, {}, {}, {}, {}, {}, {}, {}, {}, Demo.today)
    }

    @Test fun firstStep() = step("first", OnboardingStep.entries.first())
    @Test fun lastStep() = step("last", OnboardingStep.entries.last())
}
