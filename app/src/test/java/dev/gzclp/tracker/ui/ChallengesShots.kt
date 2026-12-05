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
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.github.takahirom.roborazzi.captureRoboImage
import dev.gzclp.tracker.account.Challenge
import dev.gzclp.tracker.account.ChallengesModel
import dev.gzclp.tracker.account.ChallengeKind
import dev.gzclp.tracker.account.ChallengeState
import dev.gzclp.tracker.account.Person
import dev.gzclp.tracker.account.Standing
import dev.gzclp.tracker.ui.Type.tabular
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.ZoneId
import java.util.TimeZone

/**
 * Challenges on the Social tab, a challenge's page and the challenge sheets in every state, and three ways of drawing the board, in
 * the Performance look and Liquid Glass, light and dark: `./gradlew recordRoborazziDebug --tests '*ChallengesShots' -PgzclpShots=<absolute dir>`
 * writes them to `<absolute dir>/challenges`.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-420dpi")
class ChallengesShots {
    @get:Rule(order = 0) val activity = ComposeActivity()
    @get:Rule(order = 1) val rule = createComposeRule()
    private val out = File(System.getProperty("gzclp.shots") ?: "build/shots", "challenges").apply { mkdirs() }
    private val looks = listOf(Palettes.light, Palettes.dark, Palettes.light.glassed, Palettes.dark.glassed)
    private var look by mutableStateOf(Palettes.light)
    private val d = ChallengesDemo

    @Before fun zone() = TimeZone.setDefault(TimeZone.getTimeZone(d.zone))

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

    /** The board three ways, from the same rows: A place, name and score (built), B a bar a member, C the gap to the leader. */
    @Test fun boards() {
        var variant by mutableStateOf("a")
        var which by mutableStateOf(d.DAYS)
        show {
            val c = d.list.first { it.id == which }
            val board = d.boards.getValue(which)
            Column(Modifier.fillMaxWidth().wrapContentHeight().padding(Space.lg)) {
                Txt(plainTitle(c), Type.title2)
                Spacer(Modifier.height(Space.xs))
                Txt(boardSentence(c, board, d.now)!!, Type.headline)
                Txt(status(c, d.now), Type.footnote, color = LocalPalette.current.fg2)
                GroupHeader("Board")
                when (variant) {
                    "a" -> Board(c.kind, board)
                    "b" -> Bars(c, board)
                    else -> Gaps(c, board)
                }
            }
        }
        for (w in listOf(d.DAYS, d.BENCH)) for (v in listOf("a", "b", "c")) {
            which = w
            variant = v
            each("board-$v-${if (w == d.DAYS) "days" else "strength"}", listOf(Palettes.light, Palettes.dark))
        }
    }

    private fun plainTitle(c: Challenge) = challengeTitle(c)

    @Composable
    private fun Tab(ui: ChallengesUi, account: AccountUi = SocialDemo.account, social: SocialUi = SocialDemo.ui) =
        SocialScreen(account, social, SocialDemo.today, {}, {}, {}, {}, {}, {}, {}, {}) { circle ->
            ChallengesSection(ui, circle.friends, d.now, {}, {}, {}, {})
        }

    /** The Social tab scrolled to Challenges, in each state. */
    @Test fun tab() {
        val states = listOf(
            "list" to d.ui,
            "loading" to ChallengesUi(loading = true),
            "offline" to ChallengesUi(problem = SocialProblem.Offline),
            "paused" to ChallengesUi(problem = SocialProblem.Unavailable),
            "none" to ChallengesUi(list = emptyList()),
            "joining" to d.ui.copy(busy = ChallengeBusy.Joining, about = d.INVITE),
            "notice" to d.ui.copy(list = d.list.filterNot { it.id == d.INVITE }, notice = ChallengesModel.refusal(dev.gzclp.tracker.account.Refusal.NotInvited)),
        )
        var state by mutableStateOf(states.first().second)
        show { Tab(state) }
        for ((name, s) in states) {
            state = s
            rule.waitForIdle()
            rule.onAllNodesWithText("Challenges").onFirst().performScrollTo()
            each("tab-$name")
        }
    }

    @Test fun tabNoFriends() {
        val social = SocialDemo.ui.copy(circle = SocialDemo.circle.copy(friends = emptyList(), incoming = emptyList(), outgoing = emptyList()), feed = emptyList())
        show { Tab(ChallengesUi(list = emptyList()), social = social) }
        rule.onAllNodesWithText("Challenges").onFirst().performScrollTo()
        each("tab-no-friends")
    }

    /** The whole Social tab, top to bottom, challenges after the requests. */
    @Config(qualifiers = "w411dp-h3200dp-420dpi")
    @Test fun tabWhole() {
        show { Tab(d.ui) }
        each("tab-whole")
    }

    @Composable
    private fun Page(ui: ChallengesUi, id: String, account: AccountUi = SocialDemo.account, zone: ZoneId = d.zone) =
        ChallengeScreen(account, ui, id, d.mine, d.now, zone, {}, {}, {}, {})

    @Test fun page() {
        val unranked = d.boards.getValue(d.BENCH).map { if (it.me) it.copy(score = null, place = null) else if (it.score == null) it else it.copy(place = it.place!! - 1) }
            .sortedBy { it.place ?: 99 }
        val upcomingNoBase = d.invite.copy(state = ChallengeState.Upcoming)
        val states = listOf(
            "days" to Triple(d.page(d.DAYS), d.DAYS, d.zone),
            "strength" to Triple(d.page(d.BENCH), d.BENCH, d.zone),
            "unranked" to Triple(d.ui.copy(boardId = d.BENCH, board = unranked), d.BENCH, d.zone),
            "upcoming" to Triple(d.page(d.SOON), d.SOON, d.zone),
            "upcoming-no-baseline" to Triple(
                ChallengesUi(list = listOf(upcomingNoBase), boardId = upcomingNoBase.id, board = listOf(Standing("Ada", 0.0, 1, false), Standing("Sam", null, null, true))),
                upcomingNoBase.id, d.zone,
            ),
            "ended" to Triple(d.page(d.DEADLIFT), d.DEADLIFT, d.zone),
            "called-off" to Triple(d.page(d.OFF), d.OFF, d.zone),
            "other-zone" to Triple(d.page(d.DAYS), d.DAYS, ZoneId.of("Europe/London")),
            "not-sent" to Triple(d.ui.copy(boardId = d.DAYS, board = d.notSent), d.DAYS, d.zone),
            "leaving" to Triple(d.page(d.DAYS).copy(busy = ChallengeBusy.Leaving, about = d.DAYS), d.DAYS, d.zone),
            "loading" to Triple(d.ui.copy(boardId = d.DAYS), d.DAYS, d.zone),
            "offline" to Triple(d.ui.copy(boardId = d.DAYS, boardProblem = SocialProblem.Offline), d.DAYS, d.zone),
            "paused" to Triple(d.ui.copy(boardId = d.DAYS, boardProblem = SocialProblem.Unavailable), d.DAYS, d.zone),
            "stale" to Triple(d.page(d.DAYS).copy(boardProblem = SocialProblem.Offline), d.DAYS, d.zone),
            "expired" to Triple(ChallengesUi(problem = SocialProblem.Expired), d.DAYS, d.zone),
            "gone" to Triple(d.ui.copy(list = d.list.filter { it.id != d.DAYS }), d.DAYS, d.zone),
        )
        var state by mutableStateOf(states.first().second)
        show { Page(state.first, state.second, zone = state.third) }
        for ((name, s) in states) {
            state = s
            each("page-$name")
        }
    }

    /** The days strip and board at their fullest: four weeks, twenty in, long names and a tie for first. */
    @Config(qualifiers = "w360dp-h2400dp-420dpi")
    @Test fun pageCrowd() {
        val (c, board) = d.crowd
        show { Page(ChallengesUi(list = listOf(c), boardId = c.id, board = board), c.id) }
        each("page-crowd")
    }

    /** Four lead the user, tied, one with a long name and one in a right-to-left script. */
    @Test fun pageLeaders() {
        val board = listOf("Aleksandra Wiśniewska-Kowalczyk", "Ben", "שרה כהן", "Ada").map { Standing(it, 6.0, 1, false) } + Standing("Sam", 4.0, 5, true)
        show { Page(d.ui.copy(boardId = d.DAYS, board = board), d.DAYS) }
        each("page-leaders")
    }

    /** A page scrolled to its end: the days strip's note, Leave and its footnote. */
    @Test fun pageEnd() {
        show { Page(d.page(d.DAYS), d.DAYS) }
        rule.onAllNodesWithText("Leave challenge").onFirst().performScrollTo()
        each("page-days-end")
    }

    @Test fun sheets() {
        // One sheet, so a change of look keeps what was chosen in it.
        val start = ChallengeAsk.Start()
        val states = listOf(
            "start" to (start to ChallengesUi()),
            "start-refused" to (start to ChallengesUi(notice = ChallengesModel.refusal(dev.gzclp.tracker.account.Refusal.TooManyChallenges))),
            "join" to (ChallengeAsk.Join(d.invite) to ChallengesUi()),
            "leave" to (ChallengeAsk.Leave(d.days) to ChallengesUi()),
            "decline" to (ChallengeAsk.Decline(d.invite) to ChallengesUi()),
            "start-at-limit" to (start to ChallengesUi(list = (1..MAX_OPEN).map { d.challenge("c$it", "Ben", ChallengeKind.Days, d.today, 1, 2, ChallengeState.Running) })),
        )
        var state by mutableStateOf(states.first().second)
        show {
            Tab(d.ui)
            Sheet(true, {}) { ChallengeSheetContent(state.first, state.second, SocialDemo.circle.friends, d.mine, d.today, {}, { _, _, _, _, _ -> }, {}, {}) }
        }
        for ((name, s) in states) {
            state = s
            each("sheet-$name")
            // Refused after Ben was chosen, as it would be.
            if (name == "start") rule.onAllNodesWithText("Ben").let { it[it.fetchSemanticsNodes().size - 1] }.performClickSafely()
        }
    }

    /** The start sheet filled in for strength gain: a lift, four weeks from Wednesday, two friends. */
    @Test fun sheetStrength() {
        val start = ChallengeAsk.Start()
        show {
            Tab(d.ui)
            Sheet(true, {}) { ChallengeSheetContent(start, ChallengesUi(), SocialDemo.circle.friends, d.mine, d.today, {}, { _, _, _, _, _ -> }, {}, {}) }
        }
        rule.onAllNodesWithText("Strength gain").onFirst().performClickSafely()
        rule.onAllNodesWithText("Deadlift").let { it[it.fetchSemanticsNodes().size - 1] }.performClickSafely()
        rule.onAllNodesWithText("4 weeks").onFirst().performClickSafely()
        repeat(2) { rule.onNode(androidx.compose.ui.test.hasContentDescription("Start a day later")).performClickSafely() }
        for (name in listOf("Ada", "Ben")) rule.onAllNodesWithText(name).let { it[it.fetchSemanticsNodes().size - 1] }.performClickSafely()
        each("sheet-start-strength")
    }

    /** The call-off question, for the starter before joining closes. */
    @Test fun sheetCallOff() {
        val c = d.challenge(d.SOON, "Sam", ChallengeKind.Days, java.time.LocalDate.now(d.zone).plusDays(3), 1, 2, ChallengeState.Upcoming)
        show {
            Page(d.page(d.SOON), d.SOON)
            Sheet(true, {}) { ChallengeSheetContent(ChallengeAsk.Leave(c), ChallengesUi(), emptyList(), d.mine, d.today, {}, { _, _, _, _, _ -> }, {}, {}) }
        }
        each("sheet-call-off")
    }

    /** A friend list longer than a challenge holds: the nineteenth chosen, the rest dimmed. */
    @Config(qualifiers = "w411dp-h2600dp-420dpi")
    @Test fun sheetFull() {
        val many = (1..22).map { Person("f$it", if (it == 3) SocialDemo.WORST_NAME else "Friend $it") }
        val start = ChallengeAsk.Start()
        show { Column { Sheet(true, {}) { ChallengeSheetContent(start, ChallengesUi(), many, d.mine, d.today, {}, { _, _, _, _, _ -> }, {}, {}) } } }
        for (i in 1..19) rule.onAllNodesWithText(many[i - 1].name).onFirst().performClickSafely()
        each("sheet-start-full")
    }

    private fun androidx.compose.ui.test.SemanticsNodeInteraction.performClickSafely() {
        runCatching { performScrollTo() }
        performClick()
        rule.waitForIdle()
    }

    /** B: a bar a member, as long as the score against the most possible so far (days) or the top score (strength). */
    @Composable
    private fun Bars(c: Challenge, board: List<Standing>) {
        val p = LocalPalette.current
        val most = if (c.kind == ChallengeKind.Days) (java.time.temporal.ChronoUnit.DAYS.between(c.startsOn, today(c, d.now)) + 1).toDouble()
        else board.mapNotNull { it.score }.maxOf { kotlin.math.abs(it) }
        Group {
            board.forEachIndexed { i, s ->
                GroupRow(first = i == 0) {
                    Column(Modifier.weight(1f)) {
                        Row {
                            Txt(if (s.me) "${s.name} (you)" else s.name, Type.body.let { if (s.me) it.copy(fontWeight = FontWeight.SemiBold) else it }, Modifier.weight(1f))
                            Txt(scoreText(c.kind, s.score), Type.body.tabular(), color = if (s.score == null) p.fg2 else p.fg)
                        }
                        Spacer(Modifier.height(Space.xs))
                        Canvas(Modifier.fillMaxWidth().height(6.dp)) {
                            drawRoundRect(p.separator, size = size, cornerRadius = CornerRadius(3.dp.toPx()))
                            val f = ((s.score ?: 0.0) / most).coerceIn(0.0, 1.0).toFloat()
                            if (f > 0) drawRoundRect(if (s.me) p.accent else p.fg2, Offset.Zero, Size(size.width * f, size.height), CornerRadius(3.dp.toPx()))
                        }
                    }
                }
            }
        }
    }

    /** C: place, name, and how far behind the leader each member is. */
    @Composable
    private fun Gaps(c: Challenge, board: List<Standing>) {
        val p = LocalPalette.current
        val top = board.firstOrNull { it.place == 1 }?.score
        Group {
            board.forEachIndexed { i, s ->
                GroupRow(first = i == 0) {
                    Txt(s.place?.toString() ?: "", Type.body.tabular(), Modifier.width(40.dp), if (s.me) p.accent else p.fg2)
                    Txt(if (s.me) "${s.name} (you)" else s.name, Type.body.let { if (s.me) it.copy(fontWeight = FontWeight.SemiBold) else it }, Modifier.weight(1f))
                    val gap = when {
                        s.score == null -> "No baseline"
                        s.place == 1 -> scoreText(c.kind, s.score)
                        c.kind == ChallengeKind.Days -> "−" + scoreText(c.kind, top!! - s.score)
                        else -> "−%.1f pts".format(java.util.Locale.US, top!! - s.score)
                    }
                    Txt(gap, Type.body.tabular(), Modifier.width(112.dp), if (s.place == 1) p.fg else p.fg2, align = TextAlign.End)
                }
            }
        }
    }
}
