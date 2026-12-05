package dev.gzclp.tracker.ui

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Tier
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Appearance's Light, Dark and System on a narrow phone at 200% text: every label, plain and on the thumb, keeps at least [Space.sm] from its segment's edges, clear of the thumb's round ends (it aims for [Space.md], as far as its 100% size lets it shrink). */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w320dp-h800dp-320dpi")
class SegmentedInsetTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()

    private fun check(p: Palette) {
        RuntimeEnvironment.setFontScale(2f)
        val idle = Demo.state.copy(active = null)
        rule.setContent {
            GzTheme(p) {
                SettingsScreen(
                    true, idle.programId, idle.increments, Theme(Mode.Dark, Tint.Blue), Tier.entries.associateWith { it.defaultRestSec },
                    SyncUi("GZCLP", null, null), false, true, 7 * 60, HealthUi(true, null), Plates(),
                    {}, {}, { _, _ -> }, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, loaded = p.glass, page = SettingsPage.Appearance,
                )
            }
        }
        val d = rule.density.density
        for (label in Mode.entries.map { it.name }) {
            val tab = rule.onNode(SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab) and hasAnyDescendant(hasText(label)), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
            for (node in rule.onAllNodes(hasText(label), useUnmergedTree = true).fetchSemanticsNodes()) {
                val text = node.boundsInRoot
                val left = (text.left - tab.left) / d
                val right = (tab.right - text.right) / d
                assertTrue("$label sits $left dp from its segment's left edge and $right dp from its right", left >= Space.sm.value && right >= Space.sm.value)
            }
        }
    }

    @Test fun performance() = check(Palettes.darkBlue)
    @Test fun liquidGlass() = check(Palettes.darkBlue.glassed)
}
