package dev.gzclp.tracker.ui

import android.app.Application
import android.app.NotificationManager
import android.content.Context
import android.provider.DocumentsContract
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.Prefs
import dev.gzclp.tracker.log.BodyWeightLogged
import dev.gzclp.tracker.log.Entry
import dev.gzclp.tracker.log.LogCodec
import dev.gzclp.tracker.log.ProgramChosen
import dev.gzclp.tracker.log.ProgramStart
import dev.gzclp.tracker.sync.Mirror
import dev.gzclp.tracker.sync.MirrorTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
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

/** The first-run setup on the real app: who sees it, what each step writes, skip, Back, leaving, resuming, restore and the permission prompt. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class OnboardingTest {
    @get:Rule val rule = createEmptyComposeRule()
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val log get() = File(app.filesDir, Mirror.NAME)
    private val prefs get() = Prefs(app)
    private var scenario: ActivityScenario<MainActivity>? = null

    /** A new AppModel per test, as a new process would build; it is a process-wide singleton. */
    @Before fun newProcess() = AppModel.reset()

    /** Remove animations on, so the body step's figure stands still and the test clock can go idle. */
    @Before fun noAnimations() {
        android.provider.Settings.Global.putFloat(app.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 0f)
    }

    /** The model goes with the activity, so the next test class in this process does not start on this one's state. */
    @After fun close() {
        scenario?.close()
        AppModel.reset()
    }

    private fun launch() {
        scenario = ActivityScenario.launch(MainActivity::class.java)
        rule.waitForIdle()
    }

    /** The app killed and opened again: a new process, so a new AppModel read from disk. */
    private fun relaunch() {
        scenario?.close()
        newProcess()
        launch()
    }

    /** Scrolled to first when it is in the step's scroller; a bottom bar's pills are not. */
    private fun press(node: androidx.compose.ui.test.SemanticsNodeInteraction) {
        runCatching { node.performScrollTo() }
        node.performClick()
        rule.waitForIdle()
    }
    private fun tap(text: String) = press(rule.onAllNodesWithText(text).onFirst())
    private fun tapLabel(label: String) = press(rule.onNodeWithContentDescription(label))
    private fun shows(text: String) = rule.onAllNodesWithText(text, substring = true).onFirst().assertIsDisplayed()
    private fun gone(text: String) = assertTrue("\"$text\" still shown", rule.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isEmpty())
    private fun events() = log.takeIf { it.exists() }?.readLines().orEmpty().mapNotNull { LogCodec.decode(it)?.event }

    /** Through Program to Starting weights, entering a 5RM for each lift. */
    private fun startWithWeights() {
        tap("Skip")
        tap("Continue")
        listOf("225", "185", "275", "115").forEachIndexed { i, w -> rule.onAllNodes(hasSetTextAction())[i].performTextInput(w) }
        rule.waitForIdle()
        tap("Continue")
    }

    @Test fun aFreshInstallShowsTheSetupAndAnInstallWithALogNeverDoes() {
        launch()
        shows("Have a log already?")
        relaunch()
        // Still part way through it: the first launch decided.
        shows("Have a log already?")
    }

    @Test fun anInstallWithALogNeverSeesIt() {
        Demo.build(log)
        launch()
        gone("Have a log already?")
        shows("Workout")
        assertEquals(Prefs.ONBOARDED, prefs.onboarding)
    }

    @Test fun eachStepWritesWhatItsSettingsControlWrites() {
        launch()
        tap("Skip")
        tap("Push, pull, legs")
        assertEquals(ProgramChosen("ppl"), events().last())
        tap("Continue")
        listOf("225", "185", "275", "115").forEachIndexed { i, w -> rule.onAllNodes(hasSetTextAction())[i].performTextInput(w) }
        rule.waitForIdle()
        tap("Continue")
        // The program chosen a step before is the one the log starts with.
        assertEquals("ppl", events().filterIsInstance<ProgramStart>().single().program)
        tap("Female")
        tap("Bodybuilder")
        tapLabel("Later birth year")
        assertTrue(prefs.bodyFemale)
        assertEquals("bodybuilder", prefs.bodyBuild)
        assertEquals(java.time.LocalDate.now().year - 30, prefs.birthYear)
        tap("Continue")
        tapLabel("Heavier")
        tap("Save 171.0 lb")
        assertEquals(171.0, events().filterIsInstance<BodyWeightLogged>().single().weight, 0.0)
        // Back finds the weigh-in it saved, at its own weight.
        tapLabel("Back")
        shows("Save 171.0 lb")
        tap("Skip")
        tapLabel("Larger weekly cardio goal")
        assertEquals(165, prefs.cardioGoalMin)
        tap("Continue")
        tapLabel("Stretch reminder")
        tapLabel("Meal reminder")
        assertTrue(prefs.stretchReminder)
        assertFalse(prefs.mealReminder)
        tap("Continue")
        tap("Loaded")
        tap("Light")
        tapLabel("Teal")
        assertTrue(prefs.loaded)
        assertEquals(Theme(Mode.Light, Tint.Teal), prefs.theme)
        tap("Finish setup")
        assertEquals(Prefs.ONBOARDED, prefs.onboarding)
        // Lands on the Workout tab, the program's first day ready.
        shows("Push A")
        // Settings reads back every answer.
        tapLabel("Settings")
        shows("Push, pull, legs")
        shows("2 on")
    }

    @Test fun skippingEveryStepKeepsTheDefaultsAndAsksForStartingWeightsAfter() {
        launch()
        val before = app.getSharedPreferences("gzclp", Context.MODE_PRIVATE).all.filterKeys { it != "onboarding" }
        tap("Skip")
        tap("Continue")
        tap("Skip")
        tap("Continue")
        tap("Skip")
        tap("Continue")
        tap("Continue")
        tap("Finish setup")
        assertEquals(before, app.getSharedPreferences("gzclp", Context.MODE_PRIVATE).all.filterKeys { it != "onboarding" })
        assertTrue(events().isEmpty())
        // No log was started, so the app still asks for starting weights before its tabs.
        shows("Starting weights")
        relaunch()
        gone("Have a log already?")
    }

    @Test fun backReturnsWithItsAnswerKeptAndLeavingKeepsEveryAnswer() {
        launch()
        startWithWeights()
        tap("Continue")
        tap("Skip")
        tapLabel("Larger weekly cardio goal")
        tap("Continue")
        shows("A notification when it is time.")
        tapLabel("Back")
        shows("2 hr 45 min")
        tapLabel("Back")
        shows("Body weight")
        // Back through the started log's weights shows them, with nothing left to type.
        tapLabel("Back")
        tapLabel("Back")
        shows("225 lb")
        tap("Continue")
        tapLabel("Leave setup")
        assertEquals(Prefs.ONBOARDED, prefs.onboarding)
        assertEquals(165, prefs.cardioGoalMin)
        shows("A1")
    }

    @Test fun aKilledOrRotatedAppResumesAtTheSameStep() {
        launch()
        startWithWeights()
        shows("Your body")
        scenario!!.recreate()
        rule.waitForIdle()
        shows("Your body")
        relaunch()
        shows("Your body")
    }

    @Test fun aRestoredLogEndsTheSetup() {
        launch()
        // The folder picker is the system's; restoring is the store reading the folder's log.
        val text = File(app.cacheDir, "demo.jsonl").also { Demo.build(it) }.readText()
        rule.onNodeWithText("Restore from a sync folder").assertIsEnabled()
        tap("Restore from a sync folder")
        rule.runOnIdle { AppModel.get(app).store.restore(text) }
        rule.waitForIdle()
        gone("Have a log already?")
        assertEquals(Prefs.ONBOARDED, prefs.onboarding)
        shows("Workout")
    }

    @Test fun aFailedRestoreSaysWhyAndStaysOnTheFirstStep() {
        // A folder with no log in it: the restore reads it on a worker thread and fails.
        prefs.folderUri = "content://nowhere/tree/empty"
        launch()
        tap("Restore from a sync folder")
        AppModel.get(app).io.submit {}.get(30, java.util.concurrent.TimeUnit.SECONDS)
        rule.waitForIdle()
        assertNotNull("no restore ran: folder ${AppModel.get(app).hasFolder()}, ${AppModel.get(app).sync}", AppModel.get(app).notice)
        shows("Have a log already?")
        shows(AppModel.get(app).notice!!)
        rule.onNodeWithText("Skip").assertIsEnabled()
        assertTrue(events().isEmpty())
        assertEquals("a folder that was the sync folder before the tap stays it", "content://nowhere/tree/empty", prefs.folderUri)
        // Killed after the failure: nothing is being read any more, so neither button stays held.
        newProcess()
        scenario!!.recreate()
        rule.waitForIdle()
        gone("Restoring from")
        rule.onNodeWithText("Skip").assertIsEnabled()
        rule.onNodeWithText("Restore from a sync folder").assertIsEnabled()
    }

    /** A picked folder served from disk, as the system picker would hand it over. */
    private fun pickedFolder(withLog: Boolean): Pair<android.net.Uri, File> {
        val dir = File(app.cacheDir, "Sync").apply { deleteRecursively(); mkdirs() }
        if (withLog) Demo.build(File(dir, Mirror.NAME))
        MirrorTest.Folder.dir = dir
        Robolectric.setupContentProvider(MirrorTest.Folder::class.java, MirrorTest.Folder.AUTHORITY)
        return DocumentsContract.buildTreeDocumentUri(MirrorTest.Folder.AUTHORITY, MirrorTest.Folder.ROOT) to File(dir, Mirror.NAME)
    }

    /** Answers the folder picker that Restore log opened with [uri], then waits for the restore to say how it went. */
    private fun pick(uri: android.net.Uri) {
        scenario!!.onActivity { a ->
            val shadow = shadowOf(a)
            val asked = shadow.nextStartedActivityForResult
            assertEquals(android.content.Intent.ACTION_OPEN_DOCUMENT_TREE, asked.intent.action)
            shadow.receiveResult(asked.intent, android.app.Activity.RESULT_OK, android.content.Intent().setData(uri))
        }
        val until = System.currentTimeMillis() + 30_000
        while (AppModel.get(app).notice == null) {
            check(System.currentTimeMillis() < until) { "The restore did not finish in 30 s" }
            shadowOf(android.os.Looper.getMainLooper()).idle()
            Thread.sleep(20)
        }
        rule.waitForIdle()
    }

    @Test fun aLogRestoredFromAPickedFolderEndsTheSetupAndSyncsOnTopOfIt() {
        val (uri, there) = pickedFolder(withLog = true)
        val years = there.readBytes()
        launch()
        tap("Restore from a sync folder")
        pick(uri)
        assertTrue(AppModel.get(app).notice!!.startsWith("Restored "))
        gone("Have a log already?")
        assertEquals(uri.toString(), prefs.folderUri)
        assertTrue("the folder's log is still all there", there.readBytes().copyOf(years.size).contentEquals(years))
        assertTrue("and the phone's log is the same", there.readBytes().contentEquals(log.readBytes()))
        assertNull(prefs.lastSyncError)
    }

    @Test fun aRestoreThatFailsOnThePhoneLeavesTheFolderLogWhole() {
        val (uri, there) = pickedFolder(withLog = true)
        val years = there.readBytes()
        // The phone cannot write its copy (a full disk, say), so the restore fails after the folder was picked.
        File(app.filesDir, Mirror.NAME + ".restore").mkdirs()
        launch()
        tap("Restore from a sync folder")
        pick(uri)
        shows("Have a log already?")
        AppModel.get(app).refresh()
        // The sync runs on the model's io thread: once what it holds has run, a write would have happened.
        AppModel.get(app).io.submit {}.get(5, java.util.concurrent.TimeUnit.SECONDS)
        assertTrue("the folder's log is untouched", there.readBytes().contentEquals(years))
    }

    @Test fun aFolderPickedForARestoreThatFailsIsNotKeptOrWrittenTo() {
        val (uri, there) = pickedFolder(withLog = false)
        launch()
        tap("Restore from a sync folder")
        pick(uri)
        shows("No ${Mirror.NAME} in that folder")
        assertTrue("a failure is said in red", red("No ${Mirror.NAME} in that folder"))
        assertNull("so the next Restore tap opens the picker again", prefs.folderUri)
        tap("Restore from a sync folder")
        scenario!!.onActivity { assertEquals(android.content.Intent.ACTION_OPEN_DOCUMENT_TREE, shadowOf(it).nextStartedActivityForResult.intent.action) }
        AppModel.get(app).syncLater()
        rule.waitForIdle()
        assertFalse("nothing was written into it", there.exists())
    }

    @Test fun aRestoredLogWithNoStartingWeightsIsNotSaidInRed() {
        val (uri, there) = pickedFolder(withLog = false)
        there.writeText(LogCodec.encode(Entry(1, java.time.OffsetDateTime.parse("2026-11-25T20:00:00-08:00"), ProgramStart(emptyMap(), "gzclp"))) + "\n")
        launch()
        tap("Restore from a sync folder")
        pick(uri)
        shows("Have a log already?")
        shows("Restored ")
        assertFalse("a log restored is not a failure", red("Restored "))
    }

    /** Whether [text] is drawn in red: any of its pixels far redder than green and blue. */
    private fun red(text: String): Boolean {
        val box = rule.onNodeWithText(text, substring = true).fetchSemanticsNode().boundsInWindow
        var bmp: android.graphics.Bitmap? = null
        scenario!!.onActivity { a ->
            val v = a.window.decorView
            bmp = android.graphics.Bitmap.createBitmap(v.width, v.height, android.graphics.Bitmap.Config.ARGB_8888).also { v.draw(android.graphics.Canvas(it)) }
        }
        val b = bmp!!
        for (y in box.top.toInt() until box.bottom.toInt().coerceAtMost(b.height)) for (x in box.left.toInt() until box.right.toInt().coerceAtMost(b.width)) {
            val c = b.getPixel(x, y)
            val r = (c shr 16) and 255; val g = (c shr 8) and 255; val bl = c and 255
            if (r - g > 80 && r - bl > 80) return true
        }
        return false
    }

    @Test fun notificationsAreAskedForOnlyWhenAReminderIsTurnedOn() {
        shadowOf(app.getSystemService(NotificationManager::class.java)).setNotificationsEnabled(false)
        launch()
        val activity = { var a: MainActivity? = null; scenario!!.onActivity { a = it }; a!! }
        startWithWeights()
        tap("Continue")
        tap("Save 170.0 lb")
        tap("Continue")
        // Weigh-in and meal reminders are on by default, yet nothing has asked.
        assertNull(shadowOf(activity()).lastRequestedPermission)
        tapLabel("Stretch reminder")
        assertEquals(listOf("android.permission.POST_NOTIFICATIONS"), shadowOf(activity()).lastRequestedPermission?.requestedPermissions?.toList())
    }

    @Test fun startingWeightsTakeFocusOnlyWhenTappedAndNextWalksTheLiftsInOrder() {
        launch()
        tap("Skip")
        tap("Continue")
        val fields = rule.onAllNodes(hasSetTextAction())
        // No keyboard opens by itself on arriving.
        (0 until 4).forEach { fields[it].assertIsNotFocused() }
        fields[0].performClick()
        fields[0].assertIsFocused()
        for (i in 0 until 3) {
            fields[i].performImeAction()
            rule.waitForIdle()
            fields[i + 1].assertIsFocused()
        }
        // Done on the last lift lets go, so the bottom bar is back in reach.
        fields[3].performImeAction()
        rule.waitForIdle()
        (0 until 4).forEach { fields[it].assertIsNotFocused() }
    }

    @Test fun everyStepNamesItsControlsAndReadsTopToBottom() {
        launch()
        val heading = SemanticsMatcher.keyIsDefined(SemanticsProperties.Heading)
        for (n in 1..OnboardingStep.entries.size) {
            rule.onNodeWithContentDescription("Step $n of ${OnboardingStep.entries.size}").assertIsDisplayed()
            val title = rule.onNode(heading, useUnmergedTree = true).fetchSemanticsNode()
            val leave = rule.onNodeWithContentDescription("Leave setup").assertIsDisplayed().fetchSemanticsNode()
            if (n > 1) rule.onNodeWithContentDescription("Back").assertIsDisplayed()
            // Every control a finger can reach says what it is.
            rule.onAllNodes(hasClickAction()).fetchSemanticsNodes().forEach { node ->
                val name = node.config.getOrNull(SemanticsProperties.ContentDescription) ?: node.config.getOrNull(SemanticsProperties.Text)
                    ?: node.children.flatMap { c -> c.config.getOrNull(SemanticsProperties.Text).orEmpty() }
                assertTrue("unnamed control on step $n", name.isNotEmpty())
            }
            // The bar above the question, the question above the actions.
            val action = rule.onAllNodesWithText(
                when (n) { 1, 5 -> "Skip"; OnboardingStep.entries.size -> "Finish setup"; else -> "Continue" },
            ).onFirst()
            val actionTop = action.fetchSemanticsNode().boundsInRoot.top
            assertTrue(leave.boundsInRoot.bottom <= title.boundsInRoot.top && title.boundsInRoot.bottom < actionTop)
            when (n) {
                1 -> tap("Skip")
                3 -> {
                    // Continue waits for all four lifts; Skip does not.
                    action.assertIsNotEnabled()
                    tap("Skip")
                }
                5 -> tap("Skip")
                OnboardingStep.entries.size -> {}
                else -> tap("Continue")
            }
        }
    }
}
