package dev.gzclp.tracker.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import dev.gzclp.tracker.account.Challenge
import dev.gzclp.tracker.account.ChallengeKind
import dev.gzclp.tracker.account.ChallengeState
import dev.gzclp.tracker.account.LiftRow
import dev.gzclp.tracker.account.Person
import dev.gzclp.tracker.account.Standing
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.util.TimeZone

/** Challenges' words and screens on their own: what each state says, and what each control asks for. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ChallengesUiTest {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val asked = mutableListOf<String>()
    private var shown by mutableStateOf(true)
    private val d = ChallengesDemo
    private val now = d.now
    private val friends = SocialDemo.circle.friends

    @Before fun zone() = TimeZone.setDefault(TimeZone.getTimeZone(d.zone))

    /** As read: without the isolating marks names carry, and the no-break space in a date as a space. */
    private fun plain(s: String?) = s?.replace("\u2068", "")?.replace("\u2069", "")?.replace('\u00A0', ' ')

    private fun ask(a: ChallengeAsk) = when (a) {
        is ChallengeAsk.Start -> "start"
        is ChallengeAsk.Join -> "join ${a.challenge.id}"
        is ChallengeAsk.Leave -> "leave ${a.challenge.id}"
        is ChallengeAsk.Decline -> "ask decline ${a.challenge.id}"
    }

    private fun section(ui: ChallengesUi, friends: List<Person> = this.friends) = rule.setContent {
        GzTheme(Palettes.light) {
            CompositionLocalProvider(LocalTabShown provides rememberUpdatedState(shown)) {
                Column {
                    ChallengesSection(
                        ui, friends, now, onLoad = { asked += "load" }, onSeen = { asked += "seen" }, onOpen = { asked += "open $it" },
                        onAsk = { asked += ask(it) },
                    )
                }
            }
        }
    }

    private fun page(ui: ChallengesUi, id: String, account: AccountUi = SocialDemo.account, zone: ZoneId = d.zone) = rule.setContent {
        GzTheme(Palettes.light) {
            ChallengeScreen(account, ui, id, d.mine, now, zone, { asked += "back" }, { asked += "load" }, { asked += ask(it) }, { asked += "sign in" })
        }
    }

    @Composable
    private fun SheetHost(ask: ChallengeAsk, ui: ChallengesUi = ChallengesUi(), friends: List<Person> = this.friends, mine: List<LiftRow> = d.mine) =
        Column {
            ChallengeSheetContent(
                ask, ui, friends, mine, d.today, { asked += "close" },
                onStart = { kind, lift, start, weeks, invite -> asked += "start $kind $lift $start $weeks ${invite.joinToString(",")}" },
                onJoin = { asked += "join ${it.id}" }, onLeave = { asked += "leave ${it.id}" }, onDecline = { asked += "decline ${it.id}" },
            )
        }

    private fun sheet(ask: ChallengeAsk, friends: List<Person> = this.friends, mine: List<LiftRow> = d.mine, ui: ChallengesUi = ChallengesUi()) =
        rule.setContent { GzTheme(Palettes.light) { SheetHost(ask, ui, friends = friends, mine = mine) } }

    private fun tap(text: String) {
        val node = rule.onAllNodesWithText(text).onFirst()
        runCatching { node.performScrollTo() }
        node.performClick()
        rule.waitForIdle()
    }

    /** Every text on screen as read, names without their isolating marks. */
    private fun texts() = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.Text)).fetchSemanticsNodes()
        .flatMap { n -> n.config[SemanticsProperties.Text].map { plain(it.text)!! } }

    private fun shows(text: String) = assertTrue("\"$text\" not shown in ${texts()}", texts().any { text in it })
    private fun hides(text: String) = assertTrue("\"$text\" shown", texts().none { text in it })
    /** A friend's row as TalkBack has it: a checkbox, checked. */
    private fun chosen(name: String) = rule.onAllNodes(
        hasText(name) and SemanticsMatcher.expectValue(SemanticsProperties.Role, androidx.compose.ui.semantics.Role.Checkbox) and
            SemanticsMatcher.expectValue(SemanticsProperties.ToggleableState, androidx.compose.ui.state.ToggleableState.On),
    ).fetchSemanticsNodes().isNotEmpty()

    @Test fun statusSaysWhenItStartsHowLongIsLeftOrHowItEnded() {
        assertEquals("Starts tomorrow", status(d.invite, now))
        assertEquals("Starts in 3 days", status(d.soon, now))
        assertEquals("7 days left", status(d.days, now))
        assertEquals("14 days left", status(d.bench, now))
        assertEquals("Ended Nov 8", plain(status(d.deadlift, now)))
        assertEquals("Called off: fewer than 2 joined", status(d.off, now))
        val lastDay = d.days.lastDay.atTime(LocalTime.NOON).atZone(d.zone).toInstant()
        assertEquals("Last day", status(d.days, lastDay))
        assertEquals("Ended Dec 6", plain(status(d.days, d.days.endsAt)))
        val alone = d.challenge("x", "Sam", ChallengeKind.Days, d.today, 1, 1, ChallengeState.Running)
        assertEquals("Called off at midnight unless a friend joins", status(alone, now))
        // Counted in the starter's zone: 8 PM in LA is already tomorrow in Tokyo.
        val tokyo = d.challenge("y", "Ben", ChallengeKind.Days, d.today.plusDays(1), 1, 2, ChallengeState.Running, z = ZoneId.of("Asia/Tokyo"))
        assertEquals("7 days left", status(tokyo, now))
    }

    @Test fun scoresAsTheBoardWritesThem() {
        assertEquals("1 day", scoreText(ChallengeKind.Days, 1.0))
        assertEquals("0 days", scoreText(ChallengeKind.Days, 0.0))
        assertEquals("22 days", scoreText(ChallengeKind.Days, 22.0))
        assertEquals("+5.4%", scoreText(ChallengeKind.Strength, 5.4))
        assertEquals("−1.4%", scoreText(ChallengeKind.Strength, -1.4))
        assertEquals("0.0%", scoreText(ChallengeKind.Strength, 0.0))
        assertEquals("No baseline", scoreText(ChallengeKind.Strength, null))
    }

    @Test fun theBoardsAnswerInOneSentence() {
        fun s(c: Challenge, vararg b: Standing, at: java.time.Instant = now) = plain(boardSentence(c, b.toList(), at))
        assertEquals("Ben leads you by 1 day.", plain(boardSentence(d.days, d.boards.getValue(d.DAYS), now)))
        assertEquals("You lead, +5.4% to +2.6%.", plain(boardSentence(d.bench, d.boards.getValue(d.BENCH), now)))
        assertEquals("You won.", plain(boardSentence(d.deadlift, d.boards.getValue(d.DEADLIFT), now)))
        val sam = Standing("Sam", 4.0, 1, true)
        assertEquals("You lead by 2 days.", s(d.days, sam, Standing("Ben", 2.0, 2, false)))
        assertEquals("You lead.", s(d.days, sam))
        assertEquals("You're tied for first with Ben.", s(d.days, sam, Standing("Ben", 4.0, 1, false)))
        assertEquals("Ben and Ada lead you by 1 day.", s(d.days, Standing("Ben", 5.0, 1, false), Standing("Ada", 5.0, 1, false), sam.copy(place = 3)))
        assertEquals("Ben and Ada lead you, +2.6% to −1.0%.", s(d.bench, Standing("Ben", 2.6, 1, false), Standing("Ada", 2.6, 1, false), Standing("Sam", -1.0, 3, true)))
        assertEquals("Ben leads you, +2.6% to −1.0%.", s(d.bench, Standing("Ben", 2.6, 1, false), Standing("Sam", -1.0, 2, true)))
        assertEquals("You did no Bench press before the start to measure from, so you are not ranked.", s(d.bench, Standing("Ben", 2.6, 1, false), Standing("Sam", null, null, true)))
        val over = d.days.endsAt
        assertEquals("You and Ben tied for first.", s(d.days, sam, Standing("Ben", 4.0, 1, false), at = over))
        assertEquals("Ben won.", s(d.days, Standing("Ben", 5.0, 1, false), sam.copy(place = 2), at = over))
        assertEquals("Ben and Ada tied for first.", s(d.days, Standing("Ben", 5.0, 1, false), Standing("Ada", 5.0, 1, false), sam.copy(place = 3), at = over))
        assertEquals(null, s(d.days))
        val four = listOf("Ben", "Ada", "Zoe", "Rae").map { Standing(it, 5.0, 1, false) }
        assertEquals("past two leaders, a count", "4 people lead you by 1 day.", s(d.days, *four.toTypedArray(), Standing("Sam", 4.0, 5, true)))
        assertEquals("You're tied for first with 4 others.", s(d.days, *four.toTypedArray(), sam.copy(score = 5.0)))
        assertEquals("4 people tied for first.", s(d.days, *four.toTypedArray(), Standing("Sam", 4.0, 5, true), at = over))
        assertEquals("You and 4 others tied for first.", s(d.days, *four.toTypedArray(), sam.copy(score = 5.0), at = over))
    }

    /** A day counts once however many sessions it has, in the challenge's zone, from its start to today. */
    @Test fun daysLiftedFromThisPhonesLog() {
        val lifted = liftedDays(d.days, d.mine, d.today)
        assertEquals(listOf(23, 25, 27, 30).map { LocalDate.of(2026, 11, it) }, lifted.keys.sorted())
        assertEquals(52 * 60L, lifted[d.today])
        val tokyo = d.days.copy(zone = ZoneId.of("Asia/Tokyo"))
        // 6:40 PM in LA is 11:40 AM the next day in Tokyo; Nov 30's session lands on Dec 1, after today there.
        assertEquals(listOf(24, 26, 28).map { LocalDate.of(2026, 11, it) }, liftedDays(tokyo, d.mine, d.today).keys.sorted())
    }

    @Test fun theConsentSentences() {
        assertEquals("Everyone in this challenge will see your name and, as it goes, the days you lift.", challengeConsent(ChallengeKind.Days))
        assertEquals("Everyone in the challenge sees your name and whether you have logged this lift. They also see how much your estimated 1RM rises.", challengeConsent(ChallengeKind.Strength))
        val readme = (File("../supabase/README.md").takeIf { it.exists() } ?: File("supabase/README.md")).readLines()
        for (k in ChallengeKind.entries) assertTrue("the README quotes it", "> ${challengeConsent(k)}" in readme)
    }

    @Test fun datesAndInvites() {
        assertEquals("Nov 23 – Dec 6", plain(span(d.days)))
        assertEquals("Dec 1 – 14", plain(span(d.invite)))
        assertEquals("From Ada, 2 weeks, starts tomorrow", plain(inviteLine(d.invite, now)))
        assertEquals("From Sam, 1 week, starts Thu, Dec 3", plain(inviteLine(d.soon, now)))
        assertEquals("Squat strength gain", plain(challengeTitle(d.invite)))
        assertEquals("Days lifted", challengeTitle(d.days))
        // The lift as this phone names it, when it logged the same id under another name.
        assertEquals("Back squat", liftName(d.invite, mapOf("squat" to "Back squat")))
        assertEquals("Squat", liftName(d.invite, emptyMap()))
    }

    @Test fun aHiddenTabReadsNothingAndShowingItReadsAndMarksSeen() {
        shown = false
        section(d.ui)
        assertEquals(emptyList<String>(), asked)
        shown = true
        rule.waitForIdle()
        assertEquals(listOf("load", "seen"), asked)
    }

    @Test fun invitesComeFirstWithDeclineAndJoin() {
        section(d.ui)
        asked.clear()
        assertEquals("the invite leads", "Squat strength gain", texts().first { "strength gain" in it })
        shows("From Ada, 2 weeks, starts tomorrow")
        tap("Join")
        tap("Decline")
        assertEquals("Decline asks first", listOf("join ${d.INVITE}", "ask decline ${d.INVITE}"), asked)
        hides("A name is what its sender typed")
    }

    @Test fun eachChallengeOpensAndShowsWhereItStands() {
        section(d.ui)
        asked.clear()
        listOf(
            "From Ben, 7 days left", "Yours, 14 days left", "Yours, starts in 3 days", "From Ben, ended Nov 8",
            "From Aleksandra Wiśniewska-Kowalczyk, called off: fewer than 2 joined",
        ).forEach(::shows)
        tap("Days lifted")
        tap("Start a challenge")
        assertEquals(listOf("open ${d.DAYS}", "start"), asked)
    }

    @Test fun aBusyRowSaysWhatItIsDoing() {
        section(d.ui.copy(busy = ChallengeBusy.Joining, about = d.INVITE))
        shows("Joining…")
        hides("Decline")
    }

    @Test fun withNoChallengesItSaysWhatTheyAre() {
        section(ChallengesUi(list = emptyList()))
        shows("Compete with friends over 1, 2 or 4 weeks, on days lifted or strength gained.")
        shows("Start a challenge")
    }

    @Test fun withNoFriendsThereIsNoOneToChallenge() {
        section(ChallengesUi(list = emptyList()), friends = emptyList())
        shows("Add a friend to start a challenge")
        hides("Start a challenge")
    }

    @Test fun beforeTheFirstReadItLoadsOrOffersTryAgain() {
        section(ChallengesUi(loading = true))
        shows("Loading challenges…")
    }

    @Test fun offlineWithNothingLoadedOffersTryAgain() {
        section(ChallengesUi(problem = SocialProblem.Offline))
        asked.clear()
        shows("No connection, so challenges could not load.")
        tap("Try again")
        assertEquals(listOf("load"), asked)
    }

    @Test fun aRefusalShowsAboveTheList() {
        section(d.ui.copy(notice = "Joining closed at midnight at the end of its first day."))
        shows("Joining closed at midnight")
    }

    @Test fun aRunningDaysChallengeShowsTheAnswerTheBoardAndYourDays() {
        page(d.page(d.DAYS), d.DAYS)
        shows("Ben's challenge, Nov 23 – Dec 6")
        shows("2nd")
        shows("leads you by 1 day.")
        shows("7 days left")
        shows("Sam (you)")
        assertEquals(2, rule.onAllNodesWithText("4 days").fetchSemanticsNodes().size)
        shows("Your days")
        shows("4 days from this phone's log, counted in Pacific Time.")
        hides("not reached the server")
        hides("the starter's time zone")
        tap("Leave challenge")
        assertEquals("leave ${d.DAYS}", asked.last())
    }

    @Test fun daysNotYetSentAreSaid() {
        page(d.ui.copy(boardId = d.DAYS, board = d.notSent), d.DAYS)
        shows("1 of these days has not reached the server yet, so the board does not count it.")
    }

    @Test fun aStrengthChallengeSaysHowItIsScored() {
        page(d.page(d.BENCH), d.BENCH)
        shows("Bench press strength gain")
        shows("You lead, +5.4% to +2.6%.")
        shows("No baseline")
        shows("rose over the best in the 14 days before the start.")
        hides("Your days")
    }

    @Test fun beforeTheStartItListsWhoJoinedAndTheStarterCanCallItOff() {
        page(d.page(d.SOON), d.SOON)
        shows("Joined")
        shows("Starts in 3 days")
        hides("0 days")
        assertEquals("no places before the start", 0, rule.onAllNodesWithText("1").fetchSemanticsNodes().size)
        hides("Your days")
        tap("Call off challenge")
        assertEquals("leave ${d.SOON}", asked.last())
        shows("It ends for everyone in it.")
    }

    @Test fun beforeTheStartAMemberWithNoBaselineIsTold() {
        val c = d.invite.copy(state = ChallengeState.Upcoming)
        page(ChallengesUi(list = listOf(c), boardId = c.id, board = listOf(Standing("Ada", 0.0, 1, false), Standing("Sam", null, null, true))), c.id, zone = d.zone)
        shows("You have no Squat logged to measure from. Log one before Dec 1, or you will not be ranked.")
        assertEquals(1, rule.onAllNodesWithText("No baseline").fetchSemanticsNodes().size)
    }

    @Test fun anEndedChallengeShowsTheFinalBoard() {
        page(d.page(d.DEADLIFT), d.DEADLIFT)
        shows("Final board")
        shows("You won.")
        shows("1st")
        hides("left")
    }

    @Test fun aCalledOffChallengeHasNoBoard() {
        page(d.page(d.OFF), d.OFF)
        shows("Called off: fewer than 2 joined")
        hides("Board")
        hides("Your days")
        shows("It goes from your challenges.")
    }

    @Test fun anotherZoneIsNamed() {
        page(d.page(d.DAYS), d.DAYS, zone = ZoneId.of("Europe/London"))
        shows("Days run from midnight to midnight in Pacific Time, the starter's time zone.")
    }

    @Test fun loadingOfflineExpiredAndGone() {
        var ui by mutableStateOf(d.ui.copy(boardId = d.DAYS))
        var account by mutableStateOf(SocialDemo.account)
        rule.setContent { GzTheme(Palettes.light) { ChallengeScreen(account, ui, d.DAYS, d.mine, now, d.zone, { asked += "back" }, { asked += "load" }, {}, { asked += "sign in" }) } }
        shows("Loading the board…")
        assertEquals(listOf("load"), asked)
        ui = ui.copy(boardProblem = SocialProblem.Offline)
        rule.waitForIdle()
        shows("No connection, so challenges could not load.")
        tap("Try again")
        assertEquals("load", asked.last())
        ui = ChallengesUi(problem = SocialProblem.Expired)
        rule.waitForIdle()
        tap("Sign in again")
        assertEquals("sign in", asked.last())
        ui = d.ui.copy(list = d.ui.list!!.filter { it.id != d.DAYS })
        rule.waitForIdle()
        shows("Challenge over")
        tap("Back to Social")
        assertEquals("back", asked.last())
        account = AccountUi()
        ui = ChallengesUi()
        rule.waitForIdle()
        shows("Challenge over")
    }

    @Test fun aBoardThatDidNotRefreshSaysItMayBeOutOfDate() {
        var ui by mutableStateOf(d.page(d.DAYS))
        rule.setContent { GzTheme(Palettes.light) { ChallengeScreen(SocialDemo.account, ui, d.DAYS, d.mine, now, d.zone, {}, { asked += "load" }, {}, {}) } }
        hides("Try again")
        ui = ui.copy(boardProblem = SocialProblem.Offline)
        rule.waitForIdle()
        shows("No connection, so this may be out of date.")
        shows("Ben leads you by 1 day.")
        tap("Try again")
        assertEquals("load", asked.last())
        ui = ui.copy(boardProblem = SocialProblem.Unavailable)
        rule.waitForIdle()
        shows("The server did not answer, so this may be out of date.")
    }

    @Test fun startingTakesAFriendAndForStrengthALift() {
        sheet(ChallengeAsk.Start())
        val start = rule.onNode(hasText("Start") and hasClickAction())
        start.assertIsNotEnabled()
        shows("Everyone in this challenge will see your name and, as it goes, the days you lift.")
        tap("Ben")
        start.assertIsEnabled()
        rule.onNodeWithContentDescription("Start a day later").performClick()
        rule.onNodeWithContentDescription("Start a day later").performClick()
        tap("4 weeks")
        start.performClick()
        assertEquals("start Days null ${d.today.plusDays(2)} 4 ${SocialDemo.BEN}", asked.last())

        tap("Strength gain")
        start.assertIsNotEnabled()
        shows("Squat")
        tap("Deadlift")
        shows("Everyone in the challenge sees your name and whether you have logged this lift. They also see how much your estimated 1RM rises.")
        start.performClick()
        assertEquals("start Strength deadlift ${d.today.plusDays(2)} 4 ${SocialDemo.BEN}", asked.last())
    }

    @Test fun theStartDateRunsFromTodayTo30DaysAhead() {
        sheet(ChallengeAsk.Start())
        rule.onNodeWithContentDescription("Start a day earlier").assertIsNotEnabled()
        repeat(30) { rule.onNodeWithContentDescription("Start a day later").performClick() }
        rule.onNodeWithContentDescription("Start a day later").assertIsNotEnabled()
        shows("Wed, Dec 30")
    }

    @Test fun nineteenFriendsAtMost() {
        val many = (1..21).map { Person("f$it", "Friend $it") }
        sheet(ChallengeAsk.Start(), friends = many)
        (1..19).forEach { tap("Friend $it") }
        shows("19 friends is the most: a challenge holds 20 people, you included.")
        tap("Friend 20")
        assertTrue(chosen("Friend 19"))
        assertFalse(chosen("Friend 20"))
        // Taking one off frees a place.
        tap("Friend 1")
        tap("Friend 20")
        assertTrue(chosen("Friend 20"))
    }

    @Test fun moreThanFiveLiftsHideBehindShowMore() {
        sheet(ChallengeAsk.Start(), mine = SocialDemo.worstMine)
        tap("Strength gain")
        val lifts = loggedLifts(SocialDemo.worstMine)
        assertTrue(lifts.size > 5)
        hides(lifts[5].second)
        tap("Show more")
        shows(lifts[5].second)
    }

    @Test fun withNothingLoggedThereIsNoLiftToPick() {
        sheet(ChallengeAsk.Start(), mine = emptyList())
        tap("Strength gain")
        shows("Log a lift first")
    }

    /** Declining cannot be taken back, so it asks first, in red, with Cancel beside it. */
    @Test fun decliningAsksFirst() {
        sheet(ChallengeAsk.Decline(d.invite))
        shows("Decline Ada's challenge?")
        shows("You cannot join it later.")
        tap("Cancel")
        assertEquals(listOf("close"), asked)
        rule.onNode(hasText("Decline") and hasClickAction()).performClick()
        assertEquals("decline ${d.INVITE}", asked.last())
    }

    /** In the most challenges a user can be in, Start waits and says why before it is tapped. */
    @Test fun atTheLimitStartSaysWhyBeforeTheTap() {
        val open = (1..MAX_OPEN).map { d.challenge("c$it", "Ben", ChallengeKind.Days, d.today, 1, 2, if (it % 2 == 0) ChallengeState.Running else ChallengeState.Upcoming) }
        sheet(ChallengeAsk.Start(), ui = ChallengesUi(list = open))
        tap("Ben")
        shows("You are in 10 challenges that have not ended. Leave one first.")
        rule.onNode(hasText("Start") and hasClickAction()).assertIsNotEnabled()
    }

    @Test fun belowTheLimitEndedAndInvitedOnesDoNotCount() {
        val list = (1..MAX_OPEN - 1).map { d.challenge("c$it", "Ben", ChallengeKind.Days, d.today, 1, 2, ChallengeState.Running) } +
            d.challenge("e", "Ben", ChallengeKind.Days, d.today, 1, 2, ChallengeState.Ended) + d.challenge("i", "Ben", ChallengeKind.Days, d.today, 1, 2, ChallengeState.Invited)
        sheet(ChallengeAsk.Start(), ui = ChallengesUi(list = list))
        tap("Ben")
        hides("Leave one first")
        rule.onNode(hasText("Start") and hasClickAction()).assertIsEnabled()
    }

    @Test fun joiningShowsWhatOthersWillSee() {
        sheet(ChallengeAsk.Join(d.invite))
        shows("Join Ada's challenge?")
        shows("Squat strength gain, 2 weeks, Dec 1 – 14. Everyone in the challenge sees your name and whether you have logged this lift. They also see how much your estimated 1RM rises.")
        rule.onNode(hasText("Join") and hasClickAction()).performClick()
        assertEquals("join ${d.INVITE}", asked.last())
    }

    @Test fun leavingAndCallingOff() {
        var ask by mutableStateOf<ChallengeAsk>(ChallengeAsk.Leave(d.days))
        rule.setContent { GzTheme(Palettes.light) { SheetHost(ask) } }
        shows("Leave this challenge?")
        rule.onNode(hasText("Leave") and hasClickAction()).performClick()
        assertEquals("leave ${d.DAYS}", asked.last())
        // The starter, before joining closes (the real clock, so a start in three days).
        ask = ChallengeAsk.Leave(d.challenge(d.SOON, "Sam", ChallengeKind.Days, LocalDate.now(d.zone).plusDays(3), 1, 2, ChallengeState.Upcoming))
        rule.waitForIdle()
        shows("Call off this challenge?")
        rule.onNode(hasText("Call off") and hasClickAction()).performClick()
        assertEquals("leave ${d.SOON}", asked.last())
    }

    @Test fun theTabBarDotMarksSocial() {
        var dot by mutableStateOf<Tab?>(Tab.Social)
        rule.setContent { GzTheme(Palettes.light) { TabBar(Tab.Exercises, dot = { dot }) {} } }
        fun dots() = rule.onAllNodesWithContentDescription("New", useUnmergedTree = true).fetchSemanticsNodes()
        assertTrue(dots().isNotEmpty())
        val social = rule.onAllNodesWithText("Social").fetchSemanticsNodes().first().boundsInRoot
        assertTrue(dots().all { it.boundsInRoot.center.x in social.left..social.right })
        dot = null
        rule.waitForIdle()
        assertTrue(dots().isEmpty())
    }
}
