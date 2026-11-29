package dev.gzclp.tracker.ui

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Every tab's label fits whole inside its tab at 150% text size, on a narrow phone, in both bar looks. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w360dp-h780dp-420dpi")
class TabLabelScaleTest {
    @get:Rule val rule = createComposeRule()

    private fun fits(p: Palette) {
        RuntimeEnvironment.setFontScale(1.5f)
        rule.setContent { GzTheme(p) { TabBar(Tab.Workout) {} } }
        for (t in Tab.entries) {
            val cell = rule.onNode(hasText(t.label) and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)).fetchSemanticsNode().boundsInRoot
            // The label is drawn twice, under the pill and on it; both must fit.
            for (label in rule.onAllNodes(hasText(t.label) and !SemanticsMatcher.keyIsDefined(SemanticsProperties.Role), useUnmergedTree = true).fetchSemanticsNodes()) {
                val layout = mutableListOf<TextLayoutResult>().also { label.config[SemanticsActions.GetTextLayoutResult].action!!(it) }.single()
                // Laid out narrower than its one line needs, the label is clipped at its end ("Upcomin" on main).
                assertTrue("${t.label} is cut off", layout.size.width >= layout.multiParagraph.maxIntrinsicWidth)
                val b = label.boundsInRoot
                assertTrue("${t.label} ($b) runs past its tab ($cell)", b.left >= cell.left && b.right <= cell.right)
            }
        }
    }

    @Test fun performance() = fits(Palettes.dark)
    @Test fun liquidGlass() = fits(Palettes.glass)
}
