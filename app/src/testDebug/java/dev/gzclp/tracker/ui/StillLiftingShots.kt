package dev.gzclp.tracker.ui

import android.app.Application
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onRoot
import androidx.test.core.app.ApplicationProvider
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.sync.Mirror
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
 * The app opened four hours after the demo workout's last set, from demo data, at 411 dp and at 320 dp with 200% text
 * (`./gradlew recordRoborazziDebug --tests '*StillLiftingShots' -PgzclpShots=dir`).
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class StillLiftingShots {
    @get:Rule(order = 0) val seed = object : ExternalResource() {
        override fun before() {
            assumeRecording()
            AppModel.reset()
            Demo.build(File(ApplicationProvider.getApplicationContext<Application>().filesDir, Mirror.NAME))
            AppModel.clock = { Demo.now.plusHours(4) }
        }

        override fun after() = AppModel.reset()
    }
    @get:Rule(order = 1) val rule = createAndroidComposeRule<MainActivity>()

    private fun shot(name: String) {
        rule.waitForIdle()
        rule.onRoot().captureRoboImage(File(System.getProperty("gzclp.shots")!!, "still-lifting-$name.png").path)
    }

    @Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
    @Test fun at411() = shot("411dp")

    @Config(sdk = [35], qualifiers = "w320dp-h693dp-420dpi")
    @Test fun at320AndDoubleText() {
        RuntimeEnvironment.setFontScale(2f)
        rule.activityRule.scenario.recreate()
        shot("320dp-200pct")
    }
}
