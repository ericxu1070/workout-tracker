package dev.gzclp.tracker.ui

import android.graphics.Bitmap
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.hapticfeedback.HapticFeedback
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.log.SetKey
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.Row
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.onFirst
import androidx.compose.foundation.background
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.assertHasClickAction
import androidx.compose.ui.test.hasAnyChild
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import dev.gzclp.tracker.log.weighIns
import dev.gzclp.tracker.log.shouldSuggest
import dev.gzclp.tracker.log.strengthSuggestion
import dev.gzclp.tracker.log.weighInScale
import org.junit.Assert.assertFalse
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.isSelected
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import dev.gzclp.tracker.engine.Lift
import dev.gzclp.tracker.engine.Programs
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.OffsetDateTime

/** The workout screens and sheets fixed after the design audit (issue 142), checked as a user sees them. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class WorkoutAuditTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private val now = OffsetDateTime.parse("2026-11-27T18:48:00-08:00")
    private val p = Palettes.dark

    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }

    /** GZCLP set up, every exercise of the first day given a starting weight. */
    private fun started(): AppState {
        var s = AppState().then { Commands.setup(mapOf(Lift.SQUAT to 225, Lift.BENCH to 165, Lift.DEADLIFT to 275, Lift.OHP to 105), Programs.GZCLP) }
        while (true) {
            val missing = Commands.missingWeight(s) ?: return s
            s = s.then { Commands.startingWeight(it, missing, 50) }
        }
    }

    private fun clickLabel(label: String) = SemanticsMatcher("click label $label") { it.config.getOrNull(SemanticsActions.OnClick)?.label == label }
    private fun widthDp(label: String) = rule.onNode(clickLabel(label)).fetchSemanticsNode().boundsInRoot.width / rule.density.density
    /** Drawn straight from the view, as [StepPillTest] reads it. */
    private fun frame(): Bitmap {
        rule.waitForIdle()
        val v = rule.activity.window.decorView
        return Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888).also { rule.runOnUiThread { v.draw(android.graphics.Canvas(it)) } }
    }
    private fun px(dp: Float) = (dp * rule.density.density).toInt()

    @After fun reset() {
        OpenSessionManager.reset()
        RuntimeEnvironment.setFontScale(1f)
    }

    @Test fun anOpenSessionShowsTheRestTimerAndSkipsIt() {
        val state = started().then { Commands.startOpen(it, now) }
        OpenSessionManager.start(fromToday = true, state) {}
        var rest by mutableStateOf<RestUi?>(RestUi(60, 90, "Rest after squat set 1"))
        rule.setContent { GzTheme(p) { WorkoutScreen(state, now, rest, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, onSkipRest = { rest = null }, onEnd = {}) } }
        rule.onNodeWithText("Rest after squat set 1").assertExists()
        rule.onAllNodesWithText("Finish workout").assertCountEquals(0)
        rule.onNodeWithText("Skip rest").performClick()
        rule.onNodeWithText("Finish workout").assertExists()
    }

    private fun workout() {
        val state = started().then { Commands.start(it, now) }
        rule.setContent { GzTheme(p) { WorkoutScreen(state, now.plusMinutes(5), null, { _, _, _, _, _, _ -> }, { _, _ -> }, {}, {}, {}, {}, warmups = false) } }
    }

    @Test fun aWidePhoneShowsTheRpeFieldInTheRow() {
        workout()
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(1)
        rule.onAllNodesWithContentDescription("Add RPE for Squat").assertCountEquals(0)
        assertEquals(44f, widthDp("Log Squat set 1"), 0.5f)
    }

    /** At 320dp the row was 40dp short and squeezed the check; RPE now waits behind Add RPE and the check keeps its size. */
    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun aSmallPhoneKeepsTheCheckWholeAndTucksRpe() {
        workout()
        assertEquals(44f, widthDp("Log Squat set 1"), 0.5f)
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(0)
        rule.onNodeWithContentDescription("Add RPE for Squat").performClick()
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(1)
        assertEquals(44f, widthDp("Log Squat set 1"), 0.5f)
        rule.onNodeWithContentDescription("Hide RPE for Squat").performClick()
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(0)
    }

    @Test fun largeTextKeepsTheCheckWholeAndTucksRpe() {
        RuntimeEnvironment.setFontScale(2f)
        workout()
        assertEquals(44f, widthDp("Log Squat set 1"), 0.5f)
        rule.onAllNodesWithContentDescription("Squat set 1 RPE").assertCountEquals(0)
        rule.onAllNodesWithContentDescription("Add RPE for Squat").assertCountEquals(1)
    }

    /** The current set's highlight stops 8dp short of the screen's edge, not 4dp. */
    @Test fun theCurrentSetsHighlightStopsShortOfTheEdge() {
        workout()
        rule.waitForIdle()
        val y = rule.onNode(isSelected()).fetchSemanticsNode().boundsInRoot.center.y.toInt()
        val img = frame()
        assertEquals("pill under 8dp from the edge", p.bg.toArgb(), img.getPixel(px(6f), y))
        assertNotEquals("no pill at 10dp", p.bg.toArgb(), img.getPixel(px(10f), y))
    }

    /** The brightest red channel inside [r] of [img]: a name drawn in fg reads near 245 in Dark, one in fg2 near 161. */
    private fun brightest(img: Bitmap, r: Rect): Int {
        var max = 0
        for (x in r.left.toInt() until r.right.toInt()) for (y in r.top.toInt() until r.bottom.toInt()) max = maxOf(max, android.graphics.Color.red(img.getPixel(x, y)))
        return max
    }

    @Test fun topSetsStillToDoReadAsPrimary() {
        var state = started().then { Commands.startTop(it, now) }
        val first = state.sessionExercises().first()
        state = state.then { Commands.logSet(it, first, 1, first.scheme.reps, first.weight!!, now, emptyMap(), sets = first.scheme.sets) }
        val todo = state.sessionExercises()[2]
        rule.setContent { GzTheme(p) { TopSetsScreen(state, { _, _, _, _, _ -> }, {}, {}) } }
        val img = frame()
        val done = brightest(img, rule.onNodeWithText(first.name).fetchSemanticsNode().boundsInRoot)
        val waiting = brightest(img, rule.onNodeWithText(todo.name).fetchSemanticsNode().boundsInRoot)
        assertTrue("${todo.name}, still to do, should read as primary: $waiting", waiting > 220)
        assertTrue("${first.name}, done, should read dim: $done", done < 190)
    }

    /** On a flat sheet a group's rows sit on a fill of their own, not on the sheet's color with hairlines ending at nothing. */
    @Test fun aGroupOnAFlatSheetHasAFill() {
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.NewSplit(), started(), {}, {}, {}) } } } }
        val row = rule.onNodeWithText("Bro split").fetchSemanticsNode().boundsInRoot
        val img = frame()
        val y = row.center.y.toInt()
        assertNotEquals(img.getPixel(px(8f), y), img.getPixel(row.left.toInt() + px(8f), y))
    }

    /** A disabled pill on a flat sheet keeps a visible fill, so Add day reads as a button waiting for a name. */
    @Test fun aDisabledPillOnAFlatSheetHasAFill() {
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.SplitName("x", null, "", add = true), started(), {}, {}, {}) } } } }
        val pill = rule.onAllNodesWithText("Add day").fetchSemanticsNodes().maxBy { it.boundsInRoot.top }.boundsInRoot
        val img = frame()
        val y = pill.center.y.toInt()
        assertNotEquals(img.getPixel(px(8f), y), img.getPixel(pill.left.toInt() + px(12f), y))
    }

    private fun textLayout(n: SemanticsNode): TextLayoutResult =
        mutableListOf<TextLayoutResult>().also { n.config[SemanticsActions.GetTextLayoutResult].action!!.invoke(it) }.first()
    private fun textLayout(n: SemanticsNodeInteraction) = textLayout(n.fetchSemanticsNode())
    private fun text(t: String) = rule.onAllNodesWithText(t, useUnmergedTree = true).onFirst()

    private fun field(label: String) = rule.onNodeWithContentDescription(label, useUnmergedTree = true).fetchSemanticsNode()
    /** Whether a field's number fits inside it, none of it scrolled out of sight. */
    private fun fits(n: SemanticsNode) = textLayout(n).let { it.getLineRight(0) - it.getLineLeft(0) <= n.boundsInRoot.width }

    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun largeTextShowsAFourDigitWeightWhole() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(p) { Column(Modifier.padding(horizontal = Space.lg)) { SetRow(1, false, 5, 1225, null, true, "Deadlift", null, null, { _, _, _, _ -> }, {}, rpeTucked = true) } } }
        assertTrue("1225 is cut off", fits(field("Deadlift set 1 weight")))
        assertEquals(44f, widthDp("Log Deadlift set 1"), 0.5f)
    }

    /** At 200% on a 320dp phone every header label stays whole on one line: no "Se t" or "Rep s", no "A…". */
    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun largeTextKeepsTheSetHeadersOnOneLine() {
        RuntimeEnvironment.setFontScale(2f)
        workout()
        for (h in listOf("Set", "lb", "Reps", "Add RPE")) textLayout(text(h)).let {
            assertEquals("$h lines", 1, it.lineCount)
            assertFalse("$h cut short", it.isLineEllipsized(0))
        }
    }

    /** At 200% on a 320dp phone the opened RPE line keeps its label whole beside the field. */
    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun largeTextKeepsTheRpeLabelWhole() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(p) { Column(Modifier.padding(horizontal = Space.lg)) { SetRow(1, false, 5, 225, null, true, "Squat", null, null, { _, _, _, _ -> }, {}, rpeTucked = true, rpeShown = true) } } }
        textLayout(text("RPE")).let { assertFalse("RPE cut short", it.isLineEllipsized(0)) }
        rule.onNodeWithContentDescription("Squat set 1 RPE").assertExists()
    }

    /** Off a sheet a disabled pill keeps the card fill an enabled one has; only a flat sheet gives it a fill of its own. */
    @Test fun aDisabledPillOffASheetKeepsItsFill() {
        rule.setContent { GzTheme(p) { Row { PillButton("On", {}); PillButton("Off", {}, enabled = false) } } }
        val on = rule.onNodeWithText("On").fetchSemanticsNode().boundsInRoot
        val off = rule.onNodeWithText("Off").fetchSemanticsNode().boundsInRoot
        val img = frame()
        assertEquals(img.getPixel(on.left.toInt() + px(8f), on.center.y.toInt()), img.getPixel(off.left.toInt() + px(8f), off.center.y.toInt()))
    }

    /** At 200% on a 320dp phone a top set's name takes a line above its fields, and the weight shows whole. */
    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun largeTextPutsATopSetsNameAboveItsFields() {
        RuntimeEnvironment.setFontScale(2f)
        val state = started().then { Commands.startTop(it, now) }
        val ex = state.sessionExercises().first()
        rule.setContent { GzTheme(p) { TopSetsScreen(state, { _, _, _, _, _ -> }, {}, {}) } }
        val weight = field("${ex.name} top set weight")
        assertTrue("name beside its fields", text(ex.name).fetchSemanticsNode().boundsInRoot.bottom <= weight.boundsInRoot.top)
        assertTrue("weight cut off", fits(weight))
    }

    /** At 200% on a 320dp phone a segmented control's labels shrink to fit rather than read "Stretc…". */
    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun largeTextFitsSegmentedLabels() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(p) { Column(Modifier.padding(horizontal = Space.lg)) { Segmented(listOf("Lifting", "Cardio", "Stretching"), 0, {}) } } }
        for (label in listOf("Cardio", "Stretching")) textLayout(text(label)).let { assertFalse(label, it.isLineEllipsized(0)) }
        assertEquals("one size for every label", 1, listOf("Lifting", "Cardio", "Stretching").map { textLayout(text(it)).let { l -> Math.round(l.getLineBottom(0) - l.getLineTop(0)) } }.distinct().size)
    }

    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun largeTextStacksTheBottomBarsPills() {
        RuntimeEnvironment.setFontScale(2f)
        rule.setContent { GzTheme(p) { SetupScreen({ _, _ -> }, {}, null) } }
        for (label in listOf("Restore log", "Start program")) textLayout(text(label)).let { assertFalse(label, it.isLineEllipsized(it.lineCount - 1)) }
        assertTrue("side by side", text("Restore log").fetchSemanticsNode().boundsInRoot.bottom <= text("Start program").fetchSemanticsNode().boundsInRoot.top)
    }

    /** The font size a text is drawn at, in dp. */
    /** The dp a laid-out text draws at, through its density's own font scaling (non-linear above 103%). */
    private fun drawnDp(l: TextLayoutResult) = with(l.layoutInput.density) { l.layoutInput.style.fontSize.toDp().value }

    /** Where a text's first baseline sits in the root, in px. */
    private fun baseline(t: SemanticsNodeInteraction) = t.fetchSemanticsNode().boundsInRoot.top + textLayout(t).firstBaseline

    private fun stepperAt(scale: Float) {
        RuntimeEnvironment.setFontScale(scale)
        rule.setContent { GzTheme(p) { Column { Stepper("225", {}, {}, unit = "lb") } } }
        assertEquals("number at $scale", 64f, drawnDp(textLayout(text("225"))), 1f)
        assertEquals("unit on the number's baseline at $scale", baseline(text("225")), baseline(text(" lb")), px(1f).toFloat())
    }

    @Test fun bigNumbersKeepTheirSizeAtLargeText() = stepperAt(2f)

    @Test fun bigNumbersKeepTheirSizeAt130() = stepperAt(1.3f)

    /** At 200% on a 320dp phone the rest clock grows with the text and its label goes under it, cut at no word. */
    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun largeTextPutsTheRestLabelUnderItsClock() {
        RuntimeEnvironment.setFontScale(2f)
        val state = started()
        val label = restLabel(state.exercises(state.nextDay).maxBy { it.name.length }, 1)
        rule.setContent { GzTheme(p) { Column(Modifier.padding(horizontal = Space.lg)) { RestBar(RestUi(67, 90, label), {}) } } }
        assertTrue("clock shrank", drawnDp(textLayout(text(Fmt.clock(67)))) > 22f)
        assertTrue("label beside its clock", text(label).fetchSemanticsNode().boundsInRoot.top >= text(Fmt.clock(67)).fetchSemanticsNode().boundsInRoot.bottom)
        textLayout(text(label)).let { assertFalse("label cut short", it.isLineEllipsized(it.lineCount - 1)) }
    }

    @Test fun theWeighInNumberKeepsItsSizeAtLargeText() {
        RuntimeEnvironment.setFontScale(2f)
        val idle = Demo.state.copy(active = null)
        val last = idle.weighIns().last()
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.BodyWeight(null, weighInScale(last, Demo.today), Demo.now, Demo.today), idle, {}, {}, {}) } } } }
        assertEquals(64f, drawnDp(textLayout(field("Weight in pounds"))), 1f)
        assertEquals("lb on the number's baseline", field("Weight in pounds").let { it.boundsInRoot.top + textLayout(it).firstBaseline }, baseline(text(" lb")), px(1f).toFloat())
    }


    /** The suggestion keeps its width at 200% on a 320dp phone, its pill under it, and a weight lines up with its name. */
    @Test @Config(qualifiers = "w320dp-h891dp-420dpi") fun largeTextGivesTheSuggestionItsWidth() {
        RuntimeEnvironment.setFontScale(2f)
        val idle = Demo.state.copy(active = null)
        rule.setContent { GzTheme(p) { HomeScreen(idle, {}, {}) } }
        val l = textLayout(text("Recent sets were easy."))
        assertTrue("${l.lineCount} lines", l.lineCount <= 4)
        val ex = idle.exercises(idle.nextDay).first()
        val name = text(ex.name).fetchSemanticsNode().boundsInRoot.top
        val weight = text(Fmt.lb(ex.weight!!)).fetchSemanticsNode().boundsInRoot.top
        assertEquals("weight beside its name", name, weight, px(2f).toFloat())
    }

    /** The suggestion's pill ends where the exercise's weight does, not short of it inside the name column (issue 181). */
    @Test fun suggestionPillMeetsTheValueColumn() {
        val idle = Demo.state.copy(active = null)
        rule.setContent { GzTheme(p) { HomeScreen(idle, {}, {}) } }
        val pill = rule.onNode(hasClickAction() and hasAnyChild(hasText("Use ", substring = true)), useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.right
        val ex = idle.exercises(idle.nextDay).first { e -> idle.strengthSuggestion(e)?.let { idle.shouldSuggest(e, it) } == true }
        val weight = text(Fmt.lb(ex.weight!!)).fetchSemanticsNode().boundsInRoot.right
        assertEquals("pill's trailing edge at the weight's", weight, pill, px(1f).toFloat())
    }

    @Test fun setupSaysWhyStartIsOff() {
        val values = mapOf(Lift.SQUAT to "245", Lift.BENCH to "175", Lift.DEADLIFT to "295")
        rule.setContent { GzTheme(p) { SetupScreen({ _, _ -> }, {}, null, values) } }
        rule.onNodeWithText("Enter all four 5RMs to start.").assertExists()
        rule.onNodeWithContentDescription("${Lift.OHP.label} 5-rep max").performTextInput("115")
        rule.onAllNodesWithText("Enter all four 5RMs to start.").assertCountEquals(0)
    }

    @Test fun stepperButtonsNameWhatTheyChange() {
        val state = started()
        val ex = state.exercises(state.nextDay).first()
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.Weight(ex, 225), state, {}, {}, {}) } } } }
        rule.onNodeWithContentDescription("Decrease ${ex.name.lowercase()} weight").assertExists()
        rule.onNodeWithContentDescription("Increase ${ex.name.lowercase()} weight").assertExists()
    }

    /** Remove and Remove set leave a card once it has a logged set, so nothing logged drops off the screen while staying in the log. */
    @Test fun anOpenSessionOffersNoRemoveForLoggedSets() {
        val idle = started()
        val open = idle.then { Commands.startOpen(it, now) }
        OpenSessionManager.start(fromToday = true, idle) {}
        val card = OpenSessionManager.exercises.first()
        assertTrue("a card with more than one set", card.setsCount > 1)
        var state by mutableStateOf(open)
        rule.setContent { GzTheme(p) { OpenSessionScreen(state, now, { _, _, _, _, _, _ -> }, { _, _ -> }, {}) } }
        val removes = rule.onAllNodesWithText("Remove").fetchSemanticsNodes().size
        val removeSets = rule.onAllNodesWithText("- Remove set").fetchSemanticsNodes().size
        val ex = card.exercise
        state = open.then { Commands.logSet(it, ex, card.setsCount, ex.scheme.reps, ex.weight ?: 100, now, emptyMap()) }
        rule.waitForIdle()
        rule.onAllNodesWithText("Remove").assertCountEquals(removes - 1)
        rule.onAllNodesWithText("- Remove set").assertCountEquals(removeSets - 1)
    }

    @Test fun theSwapSheetOffersTheMatchAndNamesTheCreate() {
        val state = started().then { Commands.start(it, now) }
        val ex = state.sessionExercises().last()
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.Swap(ex, "fly"), state, {}, {}, {}) } } } }
        rule.onNodeWithText("Cable fly").assertHasClickAction()
        rule.onNodeWithText("Create \u201cfly\u201d").assertExists()
        rule.onAllNodesWithText("Swap for fly").assertCountEquals(0)
    }

    /** Pulled halfway down, a sheet lets the screen behind it show through: the scrim follows the sheet, not a fade of its own. */
    @Test fun pullingASheetDownLightensTheScrim() {
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize().background(p.fg)) { Sheet(true, {}) { SheetContent(SheetState.SplitName("x", null, "", add = true), started(), {}, {}, {}) } } } }
        val open = android.graphics.Color.red(frame().getPixel(px(20f), px(40f)))
        text("Add day").performTouchInput { down(center); moveBy(Offset(0f, 150f)); moveBy(Offset(0f, 150f)) }
        val pulled = android.graphics.Color.red(frame().getPixel(px(20f), px(40f)))
        assertTrue("scrim at $open, pulled $pulled", pulled > open + 10)
    }

    /** At 100% text on a 360dp phone every top set's name sits beside its fields, as it always has. */
    @Test @Config(qualifiers = "w360dp-h891dp-420dpi") fun topSetsNamesSitBesideTheirFieldsAt360() {
        val state = started().then { Commands.startTop(it, now) }
        rule.setContent { GzTheme(p) { TopSetsScreen(state, { _, _, _, _, _ -> }, {}, {}) } }
        for (ex in state.sessionExercises()) {
            val name = text(ex.name).fetchSemanticsNode().boundsInRoot
            val weight = field("${ex.name} top set weight").boundsInRoot
            assertTrue("${ex.name} above its fields", name.bottom > weight.top && name.top < weight.bottom)
        }
    }

    /** With matches listed, the swap sheet's Create pill still has a fill on a flat sheet, so it reads as a button. */
    @Test fun theSwapSheetsCreatePillReadsAsAButton() {
        val live = started().then { Commands.start(it, now) }
        val ex = live.sessionExercises().last()
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.Swap(ex, "fly"), live, {}, {}, {}) } } } }
        val pill = rule.onNodeWithText("Create \u201cfly\u201d").fetchSemanticsNode().boundsInRoot
        val img = frame()
        val y = pill.center.y.toInt()
        assertNotEquals(img.getPixel(pill.left.toInt() - px(4f), y), img.getPixel(pill.left.toInt() + px(12f), y))
    }

    @Test fun theDurationSheetIsTitledDuration() {
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.SessionTime("s", now, 22 * 60L), started(), {}, {}, {}) } } } }
        rule.onNodeWithText("Duration").assertExists()
        rule.onNodeWithText(Fmt.minutes(22 * 60L)).assertExists()
    }

    /** The slider's tick says what it marks: the last weigh-in when logging, the weigh-in's own weight when editing. */
    @Test fun theWeighInSlidersTickIsLabeled() {
        val idle = Demo.state.copy(active = null)
        val last = idle.weighIns().last()
        var sheet by mutableStateOf<SheetState>(SheetState.BodyWeight(null, weighInScale(last, Demo.today), Demo.now, Demo.today))
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(sheet, idle, {}, {}, {}) } } } }
        rule.onNodeWithText("Last ${Fmt.tenths(last.lb)}").assertExists()
        sheet = SheetState.BodyWeight(last.id, weighInScale(last, last.at.toLocalDate()), last.at, Demo.today)
        rule.onNodeWithText("Was ${Fmt.tenths(last.lb)}").assertExists()
    }

    /** A group's hairline ends 16dp short of the card's right edge, with the rows' trailing values. */
    @Test fun aGroupsHairlineEndsWithItsRows() {
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize().padding(Space.lg)) { Group { GroupRow(true) { Txt("One", Type.body) }; GroupRow(false) { Txt("Two", Type.body) } } } } }
        val one = rule.onNodeWithText("One").fetchSemanticsNode().boundsInRoot
        val two = rule.onNodeWithText("Two").fetchSemanticsNode().boundsInRoot
        val img = frame()
        val x = px(40f)
        val fill = img.getPixel(x, one.bottom.toInt() + 2)
        val y = (one.bottom.toInt() + 2 until two.top.toInt()).first { img.getPixel(x, it) != fill }
        assertEquals("hairline within 8dp of the card's edge", fill, img.getPixel(img.width - px(Space.lg.value + 8f), y))
    }

    @Test fun aGroupHeaderCanSitFlushLeft() {
        rule.setContent { GzTheme(p) { Column { GroupHeader("Muscles worked", inset = 0.dp) } } }
        assertEquals(0f, rule.onNodeWithText("Muscles worked").fetchSemanticsNode().boundsInRoot.left, 0.5f)
    }

    /** Changing a logged set's weight confirms with a tap when the field lets go; leaving it as it was stays quiet. */
    @Test fun editingALoggedSetConfirmsWithAHaptic() {
        val state = started().then { Commands.start(it, now) }
        val ex = state.sessionExercises().first()
        val logged = state.then { Commands.logSet(it, ex, 1, ex.scheme.reps, ex.weight!!, now, emptyMap()) }.active!!.sets[SetKey(ex.id, ex.tier, 1)]!!.event
        val felt = mutableListOf<HapticFeedbackType>()
        val haptics = object : HapticFeedback { override fun performHapticFeedback(hapticFeedbackType: HapticFeedbackType) { felt += hapticFeedbackType } }
        rule.setContent {
            GzTheme(p) { CompositionLocalProvider(LocalHapticFeedback provides haptics) { SetRow(1, false, ex.scheme.reps, ex.weight, logged, false, ex.name, null, null, { _, _, _, _ -> }, {}) } }
        }
        val weight = rule.onNodeWithContentDescription("${ex.name} set 1 weight")
        val reps = rule.onNodeWithContentDescription("${ex.name} set 1 reps")
        weight.performClick()
        reps.performClick()
        assertEquals("unchanged", emptyList<HapticFeedbackType>(), felt)
        weight.performTextReplacement("${ex.weight!! + 5}")
        reps.performClick()
        assertEquals(listOf(HapticFeedbackType.Confirm), felt)
    }

    /** The wave sheet's sets row steps as its weeks' rows do, with 44dp buttons, not the 64dp stepper. */
    @Test fun theWaveSheetStepsSetsLikeItsWeeks() {
        val state = started()
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { SheetContent(SheetState.SplitWave("x", null, null, "Wave", dev.gzclp.tracker.engine.Wave(3, listOf(10, 8, 6))), state, {}, {}, {}) } } } }
        assertEquals(44f, rule.onNodeWithContentDescription("More sets").fetchSemanticsNode().boundsInRoot.width / rule.density.density, 0.5f)
        assertEquals(44f, rule.onNodeWithContentDescription("More week 1 reps").fetchSemanticsNode().boundsInRoot.width / rule.density.density, 0.5f)
    }

    /** A segmented control's resting thumb reads at 3:1 against its track, in Dark, Light and Liquid Glass. */
    @Test fun aSegmentedThumbReadsAgainstItsTrack() {
        var look by mutableStateOf(Palettes.dark)
        rule.setContent { GzTheme(look) { Box(Modifier.fillMaxSize().background(look.bg).padding(Space.lg)) { Segmented(listOf("Lifting", "Cardio", "Stretching"), 0, {}) } } }
        for (pal in listOf(Palettes.dark, Palettes.light, Palettes.glass)) {
            look = pal
            val segs = rule.onAllNodes(androidx.compose.ui.test.hasClickAction()).fetchSemanticsNodes().map { it.boundsInRoot }.sortedBy { it.left }
            val (thumb, next) = segs[0] to segs[1]
            val img = frame()
            val y = thumb.center.y.toInt()
            val track = androidx.compose.ui.graphics.Color(img.getPixel(next.left.toInt() + px(4f), y))
            val best = (thumb.left.toInt() - px(2f)..thumb.left.toInt() + px(3f)).maxOf { contrast(androidx.compose.ui.graphics.Color(img.getPixel(it, y)), track) }
            assertTrue("${pal.id}: thumb edge at $best:1 against its track", best >= 3f)
        }
    }

    /** The Activities search is the library's field: once something is typed it offers to clear it. */
    @Test fun theActivitiesSearchIsTheLibrarysField() {
        rule.setContent { GzTheme(p) { ActivitiesScreen(AppState(), {}, {}) } }
        rule.onNodeWithContentDescription("Search").performTextInput("run")
        rule.onNodeWithContentDescription("Clear search").assertExists()
    }

    /** The cardio sheet's duration stepper names what it changes. */
    @Test fun theCardioDurationStepperNamesItsSubject() {
        val run = dev.gzclp.tracker.log.CardioRun("c1", "running", "Running", OffsetDateTime.parse("2026-11-27T07:00:00-08:00"))
        rule.setContent { GzTheme(p) { Box(Modifier.fillMaxSize()) { Sheet(true, {}) { CardioStopSheet(SheetState.CardioStop(run, 1800), AppState(), {}, {}, {}, {}, {}) } } } }
        rule.onNodeWithContentDescription("Decrease duration").assertExists()
        rule.onNodeWithContentDescription("Increase duration").assertExists()
    }

    /** On an exercise's page the headers over plain text and charts start where that text starts, not 16dp in. */
    @Test fun exercisePageHeadersSitFlushWithTheirText() {
        rule.setContent { GzTheme(p) { ExerciseScreen(AppState(), "squat", {}, {}) } }
        val text = rule.onNodeWithText(dev.gzclp.tracker.engine.Descriptions.of("squat")!!).fetchSemanticsNode().boundsInRoot.left
        for (h in listOf("How to do it", "Muscles worked")) assertEquals(h, text, rule.onNodeWithText(h).fetchSemanticsNode().boundsInRoot.left, 0.5f)
    }
}
