package dev.gzclp.tracker.ui

import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotDisplayed
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Commands
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.Event
import dev.gzclp.tracker.log.exerciseLogs
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The exercise library's search and order, an exercise page's actions, and what a screen reader hears on both. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class LibraryTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val now = Demo.now
    private fun AppState.then(build: (AppState) -> List<Event>): AppState = build(this).fold(this) { s, e -> s.apply(Entry(s.lastSeq + 1, now, e)) }
    private val idle = Demo.state.copy(active = null)

    @Test fun searchForgivesCaseSpacingHyphensAndAPlural() {
        for (q in listOf("pull up", "Pull-up", "PULLUP", "  pull  up ", "pull ups", "pull_up")) assertTrue(q, matches(q, "Pull-up", "pull_up"))
        assertTrue(matches("squats", "Squat", "squat"))
        assertTrue(matches("rdl", "Romanian deadlift", "romanian_deadlift").not())
        assertTrue(matches("row", "Barbell row", "barbell_row"))
        assertFalse(matches("zercher", "Squat", "squat"))
        // A three-letter query keeps its "s": "abs" is not "ab".
        assertFalse(matches("abs", "Lat pulldown", "lat_pulldown"))
    }

    @Test fun punctuationAloneFindsNothing() {
        assertFalse(matches("-", "Squat", "squat"))
        assertFalse(matches(" _ ", "Pull-up", "pull_up"))
    }

    @Test fun searchIgnoresAccents() {
        assertTrue(matches("developpe", "Développé", "x"))
        assertTrue(matches("Développé", "Developpe couche", "x"))
    }

    private fun library(query: () -> String, onQuery: (String) -> Unit = {}, onOpen: (String) -> Unit = {}, list: LazyListState? = null) = rule.setContent {
        GzTheme(Palettes.light) {
            if (list == null) ExercisesScreen(idle, onOpen, {}, {}, today = Demo.today, query = query(), onQuery = onQuery)
            else ExercisesScreen(idle, onOpen, {}, {}, today = Demo.today, list = list, query = query(), onQuery = onQuery)
        }
    }

    @Test fun typingNarrowsTheListAsHeTypes() {
        var query by mutableStateOf("")
        library({ query }, { query = it })
        rule.onNodeWithContentDescription("Search exercises").performTextInput("pull")
        assertEquals("pull", query)
        rule.onNodeWithText("Pull-up").assertExists()
        rule.onNodeWithText("Bench press").assertDoesNotExist()
        // The body map steps aside while he searches.
        rule.onNodeWithText("Body weight").assertDoesNotExist()
        rule.onNodeWithContentDescription("Clear search").performClick()
        assertEquals("", query)
        rule.onNodeWithText("Body weight").assertExists()
    }

    /** Logged and not: his lat pulldown and the cable fly he never did. */
    @Test fun theFiltersNarrowBothListsAndOneTapClearsThem() {
        var filter by mutableStateOf(LibraryFilter())
        rule.setContent { GzTheme(Palettes.light) { ExercisesScreen(idle, {}, {}, {}, today = Demo.today, filter = filter, onFilter = { filter = it }) } }
        rule.onNodeWithContentDescription("Equipment: All equipment").performClick()
        rule.onNodeWithText("Cable").performClick()
        assertEquals(LibraryFilter(equipment = dev.gzclp.tracker.engine.Equipment.Cable), filter)
        rule.onNodeWithContentDescription("Equipment: Cable").assertExists()
        rule.onNodeWithText("Lat pulldown").assertExists()
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Cable fly"))
        rule.onNodeWithText("Bench press").assertDoesNotExist()
        rule.onNodeWithText("Body weight").assertDoesNotExist()
        rule.onNodeWithContentDescription("Muscle: All muscles").performClick()
        rule.onNodeWithText("Calves").performScrollTo().performClick()
        rule.onNodeWithText("No exercises match these filters").assertExists()
        rule.onNodeWithText("Clear filters").performClick()
        assertEquals(LibraryFilter(), filter)
        rule.onNodeWithText("Body weight").assertExists()
    }

    @Test fun searchAndFiltersCombine() {
        var query by mutableStateOf("press")
        var filter by mutableStateOf(LibraryFilter(equipment = dev.gzclp.tracker.engine.Equipment.Dumbbell))
        rule.setContent { GzTheme(Palettes.light) { ExercisesScreen(idle, {}, {}, {}, today = Demo.today, query = query, onQuery = { query = it }, filter = filter, onFilter = { filter = it }) } }
        rule.onNodeWithText("Incline dumbbell press").assertExists()
        rule.onNodeWithText("Bench press").assertDoesNotExist()
        rule.onNodeWithText("Leg press").assertDoesNotExist()
        rule.onNodeWithContentDescription("Clear filters").performClick()
        rule.onNodeWithText("Bench press").assertExists()
    }

    @Test fun theFiltersSurviveARestore() {
        val restore = StateRestorationTester(rule)
        restore.setContent {
            var filter by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(LibraryFilter()) }
            GzTheme(Palettes.light) { ExercisesScreen(idle, {}, {}, {}, today = Demo.today, filter = filter, onFilter = { filter = it }) }
        }
        rule.onNodeWithContentDescription("Muscle: All muscles").performClick()
        rule.onNodeWithText("Biceps").performScrollTo().performClick()
        restore.emulateSavedInstanceStateRestore()
        rule.onNodeWithContentDescription("Muscle: Biceps").assertExists()
        rule.onNodeWithText("Bench press").assertDoesNotExist()
    }

    @Test fun noMatchSaysSoPlainly() {
        library({ "zercher" })
        rule.onNodeWithText("No exercises match “zercher”").assertExists()
        rule.onNodeWithText("Check the spelling, or try part of the name.").assertExists()
        rule.onNodeWithText("More exercises").assertDoesNotExist()
    }

    @Test fun hisLiftsComeFirstThenTheRestAToZ() {
        val list = LazyListState()
        library({ "" }, list = list)
        val logged = idle.exerciseLogs().map { it.id }
        assertTrue("bench" in logged && "leg_press" !in logged)
        val rest = libraryMoves(idle, logged.toSet()).map { it.name }
        assertEquals(rest.sortedBy { it.lowercase() }, rest)
        // Where each lands in the list: his lifts, the header, then the rest in that order.
        val keys = listOf("log/" + logged.first(), "log/" + logged.last(), "library", "move/assisted_chin_up", "move/leg_press", "move/weighted_pull_up")
        val names = listOf(idle.name(logged.first()), idle.name(logged.last()), "More exercises", "Assisted chin-up", "Leg press", "Weighted pull-up")
        val at = keys.zip(names).map { (key, name) ->
            rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText(name))
            list.layoutInfo.visibleItemsInfo.single { it.key == key }.index
        }
        assertEquals(at.sorted(), at)
        assertEquals(at.size, at.toSet().size)
    }

    @Test fun aRowOpensItsExercise() {
        var opened: String? = null
        library({ "leg press" }, onOpen = { opened = it })
        rule.onNodeWithText("Leg press").performClick()
        assertEquals("leg_press", opened)
    }

    @Test fun aRowReadsAsOneItemAndItsFigureIsSilent() {
        library({ "leg press" })
        val row = rule.onNodeWithText("Leg press").fetchSemanticsNode()
        assertEquals(listOf("Leg press", primaryMuscles("leg_press")), row.config.getOrNull(SemanticsProperties.Text)?.map { it.text })
        assertTrue(row.config.contains(androidx.compose.ui.semantics.SemanticsActions.OnClick))
    }

    @Test fun theScrollSurvivesTheTabLeavingAndComingBack() {
        val list = LazyListState()
        var there by mutableStateOf(true)
        rule.setContent { GzTheme(Palettes.light) { if (there) ExercisesScreen(idle, {}, {}, {}, today = Demo.today, list = list) } }
        rule.onNode(hasScrollToNodeAction()).performScrollToNode(hasText("Leg press"))
        val at = list.firstVisibleItemIndex
        assertTrue(at > 3)
        there = false
        rule.waitForIdle()
        there = true
        rule.waitForIdle()
        assertEquals(at, list.firstVisibleItemIndex)
        rule.onNodeWithText("Leg press").assertExists()
    }

    private fun page(state: AppState, id: String, onQuickLog: (String, Int, Int, Int?, Int?) -> Unit = { _, _, _, _, _ -> }, onAdd: (String, String, String) -> Unit = { _, _, _ -> }, onNewSplit: () -> Unit = {}, onOpen: (String) -> Unit = {}) =
        rule.setContent { GzTheme(Palettes.light) { ExerciseScreen(state, id, {}, {}, today = Demo.today, now = { now }, onQuickLog = onQuickLog, onAddToSplit = onAdd, onNewSplit = onNewSplit, onOpen = onOpen) } }

    @Test fun aBodyweightMovesPageNamesTheStepToMasterFirstAndTheNext() {
        page(idle, "knee_push_up")
        rule.onNodeWithText("Learn in this order").performScrollTo().assertIsDisplayed()
        for (t in listOf("Incline push-up", "Master first", "This one", "Push-up", "Next", "Archer push-up")) rule.onNodeWithText(t).assertExists()
    }

    @Test fun eachOtherStepOnTheLadderOpensItsPage() {
        val opened = mutableListOf<String>()
        page(idle, "knee_push_up", onOpen = { opened += it })
        rule.onNodeWithText("Archer push-up").performScrollTo().performClick()
        rule.onNodeWithText("Incline push-up").performScrollTo().performClick()
        rule.onNodeWithText("This one").performClick()
        assertEquals(listOf("archer_push_up", "incline_push_up"), opened)
    }

    @Test fun aWeightedVariantsPageShowsItsMovesLadder() {
        val opened = mutableListOf<String>()
        page(idle, "weighted_dip", onOpen = { opened += it })
        rule.onNodeWithText("Learn in this order").performScrollTo().assertIsDisplayed()
        for (t in listOf("Assisted dip", "Master first", "Without weight", "Next", "Ring dip")) rule.onNodeWithText(t).assertExists()
        rule.onNodeWithText("Dip").performScrollTo().performClick()
        assertEquals(listOf("dip"), opened)
    }

    @Test fun theOneArmPushUpTopsThePushUpLadder() {
        page(idle, "one_arm_push_up")
        rule.onNodeWithText("Learn in this order").performScrollTo().assertIsDisplayed()
        for (t in listOf("Archer push-up", "Master first", "This one", "Incline push-up")) rule.onNodeWithText(t).assertExists()
        rule.onNodeWithText("Next").assertDoesNotExist()
    }

    @Test fun aHoldsPageSaysHowToHoldItAndHasNoLadder() {
        page(idle, "wall_sit")
        rule.onNodeWithText("How to do it").assertExists()
        rule.onNodeWithText("Learn in this order").assertDoesNotExist()
    }

    @Test fun eachNewMoveIsFoundByItsName() {
        var query by mutableStateOf("")
        library({ query })
        for ((q, name) in listOf("side plank" to "Side plank", "one-arm pull" to "One-arm pull-up", "single-arm cable curl" to "Single-arm cable curl")) {
            query = q
            rule.onNodeWithText(name).assertExists()
        }
    }

    @Test fun aGymMovesPageHasNoLadder() {
        page(idle, "pec_deck")
        rule.onNodeWithText("How to do it").assertExists()
        rule.onNodeWithText("Learn in this order").assertDoesNotExist()
    }

    @Test fun addToSplitPutsItOnThePickedDay() {
        val split = idle.then { Commands.copySplit(it, "ppl", "My push pull legs") }
        val program = split.customPrograms.values.single()
        val push = program.days.first { it.title == "Push A" }
        var got: Triple<String, String, String>? = null
        page(split, "leg_press", onAdd = { s, d, n -> got = Triple(s, d, n) })
        rule.onNodeWithText("Add to split").performScrollTo().performClick()
        rule.onNodeWithText("Push A").performScrollTo().performClick()
        assertEquals(Triple(program.id, push.id, "Leg press"), got)
        rule.onNodeWithText("Added to Push A in My push pull legs.").assertExists()
        // The command it sends adds it there.
        val after = split.then { Commands.addSplitExercise(it, program.id, push.id, "Leg press") }
        assertTrue(after.customPrograms.getValue(program.id).days.first { it.id == push.id }.slots.any { it.ex == "leg_press" })
    }

    @Test fun aDayThatHasItCannotTakeItTwice() {
        val split = idle.then { Commands.copySplit(it, "ppl", "My push pull legs") }
        val holding = split.customPrograms.values.single().days.first { d -> d.slots.any { it.ex == "leg_press" } }
        var calls = 0
        page(split, "leg_press", onAdd = { _, _, _ -> calls++ })
        rule.onNodeWithText("Add to split").performScrollTo().performClick()
        rule.onNodeWithText(holding.title, substring = true).assertTextContains("Added", substring = true).performScrollTo().performClick()
        assertEquals(0, calls)
    }

    @Test fun withNoSplitsItOffersToMakeOne() {
        assertTrue(idle.customPrograms.isEmpty())
        var made = 0
        page(idle, "leg_press", onNewSplit = { made++ })
        rule.onNodeWithText("Add to split").performScrollTo().performClick()
        rule.onNodeWithText("Make a split first, then add Leg press to one of its days.").assertExists()
        rule.onNodeWithText("New split").performClick()
        assertEquals(1, made)
    }

    @Test fun aSplitMadeFromThePageOpensOnItsDays() {
        var state by mutableStateOf(idle)
        rule.setContent { GzTheme(Palettes.light) { ExerciseScreen(state, "leg_press", {}, {}, today = Demo.today, now = { now }, onNewSplit = { state = state.then { Commands.copySplit(it, "ppl", "My push pull legs") } }) } }
        rule.onNodeWithText("Add to split").performScrollTo().performClick()
        rule.onNodeWithText("New split").performClick()
        rule.waitForIdle()
        rule.onNodeWithText("Pick the day Leg press goes on.").assertExists()
        rule.onNodeWithText("Push A").assertExists()
    }

    @Test fun quickLogOpensOnThisExerciseWithItsLastSets() {
        var got: List<Any?>? = null
        page(idle, "bench", onQuickLog = { n, s, r, w, _ -> got = listOf(n, s, r, w) })
        rule.onNodeWithText("Quick log").assertIsEnabled().performScrollTo().performClick()
        val (sets, reps, weight) = quickDefaults(idle, "bench")
        rule.onNodeWithText("Log $sets × $reps").performClick()
        assertEquals(listOf("Bench press", sets, reps, weight), got)
    }

    @Test fun quickLogWaitsWhileAWorkoutRuns() {
        assertTrue(Demo.state.active != null)
        page(Demo.state, "bench")
        rule.onNodeWithText("Quick log").assertIsNotEnabled()
        rule.onNodeWithText("Quick log opens again once this workout ends.").assertExists()
    }

    @Test fun theFigureOpensTheViewer() {
        page(idle, "bench")
        // The viewer's figure plays on its own frame clock, so step the clock by hand while it is open.
        rule.mainClock.autoAdvance = false
        rule.onNodeWithContentDescription("Show Bench press in 3D").performClick()
        rule.mainClock.advanceTimeBy(1000)
        rule.onNodeWithText("Drag to turn it, double-tap to reset.").assertExists()
        rule.onNodeWithText("Close").performClick()
        rule.mainClock.advanceTimeBy(1000)
        rule.onNodeWithText("Drag to turn it, double-tap to reset.").assertDoesNotExist()
    }

    @Test fun fromStrengthItStartsAtHisNumbersWithBackInTheBarOnceAndARestoreKeepsWhereHeScrolled() {
        val restore = StateRestorationTester(rule)
        var back = 0
        restore.setContent { GzTheme(Palettes.light) { ExerciseScreen(idle, "bench", { back++ }, {}, today = Demo.today, initialView = 2) } }
        rule.onNodeWithText("Progress").assertIsDisplayed()
        rule.onNodeWithText("How to do it").assertIsNotDisplayed()
        // The title is above the screen, so the small bar holds it and Back: one Back, on screen, that goes back.
        rule.onNodeWithContentDescription("Back").assertIsDisplayed().performClick()
        assertEquals(1, back)
        // He scrolls back up, then the page is rebuilt (a rotation): it stays where he put it.
        rule.onNodeWithText("How to do it").performScrollTo()
        restore.emulateSavedInstanceStateRestore()
        rule.onNodeWithText("How to do it").assertIsDisplayed()
    }

    @Test fun oneHeMadeHasNoFigureToOpen() {
        val made = idle.then { Commands.quickLog(it, "Zercher squat", 3, 5, 135, now) }
        val id = made.moves.values.single { it.name == "Zercher squat" }.id
        page(made, id)
        rule.onNodeWithText("Zercher squat").assertExists()
        rule.onNodeWithContentDescription("Show Zercher squat in 3D").assertDoesNotExist()
    }

    @Test fun aScreenReaderMeetsThePageInReadingOrder() {
        page(idle, "bench")
        val heard = buildList { walk(rule.onRoot().fetchSemanticsNode()) { add(it) } }
        // The page's title first, so TalkBack starts there as the page grows in, then its Back; what the exercise is, the two
        // ways to log it, then his numbers.
        val want = listOf("Bench press", "Back", "Show Bench press in 3D", "How to do it", "Lie on the bench", "Muscles worked", "Add to split", "Quick log", "Progress", "Last workout")
        val at = want.map { w -> heard.indexOfFirst { it.startsWith(w) }.also { assertTrue("$w not heard in $heard", it >= 0) } }
        assertEquals(at.sorted(), at)
    }

    @Test fun oneHeHasNotLoggedReadsTheSameWayWithoutNumbers() {
        page(idle, "leg_press")
        val heard = buildList { walk(rule.onRoot().fetchSemanticsNode()) { add(it) } }
        val want = listOf("Leg press", "Back", "Show Leg press in 3D", "How to do it", "Muscles worked", "Add to split", "Quick log")
        val at = want.map { w -> heard.indexOfFirst { it.startsWith(w) }.also { assertTrue("$w not heard in $heard", it >= 0) } }
        assertEquals(at.sorted(), at)
        assertTrue("no numbers before he has any: $heard", heard.none { it.startsWith("Progress") || it.startsWith("Last workout") })
    }

    /** Each merged node's spoken text (its description, else its text), in traversal order: the page is one traversal group, sorted by index, then in place. */
    private fun walk(root: SemanticsNode, out: (String) -> Unit) {
        val all = mutableListOf<SemanticsNode>()
        fun collect(n: SemanticsNode) { all += n; n.children.forEach(::collect) }
        collect(root)
        for (n in all.sortedBy { it.config.getOrNull(SemanticsProperties.TraversalIndex) ?: 0f }) {
            val said = n.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(" ")
                ?: n.config.getOrNull(SemanticsProperties.Text)?.joinToString(" ") { it.text }
            if (said != null) out(said)
        }
    }

    @Test fun thePagesTitleIsItsHeadingAndNamesThePane() {
        page(idle, "bench")
        val title = rule.onNode(hasText("Bench press") and SemanticsMatcher.keyIsDefined(SemanticsProperties.Heading))
            .assert(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Bench press")).fetchSemanticsNode()
        // A traversal index orders nodes only within their traversal group: the title goes before Back only if they share one.
        fun group(n: SemanticsNode): Int? = generateSequence(n.parent) { it.parent }.firstOrNull { it.config.getOrNull(SemanticsProperties.IsTraversalGroup) == true }?.id
        assertEquals(group(rule.onNodeWithContentDescription("Back").fetchSemanticsNode()), group(title))
    }
}
