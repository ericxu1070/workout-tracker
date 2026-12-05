package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import dev.gzclp.tracker.account.Person
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.util.TimeZone

/** Social's screens on their own: each state shows what it should and each control asks for the right thing. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class SocialUiTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val asked = mutableListOf<String>()
    private var shown by mutableStateOf(true)

    @Before fun zone() = TimeZone.setDefault(TimeZone.getTimeZone(SocialDemo.zone))

    private fun tab(account: AccountUi, ui: SocialUi) = rule.setContent {
        GzTheme(Palettes.light) {
            CompositionLocalProvider(LocalTabShown provides androidx.compose.runtime.rememberUpdatedState(shown)) {
                SocialScreen(
                    account, ui, SocialDemo.today,
                    onShow = { asked += "show" }, onSignIn = { asked += "sign in" }, onSetName = { asked += "name $it" },
                    onAsk = { asked += "ask ${ask(it)}" }, onCancel = { asked += "cancel $it" },
                    onOpen = { asked += "open $it" }, onShare = { asked += "share $it" },
                )
            }
        }
    }

    private fun ask(a: SocialAsk) = when (a) {
        is SocialAsk.Add -> "add"
        is SocialAsk.Rename -> "rename ${a.name}"
        is SocialAsk.Accept -> "accept ${a.person.name}"
        is SocialAsk.Remove -> "remove ${a.person.name}"
        is SocialAsk.Decline -> "decline ${a.person.name}"
    }

    private fun tap(text: String) {
        val node = rule.onAllNodesWithText(text).onFirst()
        runCatching { node.performScrollTo() }
        node.performClick()
        rule.waitForIdle()
    }

    private fun shows(text: String) = assertTrue("\"$text\" not shown", rule.onAllNodesWithText(text, substring = true).fetchSemanticsNodes().isNotEmpty())

    @Test fun signedOutExplainsTheTabAndOffersSignInAndReadsNothing() {
        tab(AccountUi(), SocialUi())
        shows("Add friends by code to see each other's lifts and compare your best sets.")
        tap("Sign in with Google")
        assertEquals(listOf("sign in"), asked)
    }

    @Test fun aHiddenTabReadsNothingUntilItShows() {
        shown = false
        tab(SocialDemo.account, SocialUi())
        rule.waitForIdle()
        assertEquals(emptyList<String>(), asked)
        shown = true
        rule.waitForIdle()
        assertEquals(listOf("show"), asked)
        shows("Loading friends…")
    }

    @Test fun noNameYetOffersTheGoogleNameAndSavesIt() {
        tab(SocialDemo.account, SocialUi(circle = dev.gzclp.tracker.account.Circle()))
        shows("Choose the name friends see beside your lifts.")
        tap("Save name")
        assertEquals("name Sam Lifter", asked.last())
    }

    @Test fun offlineWithNothingLoadedOffersTryAgain() {
        tab(SocialDemo.account, SocialUi(problem = SocialProblem.Offline))
        shows("No connection, so friends could not load.")
        asked.clear()
        tap("Try again")
        assertEquals(listOf("show"), asked)
    }

    @Test fun offlineWithFriendsLoadedKeepsThemAndSaysTheyMayBeOld() {
        tab(SocialDemo.account, SocialDemo.ui.copy(problem = SocialProblem.Offline))
        shows("No connection, so this may be out of date.")
        shows("Ben")
    }

    @Test fun anExpiredSessionAsksToSignInAgain() {
        tab(SocialDemo.account.copy(backup = BackupState.Expired), SocialDemo.ui)
        shows("Signed out on the server. Sign in again to see friends.")
        tap("Sign in again")
        assertEquals("sign in", asked.last())
    }

    @Test fun everyControlOnTheTabAsksForItsAction() {
        tab(SocialDemo.account, SocialDemo.ui)
        rule.onAllNodesWithText("Decline").onFirst().performClick()
        rule.onAllNodesWithText("Accept").onFirst().performClick()
        tap("Ada")
        tap("Add a friend")
        tap("Share")
        tap("Name")
        rule.onAllNodesWithText("Cancel").onFirst().performScrollTo().performClick()
        assertEquals(
            listOf("show", "ask decline Jo", "ask accept Jo", "open ${SocialDemo.ADA}", "ask add", "share 7K3M9QAZ", "ask rename Sam", "cancel ${SocialDemo.PENDING}"),
            asked,
        )
        // The request sent from this phone shows the code it went to; one from another phone says so.
        shows("R4TW-8XQ2")
        shows("Sent from another phone")
        shows("9 workouts in 30 days")
    }

    @Test fun theFeedShowsThreeSessionsThenMoreOnRequest() {
        tab(SocialDemo.account, SocialDemo.ui)
        val sessions = sessions(SocialDemo.feed)
        fun headers() = rule.onAllNodesWithText(", 7:10 AM, ", substring = true).fetchSemanticsNodes().size +
            rule.onAllNodesWithText(", 12:05 PM, ", substring = true).fetchSemanticsNodes().size
        assertEquals(3, headers())
        tap("Show more")
        assertEquals(minOf(8, sessions.size), headers())
        // Each card: exact start, duration, and per lift the top set, sets and est. 1RM.
        shows("Sat, Nov 28, 7:10 AM, 48 min")
        shows("255 lb × 3")
        shows("5 sets, est. 1RM 281 lb")
    }

    @Test fun aBusyRowSaysWhatItIsDoing() {
        tab(SocialDemo.account, SocialDemo.ui.copy(busy = SocialBusy.Accepting, about = SocialDemo.JO))
        shows("Accepting…")
    }

    private fun sheet(ask: SocialAsk, ui: SocialUi = SocialUi()) = rule.setContent {
        GzTheme(Palettes.light) {
            Column {
                SocialSheetContent(
                    ask, ui, { asked += "close" }, { asked += "send $it" }, { asked += "rename $it" },
                    { asked += "accept ${it.name}" }, { asked += "remove ${it.name}" }, { asked += "decline ${it.name}" },
                )
            }
        }
    }

    /** Declining a request asks first; cancelling one sent stays one tap. */
    @Test fun decliningARequestAsksFirst() {
        sheet(SocialAsk.Decline(SocialDemo.circle.incoming[0]))
        shows("Decline Jo's request?".replace("Jo", "\u2068Jo\u2069"))
        tap("Cancel")
        assertEquals(listOf("close"), asked)
        rule.onNode(hasText("Decline") and hasClickAction()).performClick()
        assertEquals("decline Jo", asked.last())
    }

    /** The server keeps no limit on friends, so the list shows a page of them and Show more. */
    @Test fun manyFriendsShowAPageAtATime() {
        val many = (1..FRIENDS_PAGE + 3).map { dev.gzclp.tracker.account.Person("f$it", "Friend $it") }
        tab(SocialDemo.account, SocialDemo.ui.copy(circle = SocialDemo.circle.copy(friends = many)))
        assertTrue(rule.onAllNodesWithText("Friend $FRIENDS_PAGE").fetchSemanticsNodes().isNotEmpty())
        assertTrue(rule.onAllNodesWithText("Friend ${FRIENDS_PAGE + 1}").fetchSemanticsNodes().isEmpty())
        tap("Show more")
        assertTrue(rule.onAllNodesWithText("Friend ${FRIENDS_PAGE + 3}").fetchSemanticsNodes().isNotEmpty())
    }

    @Test fun addingAFriendShowsTheConsentAndSendsOnlyAWholeCode() {
        val add = SocialAsk.Add()
        sheet(add)
        rule.onNodeWithText(SEND_CONSENT).assertExists()
        val send = rule.onNode(hasText("Send request") and hasClickAction())
        send.assertIsNotEnabled()
        rule.onNodeWithContentDescription("Friend code").performTextInput("7k3m 9qa")
        // Shown in capitals, kept as typed.
        rule.onNodeWithContentDescription("Friend code").assert(hasText("7K3M 9QA"))
        send.assertIsNotEnabled()
        rule.onNodeWithContentDescription("Friend code").performTextInput("z")
        send.assertIsEnabled()
        send.performClick()
        assertEquals(listOf("send 7K3M9QAZ"), asked)
    }

    @Test fun acceptingShowsTheReadmesSentenceWithTheirName() {
        val jo = Person(SocialDemo.JO, "Jo")
        sheet(SocialAsk.Accept(jo))
        rule.onNodeWithText("Accept the request from ⁨Jo⁩?").assertExists()
        rule.onNodeWithText(
            "⁨Jo⁩ will see when you train and for how long, and for each exercise your best set, how many sets you did and your estimated 1RM, but never your food, water or body weight.",
        ).assertExists()
        rule.onNode(hasText("Accept") and hasClickAction()).performClick()
        assertEquals(listOf("accept Jo"), asked)
    }

    @Test fun removingNamesTheFriendAndWhatStops() {
        sheet(SocialAsk.Remove(Person(SocialDemo.BEN, "Ben")))
        rule.onNodeWithText("You stop seeing each other's lifts at once. ⁨Ben⁩ can send you a request again with your code.").assertExists()
        rule.onNode(hasText("Remove friend") and hasClickAction()).performClick()
        assertEquals(listOf("remove Ben"), asked)
    }

    @Test fun renamingRefusesAnEmptyName() {
        sheet(SocialAsk.Rename(""))
        rule.onNode(hasText("Save name") and hasClickAction()).assertIsNotEnabled()
    }

    private fun friend(ui: SocialUi, account: AccountUi = SocialDemo.account) = rule.setContent {
        GzTheme(Palettes.light) {
            FriendScreen(account, ui, SocialDemo.BEN, SocialDemo.mine, SocialDemo.today, SocialDemo.zone, { asked += "back" }, { asked += "load" }, { asked += "ask ${ask(it)}" }, { asked += "sign in" })
        }
    }

    @Test fun aFriendsPageLeadsWithWhoIsAheadAndOpensALiftsTrend() {
        friend(SocialDemo.ui.copy(friendId = SocialDemo.BEN, friendLifts = SocialDemo.ben))
        shows("3–2")
        shows("You lead ⁨Ben⁩.")
        shows("Closest: Overhead press, you lead by 6 lb")
        shows("+22")
        shows("−16")
        rule.onNodeWithContentDescription("⁨Ben⁩ leads by 16 lb", substring = true).assertExists()
        tap("Bench press")
        shows("Each point is the best of a week")
        tap("Remove friend")
        assertEquals(listOf("load", "ask remove Ben"), asked)
    }

    @Test fun aFriendsPageWaitsThenSaysWhenTheyAreNoLongerAFriend() {
        var ui by mutableStateOf(SocialDemo.ui.copy(friendId = SocialDemo.BEN))
        rule.setContent {
            GzTheme(Palettes.light) { FriendScreen(SocialDemo.account, ui, SocialDemo.BEN, SocialDemo.mine, SocialDemo.today, SocialDemo.zone, { asked += "back" }, {}, {}, {}) }
        }
        shows("Loading lifts…")
        ui = ui.copy(circle = SocialDemo.circle.copy(friends = SocialDemo.circle.friends.filter { it.id != SocialDemo.BEN }))
        rule.waitForIdle()
        shows("You no longer share lifts with this person.")
        tap("Back to Social")
        assertEquals(listOf("back"), asked)
    }

    @Test fun aFriendsPageOfflineOffersTryAgain() {
        friend(SocialDemo.ui.copy(friendId = SocialDemo.BEN, friendProblem = SocialProblem.Offline))
        shows("No connection, so friends could not load.")
        tap("Try again")
        assertEquals(listOf("load", "load"), asked)
    }

    @Test fun signedOutAFriendsPageShowsNothingOfTheirs() {
        friend(SocialDemo.ui.copy(friendId = SocialDemo.BEN, friendLifts = SocialDemo.ben), AccountUi())
        shows("Not friends")
        assertTrue(rule.onAllNodesWithText("255 lb × 3").fetchSemanticsNodes().isEmpty())
    }
}
