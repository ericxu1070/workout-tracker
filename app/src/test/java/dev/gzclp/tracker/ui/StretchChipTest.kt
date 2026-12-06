package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PixelMap
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs
import kotlin.math.sqrt

/** Stretching's move filter chips (#187, items 8 and 9): small controls' corner radius, and a solid fill with no glass edge in Liquid Glass too. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class StretchChipTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private var view: android.view.View? = null

    private fun pixels(): PixelMap = rule.runOnIdle {
        val v = view!!
        val b = android.graphics.Bitmap.createBitmap(v.width, v.height, android.graphics.Bitmap.Config.ARGB_8888).also { v.draw(android.graphics.Canvas(it)) }
        PixelMap(IntArray(b.width * b.height).also { b.getPixels(it, 0, b.width, 0, 0, b.width, b.height) }, b.width, b.height, 0, b.width)
    }

    private fun near(a: Color, b: Color, tol: Float = 3f / 255) = abs(a.red - b.red) <= tol && abs(a.green - b.green) <= tol && abs(a.blue - b.blue) <= tol

    private fun chips(p: Palette, check: (PixelMap, all: Rect, hips: Rect, dp: Float) -> Unit) {
        rule.setContent { view = LocalView.current; GzTheme(p) { Box(Modifier.fillMaxSize().background(p.bg)) { StretchScreen(null, "after_workout", {}, {}, {}) } } }
        val list = rule.onNode(hasScrollToNodeAction() and SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange))
        list.performScrollToNode(hasText("Moves"))
        val top = rule.onNodeWithText("Moves").fetchSemanticsNode().boundsInRoot.top
        list.performSemanticsAction(SemanticsActions.ScrollBy) { it(0f, top - rule.onRoot().fetchSemanticsNode().size.height / 2f) }
        val all = rule.onNodeWithText("All").fetchSemanticsNode().boundsInRoot
        val hips = rule.onNodeWithText("Hips").fetchSemanticsNode().boundsInRoot
        check(pixels(), all, hips, view!!.resources.displayMetrics.density)
    }

    @Test fun inPerformanceTheChipsCornersAreSmallControlsRadius() = corners(Palettes.darkBlue)

    @Test fun inLiquidGlassTheChipsCornersAreSmallControlsRadius() = corners(Palettes.glass)

    private fun corners(p: Palette) {
        chips(p) { px, all, _, dp ->
            val r = Radius.md.value * dp
            val mid = all.top + all.height / 2
            val fill = px[(all.left + 2 * dp).toInt(), mid.toInt()]
            val page = px[(all.left - 2 * dp).toInt(), mid.toInt()]
            assertTrue("${p.id}: the selected chip stands off the page", !near(fill, page, 20f / 255))
            val d = r * (1 - 1 / sqrt(2f)) + 1.5f * dp
            assertTrue("${p.id}: the corner is filled ${d / dp} dp in", near(px[(all.left + d).toInt(), (all.top + d).toInt()], fill, 12f / 255))
            assertTrue("${p.id}: the very corner is the page", near(px[(all.left + dp).toInt(), (all.top + dp).toInt()], page, 12f / 255))
        }
    }

    @Test fun inLiquidGlassTheChipsHaveNoSheenOrRim() {
        chips(Palettes.glass) { px, all, hips, dp ->
            for ((name, b) in listOf("All" to all, "Hips" to hips)) {
                val x = (b.left + b.width / 2).toInt()
                val flat = px[(b.left + 4 * dp).toInt(), (b.top + b.height / 2).toInt()]
                for (y in listOf(b.top + 1, b.top + 2 * dp)) assertTrue("$name: flat from its top edge down", near(px[x, y.toInt()], flat))
            }
        }
    }
}
