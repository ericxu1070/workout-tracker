package dev.gzclp.tracker.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Tier
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Appearance's tint swatches on a narrow phone and a wide one: every one a full touch target. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class SwatchTargetTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    private fun appearance() {
        val idle = Demo.state.copy(active = null)
        rule.setContent {
            GzTheme(Palettes.darkBlue) {
                SettingsScreen(
                    true, idle.programId, idle.increments, Theme(Mode.Dark, Tint.Blue), Tier.entries.associateWith { it.defaultRestSec },
                    SyncUi("GZCLP", null, null), false, true, 7 * 60, HealthUi(true, null), Plates(),
                    {}, {}, { _, _ -> }, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, page = SettingsPage.Appearance,
                )
            }
        }
    }

    private fun bounds() = Tint.entries.map { rule.onNodeWithContentDescription(it.name).fetchSemanticsNode().boundsInRoot }
    private fun density() = rule.density.density

    @Test @Config(qualifiers = "w320dp-h800dp-320dpi")
    fun aNarrowPhoneGivesEverySwatchA48dpTarget() {
        appearance()
        for ((t, b) in Tint.entries.zip(bounds())) {
            assertTrue("${t.name} is ${b.width / density()} dp wide", b.width >= 48.dp.value * density() - 1)
            assertTrue("${t.name} is ${b.height / density()} dp tall", b.height >= 48.dp.value * density() - 1)
        }
    }

    @Test @Config(qualifiers = "w411dp-h891dp-420dpi")
    fun aWidePhoneKeepsThemInOneRow() {
        appearance()
        assertEquals(1, bounds().map { it.top }.distinct().size)
    }
}
