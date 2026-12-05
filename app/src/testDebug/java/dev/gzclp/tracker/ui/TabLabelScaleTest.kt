package dev.gzclp.tracker.ui

import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.text.TextLayoutResult
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * Every tab's label fits whole inside its tab at 150% text size, on a narrow phone, in both bar looks, and all five share one size:
 * the largest that fits, which at 100% text is the label's own.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w360dp-h780dp-420dpi")
class TabLabelScaleTest {
    @get:Rule val rule = createComposeRule()

    /** Each drawn label's font size in px, at [scale] text. */
    private fun fits(p: Palette, scale: Float = 1.5f): List<Float> {
        RuntimeEnvironment.setFontScale(scale)
        rule.setContent { GzTheme(p) { TabBar(Tab.Workout) {} } }
        val sizes = mutableListOf<Float>()
        for (t in Tab.entries) {
            val cell = rule.onNode(hasText(t.label) and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.Tab)).fetchSemanticsNode().boundsInRoot
            // The label is drawn twice, under the pill and on it; both must fit.
            for (label in rule.onAllNodes(hasText(t.label) and !SemanticsMatcher.keyIsDefined(SemanticsProperties.Role), useUnmergedTree = true).fetchSemanticsNodes()) {
                val layout = mutableListOf<TextLayoutResult>().also { label.config[SemanticsActions.GetTextLayoutResult].action!!(it) }.single()
                sizes += with(layout.layoutInput.density) { layout.layoutInput.style.fontSize.toPx() }
                // Laid out narrower than its one line needs, the label is clipped at its end ("Upcomin" on main).
                assertTrue("${t.label} is cut off", layout.size.width >= layout.multiParagraph.maxIntrinsicWidth)
                // The tab is a pill: a label nearer its sides than the inset loses its corners to the rounded ends.
                val b = label.boundsInRoot
                val inset = with(layout.layoutInput.density) { TabLabelInset.toPx() } - 0.5f
                assertTrue("${t.label} ($b) runs into its tab's rounded ends ($cell)", b.left >= cell.left + inset && b.right <= cell.right - inset)
            }
        }
        assertEquals("one size for every label: $sizes", 1, sizes.distinct().size)
        return sizes
    }

    private val px100 get() = 10 * RuntimeEnvironment.getApplication().resources.displayMetrics.density

    @Test fun performance() { assertTrue(fits(Palettes.dark)[0] > px100) }
    @Test fun liquidGlass() { assertTrue(fits(Palettes.glass)[0] > px100) }
    @Test fun atNormalTextTheLabelIsItsOwnSize() { assertEquals(px100, fits(Palettes.glass, 1f)[0], 0.01f) }

    /** On a 320 dp phone no label is cut, "Exercises" the longest, at 100% text at its own size, and at 200%. */
    @Test @Config(qualifiers = "w320dp-h640dp-320dpi") fun at320dpPerformance() { assertEquals(px100, fits(Palettes.dark, 1f)[0], 0.01f) }
    @Test @Config(qualifiers = "w320dp-h640dp-320dpi") fun at320dpLiquidGlass() { assertEquals(px100, fits(Palettes.glass, 1f)[0], 0.01f) }
    @Test @Config(qualifiers = "w320dp-h640dp-320dpi") fun at320dpLargeTextPerformance() { fits(Palettes.dark, 2f) }
    @Test @Config(qualifiers = "w320dp-h640dp-320dpi") fun at320dpLargeTextLiquidGlass() { fits(Palettes.glass, 2f) }
}
