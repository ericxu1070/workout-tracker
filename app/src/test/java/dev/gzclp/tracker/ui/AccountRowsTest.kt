package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Settings, Account on its own: which rows take a tap in each backup state, and where a notice shows. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class AccountRowsTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val signedIn = AccountUi(signedIn = true, email = "sam.lifter@gmail.com", name = "Sam Lifter", lastBackup = "Mon, Nov 30, 6:56 PM")
    private var ui by mutableStateOf(signedIn)

    private fun show() = rule.setContent { GzTheme(Palettes.light) { Column { AccountRows(ui, true, {}, {}, {}, {}) } } }

    private fun tappable(text: String) = rule.onAllNodes(hasText(text) and hasClickAction()).fetchSemanticsNodes().isNotEmpty()
    private fun top(text: String) = rule.onNodeWithText(text, substring = true).fetchSemanticsNode().boundsInRoot.top

    @Test fun backUpNowWaitsWithTheBackup() {
        show()
        assertTrue(tappable("Back up now"))
        for (state in listOf(BackupState.Offline, BackupState.Unavailable, BackupState.ServerBusy)) {
            ui = signedIn.copy(backup = state)
            rule.waitForIdle()
            rule.onNodeWithText("Back up now").assertExists().assertIsNotEnabled()
            assertTrue("$state", !tappable("Back up now"))
        }
    }

    /** While one action runs, the others take no tap, and TalkBack hears them as unavailable. */
    @Test fun whileOneActionRunsTheOthersAreUnavailable() {
        ui = signedIn.copy(busy = AccountBusy.Deleting, backup = BackupState.Offline)
        show()
        for (row in listOf("Back up now", "Restore from backup", "Sign out", "Delete account")) {
            rule.onNodeWithText(row).assertIsNotEnabled()
            assertTrue(row, !tappable(row))
        }
        ui = signedIn
        rule.waitForIdle()
        for (row in listOf("Back up now", "Restore from backup", "Sign out", "Delete backup", "Delete account")) assertTrue(row, tappable(row))
    }

    @Test fun twoLogsThatDifferShowOnlyWhyAboveTheTwoChoices() {
        ui = signedIn.copy(backup = BackupState.Diverged, seq = 1204)
        show()
        rule.onNodeWithText("Back up now").assertDoesNotExist()
        rule.onNodeWithText("This phone's log and your backup of 1,204 entries differ. Choose which to keep.").assertExists()
        assertTrue(tappable("Use the backup"))
        assertTrue(tappable("Keep this phone's log"))
    }

    @Test fun aNoticeShowsUnderTheActionItAnswers() {
        ui = signedIn.copy(backup = BackupState.Offline, notice = "No connection, so nothing was deleted.", noticeFrom = AccountBusy.Deleting)
        show()
        assertTrue(top("No connection, so nothing was deleted.") > top("Delete account"))
        ui = signedIn.copy(notice = "Restored 12 log entries from your backup.", noticeFrom = AccountBusy.Restoring)
        rule.waitForIdle()
        assertTrue(top("Restored 12") < top("Sign out"))
        assertTrue(top("Restored 12") > top("Restore from backup"))
    }
}
