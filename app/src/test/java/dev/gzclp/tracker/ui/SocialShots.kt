package dev.gzclp.tracker.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.ui.Type.tabular
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.util.TimeZone
import kotlin.math.ceil
import kotlin.math.floor

/**
 * The Social tab, a friend's page and Social's sheets in every state, and the three ways of drawing the comparison, in the
 * Performance look and Liquid Glass, light and dark: `./gradlew recordRoborazziDebug --tests '*Social*Shots' -PgzclpShots=<absolute dir>`
 * writes them to `<absolute dir>/social`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class SocialShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "social").apply { mkdirs() }
    private val looks = listOf(Palettes.light, Palettes.dark, Palettes.light.glassed, Palettes.dark.glassed)
    private var look by mutableStateOf(Palettes.light)

    @Before fun zone() = TimeZone.setDefault(TimeZone.getTimeZone(SocialDemo.zone))

    private fun show(content: @Composable () -> Unit) {
        rule.setContent { GzTheme(look) { Box(Modifier.fillMaxSize().background(LocalPalette.current.bg)) { content() } } }
    }

    private fun each(name: String, which: List<Palette> = looks) {
        for (p in which) {
            look = p
            rule.waitForIdle()
            rule.onRoot().captureRoboImage(File(out, "${p.id}-$name.png").path)
        }
    }

    /** The comparison three ways, from the same rows: A split bars (built), B paired dots on one scale, C each lift over time. */
    @Test fun charts() {
        val list = matchups(SocialDemo.mine, SocialDemo.ben)
        var variant by mutableStateOf("a")
        show {
            Column(Modifier.fillMaxWidth().wrapContentHeight().padding(Space.lg)) {
                Txt(score(list) + "  " + leadSentence(list, "Ben"), Type.headline)
                GroupHeader("Best estimated one-rep max, lb")
                when (variant) {
                    "a" -> LeadBars(list, "Ben", null, {}) {}
                    "b" -> PairedDots(list, "Ben")
                    else -> OverTime(list)
                }
            }
        }
        for (v in listOf("a", "b", "c")) {
            variant = v
            each("chart-$v", listOf(Palettes.light, Palettes.dark))
        }
    }

    /** Leads too small to see in a bar: 315 against 295 lb, a 1 lb lead each way, and a tie. */
    @Test fun smallLeads() {
        val list = listOf(Matchup("squat", "Squat", 315, 295), Matchup("bench", "Bench press", 225, 226), Matchup("deadlift", "Deadlift", 406, 405), Matchup("row", "Barbell row", 185, 185))
        show {
            Column(Modifier.fillMaxWidth().wrapContentHeight().padding(Space.lg)) {
                GroupHeader("Best estimated one-rep max, lb")
                LeadBars(list, "Ben", null, {}) {}
            }
        }
        each("chart-small-leads")
    }

    /** Names in a right-to-left script among left-to-right ones: a request, a friend and the friend's own page. */
    @Test fun rtlNames() {
        val ui = SocialDemo.ui.copy(
            circle = SocialDemo.circle.copy(
                friends = SocialDemo.circle.friends + dev.gzclp.tracker.account.Person(SocialDemo.BEN + "r", "שרה כהן"),
                incoming = SocialDemo.circle.incoming + dev.gzclp.tracker.account.Person(SocialDemo.JO + "r", "محمد علي"),
            ),
        )
        var friend by mutableStateOf(false)
        val hebrew = withBen.copy(circle = SocialDemo.circle.copy(friends = listOf(dev.gzclp.tracker.account.Person(SocialDemo.BEN, "שרה כהן"))))
        show { if (friend) Friend(hebrew) else Tab(SocialDemo.account, ui) }
        each("tab-rtl")
        rule.onAllNodesWithText("Friends").onFirst().performScrollTo()
        each("tab-rtl-friends")
        friend = true
        each("friend-rtl")
    }

    @Composable
    private fun Tab(account: AccountUi, ui: SocialUi) = SocialScreen(account, ui, SocialDemo.today, {}, {}, {}, {}, {}, {}, {})

    @Test fun tab() {
        val a = SocialDemo.account
        val ui = SocialDemo.ui
        val states = listOf(
            "signed-out" to (AccountUi() to SocialUi()),
            "signing-in" to (AccountUi(busy = AccountBusy.SigningIn) to SocialUi()),
            "sign-in-failed" to (AccountUi(notice = "No connection, so you are not signed in.") to SocialUi()),
            "loading" to (a to SocialUi(loading = true)),
            "offline" to (a to SocialUi(problem = SocialProblem.Offline)),
            "paused" to (a to SocialUi(problem = SocialProblem.Unavailable)),
            "expired" to (a.copy(backup = BackupState.Expired) to SocialUi(problem = SocialProblem.Expired)),
            "name" to (a to SocialUi(circle = dev.gzclp.tracker.account.Circle())),
            "name-saving" to (a to SocialUi(circle = dev.gzclp.tracker.account.Circle(), busy = SocialBusy.Saving)),
            "no-friends" to (a to SocialUi(circle = dev.gzclp.tracker.account.Circle("Sam", "7K3M9QAZ"))),
            "friends" to (a to ui),
            "no-sessions" to (a to ui.copy(feed = emptyList(), circle = ui.circle!!.copy(incoming = emptyList(), outgoing = emptyList()))),
            "offline-stale" to (a to ui.copy(problem = SocialProblem.Offline)),
            "accepting" to (a to ui.copy(busy = SocialBusy.Accepting, about = SocialDemo.JO)),
            "notice" to (a to ui.copy(notice = "No connection, so nothing changed.")),
        )
        var state by mutableStateOf(states.first().second)
        show { Tab(state.first, state.second) }
        for ((name, s) in states) {
            state = s
            each("tab-$name")
        }
    }

    /** Why friends may not see new sessions: the line under You, scrolled into view. */
    @Test fun tabSharingLine() {
        val ui = SocialDemo.ui.copy(feed = emptyList(), circle = SocialDemo.circle.copy(incoming = emptyList(), outgoing = emptyList()))
        val states = listOf("sharing-off" to SocialDemo.account.copy(backup = BackupState.Off), "lifts-full" to SocialDemo.account.copy(liftsFull = true))
        var account by mutableStateOf(states.first().second)
        show { Tab(account, ui) }
        for ((name, a) in states) {
            account = a
            rule.onAllNodesWithText(sharingLine(a)!!).onFirst().performScrollTo()
            each("tab-$name")
        }
    }

    /** The whole page with friends, requests both ways and the feed, top to bottom. */
    @Config(qualifiers = "w411dp-h3000dp-420dpi")
    @Test fun tabWhole() {
        show { Tab(SocialDemo.account, SocialDemo.ui) }
        each("tab-whole")
    }

    @Composable
    private fun Friend(ui: SocialUi, mine: List<dev.gzclp.tracker.account.LiftRow> = SocialDemo.mine, account: AccountUi = SocialDemo.account) =
        FriendScreen(account, ui, SocialDemo.BEN, mine, SocialDemo.today, SocialDemo.zone, {}, {}, {}, {})

    private val withBen get() = SocialDemo.ui.copy(friendId = SocialDemo.BEN, friendLifts = SocialDemo.ben)

    @Test fun friend() {
        val states = listOf(
            "loading" to SocialDemo.ui.copy(friendId = SocialDemo.BEN),
            "offline" to SocialDemo.ui.copy(friendId = SocialDemo.BEN, friendProblem = SocialProblem.Offline),
            "cold-loading" to SocialUi(friendId = SocialDemo.BEN, loading = true),
            "gone" to SocialDemo.ui.copy(circle = SocialDemo.circle.copy(friends = SocialDemo.circle.friends.filter { it.id != SocialDemo.BEN })),
            "compare" to withBen,
        )
        var state by mutableStateOf(states.first().second)
        show { Friend(state) }
        for ((name, s) in states) {
            state = s
            each("friend-$name")
        }
    }

    @Test fun friendNothingInCommon() {
        show { Friend(withBen, mine = emptyList()) }
        each("friend-nothing-in-common")
    }

    @Config(qualifiers = "w411dp-h3000dp-420dpi")
    @Test fun friendWhole() {
        show { Friend(withBen) }
        each("friend-whole")
    }

    @Test fun friendTrend() {
        show { Friend(withBen) }
        rule.onAllNodesWithText("Bench press").onFirst().performClick()
        each("friend-trend")
    }

    /** A friend who sends the worst the server lets through, beside the user's own longest names, on a narrow phone. */
    @Config(qualifiers = "w360dp-h2200dp-420dpi")
    @Test fun friendWorst() {
        val ui = SocialDemo.ui.copy(
            circle = SocialDemo.circle.copy(friends = listOf(dev.gzclp.tracker.account.Person(SocialDemo.BEN, SocialDemo.WORST_NAME))),
            friendId = SocialDemo.BEN, friendLifts = SocialDemo.worst,
        )
        show { Friend(ui, SocialDemo.worstMine) }
        each("friend-worst")
    }

    @Config(qualifiers = "w360dp-h2200dp-420dpi")
    @Test fun tabWorst() {
        val ui = SocialDemo.ui.copy(
            circle = SocialDemo.circle.copy(friends = SocialDemo.circle.friends + dev.gzclp.tracker.account.Person(SocialDemo.BEN + "x", SocialDemo.WORST_NAME)),
            // Newest, so the long name and the 9,000 lb squat lead the feed.
            feed = SocialDemo.worst.takeLast(8).map { it.copy(user = SocialDemo.BEN + "x", startedAt = SocialDemo.feed.first().startedAt.plusHours(3)) } + SocialDemo.feed,
        )
        show { Tab(SocialDemo.account, ui) }
        each("tab-worst")
    }

    /** More friends than a page: the list ends in Show more above Add a friend. */
    @Test fun tabManyFriends() {
        val many = (1..FRIENDS_PAGE + 3).map { dev.gzclp.tracker.account.Person("f$it", "Friend $it") }
        show { Tab(SocialDemo.account, SocialDemo.ui.copy(circle = SocialDemo.circle.copy(friends = many))) }
        rule.onAllNodesWithText("Add a friend").onFirst().performScrollTo()
        each("tab-many-friends")
    }

    @Test fun sheets() {
        val jo = SocialDemo.circle.incoming[0]
        val chris = SocialDemo.circle.incoming[1]
        val ben = SocialDemo.circle.friends[1]
        val add = SocialAsk.Add()
        val states = listOf(
            "add" to (add to SocialUi()),
            "rename" to (SocialAsk.Rename("Sam") to SocialUi()),
            "accept" to (SocialAsk.Accept(jo) to SocialUi()),
            "accept-long" to (SocialAsk.Accept(chris) to SocialUi()),
            "remove" to (SocialAsk.Remove(ben) to SocialUi()),
            "decline" to (SocialAsk.Decline(jo) to SocialUi()),
        )
        var state by mutableStateOf(states.first().second)
        show {
            Tab(SocialDemo.account, SocialDemo.ui)
            Sheet(true, {}) { SocialSheetContent(state.first, state.second, {}, {}, {}, {}, {}) }
        }
        for ((name, s) in states) {
            state = s
            each("sheet-$name")
        }
    }

    /** A code typed as a friend reads it out, then sent, then not found: the field keeps what was typed throughout. */
    @Test fun sheetCodeTyped() {
        var ui by mutableStateOf(SocialUi())
        // One ask for the sheet's whole life, as the app keeps it; a new one is a new sheet with an empty field.
        val add = SocialAsk.Add()
        show {
            Tab(SocialDemo.account, SocialDemo.ui)
            Sheet(true, {}) { SocialSheetContent(add, ui, {}, {}, {}, {}, {}) }
        }
        rule.onNodeWithContentDescription("Friend code").performTextInput("r4tw 8xq3")
        each("sheet-add-typed")
        ui = SocialUi(busy = SocialBusy.Sending)
        each("sheet-add-sending")
        ui = SocialUi(notice = "No one has that code. Check it with your friend.")
        each("sheet-add-not-found")
    }

    /** B: both bests as dots on one lb scale, joined by a line, the lead at the end. */
    @Composable
    private fun PairedDots(list: List<Matchup>, them: String) {
        val p = LocalPalette.current
        val tm = rememberTextMeasurer()
        val lo = floor(list.minOf { minOf(it.mine, it.theirs) } / 50f) * 50
        val hi = ceil(list.maxOf { maxOf(it.mine, it.theirs) } / 50f) * 50
        Group {
            Row(Modifier.padding(horizontal = Space.lg, vertical = Space.md), verticalAlignment = Alignment.CenterVertically) {
                Canvas(Modifier.width(8.dp).height(8.dp)) { drawCircle(p.accent) }
                Txt(" You   ", Type.footnote, color = p.fg2)
                Canvas(Modifier.width(8.dp).height(8.dp)) { drawCircle(p.fg2) }
                Txt(" $them", Type.footnote, color = p.fg2)
                Spacer(Modifier.weight(1f))
                Txt("${lo.toInt()}–${hi.toInt()} lb", Type.footnote, color = p.fg2)
            }
            list.forEach { m ->
                GroupRow(first = false) {
                    Column(Modifier.weight(1f)) {
                        Txt(m.name, Type.body)
                        Canvas(Modifier.fillMaxWidth().height(28.dp)) {
                            fun x(v: Int) = 6.dp.toPx() + (size.width - 12.dp.toPx()) * (v - lo) / (hi - lo)
                            val y = 8.dp.toPx()
                            drawLine(p.separator, Offset(0f, y), Offset(size.width, y), 1.dp.toPx())
                            drawLine(p.fg3, Offset(x(m.mine), y), Offset(x(m.theirs), y), 2.dp.toPx())
                            drawCircle(p.fg2, 5.dp.toPx(), Offset(x(m.theirs), y))
                            drawCircle(p.accent, 5.dp.toPx(), Offset(x(m.mine), y))
                            label(tm, "${m.mine}", Offset(x(m.mine), y + 8.dp.toPx()), p.fg, alignX = 0.5f)
                            label(tm, "${m.theirs}", Offset(x(m.theirs), y + 8.dp.toPx()), p.fg2, alignX = 0.5f)
                        }
                    }
                    Txt(if (m.margin > 0) "+${m.margin}" else "−${-m.margin}", Type.subhead.tabular(), Modifier.width(56.dp), align = TextAlign.End)
                }
            }
        }
    }

    /** C: each shared lift's best a week, both people, one small chart a lift. */
    @Composable
    private fun OverTime(list: List<Matchup>) {
        val p = LocalPalette.current
        Group {
            list.take(3).forEachIndexed { i, m ->
                GroupRow(first = i == 0) {
                    Column(Modifier.weight(1f)) {
                        Row {
                            Txt(m.name, Type.body, Modifier.weight(1f))
                            Txt(if (m.margin > 0) "+${m.margin} lb" else "−${-m.margin} lb", Type.subhead.tabular())
                        }
                        val (a, b) = trend(m.exercise, SocialDemo.mine, SocialDemo.ben, SocialDemo.zone)
                        LineChart(listOf(a to p.accent, b to p.fg2), listOf("You", "Ben"), title = "Bench press")
                    }
                }
            }
        }
    }
}

/** The five tabs at 150% text on a narrow phone: every label whole, all one size. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w360dp-h200dp-420dpi")
class SocialTabBarShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "social").apply { mkdirs() }

    @Test fun narrowLargeText() {
        org.robolectric.RuntimeEnvironment.setFontScale(1.5f)
        var look by mutableStateOf(Palettes.light)
        rule.setContent { GzTheme(look) { Box(Modifier.fillMaxSize().background(LocalPalette.current.bg), contentAlignment = Alignment.BottomCenter) { TabBar(Tab.Social) {} } } }
        for (p in listOf(Palettes.light, Palettes.dark, Palettes.light.glassed, Palettes.dark.glassed)) {
            look = p
            rule.waitForIdle()
            rule.onRoot().captureRoboImage(File(out, "${p.id}-tabbar-360dp-150.png").path)
        }
    }
}
