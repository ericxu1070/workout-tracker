package dev.gzclp.tracker.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.account.AccountModel
import dev.gzclp.tracker.account.Challenge
import dev.gzclp.tracker.account.ChallengeKind
import dev.gzclp.tracker.account.ChallengeState
import dev.gzclp.tracker.account.ChallengesModel
import dev.gzclp.tracker.account.Refusal
import dev.gzclp.tracker.account.Circle
import dev.gzclp.tracker.account.LiftRow
import dev.gzclp.tracker.account.Lifts
import dev.gzclp.tracker.account.Person
import dev.gzclp.tracker.account.Standing
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.log.Kind
import dev.gzclp.tracker.log.Segment
import dev.gzclp.tracker.ui.Type.tabular
import java.time.Instant
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.TextStyle
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.abs

/** What a challenge request is doing; the control that started it waits meanwhile. */
enum class ChallengeBusy(val label: String) { Starting("Starting…"), Joining("Joining…"), Declining("Declining…"), Leaving("Leaving…") }

/** Challenges as the screens show them. */
data class ChallengesUi(
    /** Null until the first read finishes, so a slow read never shows as "no challenges". */
    val list: List<Challenge>? = null,
    val loading: Boolean = false,
    val problem: SocialProblem? = null,
    val busy: ChallengeBusy? = null,
    /** The challenge [busy] is about. */
    val about: String? = null,
    val notice: String? = null,
    /** The open page's challenge and its board, best first (null while it loads). */
    val boardId: String? = null,
    val board: List<Standing>? = null,
    val boardProblem: SocialProblem? = null,
    /** News (an invite, a start, an end) the user has not seen on Social: the tab's dot. */
    val unseen: Boolean = false,
)

/** The questions challenges ask in a sheet. [Start] is a class, so each opening starts afresh. */
sealed interface ChallengeAsk {
    class Start : ChallengeAsk
    data class Join(val challenge: Challenge) : ChallengeAsk
    data class Leave(val challenge: Challenge) : ChallengeAsk
    data class Decline(val challenge: Challenge) : ChallengeAsk
}

/** The most a starter can invite: 20 members, the starter included. */
const val MAX_INVITES = 19

/** The most challenges a user can be in that have not ended; the server refuses a start or a join past it. */
const val MAX_OPEN = 10

/** Whether [list] already holds [MAX_OPEN] challenges that have not ended, so a start would be refused. */
fun atLimit(list: List<Challenge>?) = list.orEmpty().count { it.state == ChallengeState.Running || it.state == ChallengeState.Upcoming } >= MAX_OPEN

/** How far ahead a challenge can start. */
const val MAX_DAYS_AHEAD = 30L

/** Days lifted, or strength gain on [lift]. */
fun kindName(kind: ChallengeKind) = if (kind == ChallengeKind.Days) "Days lifted" else "Strength gain"

/** The challenge's title: "Days lifted", or "Squat strength gain" with [lift] the lift's name as the user knows it. */
fun challengeTitle(c: Challenge, lift: String? = c.name) = if (c.kind == ChallengeKind.Days) "Days lifted" else "${iso(lift.orEmpty())} strength gain"

/** The lift's name as this phone's log has it, else as the starter's did: the two pair by id, and may be named differently. */
fun liftName(c: Challenge, mine: Map<String, String>) = c.exercise?.let { mine[it] } ?: c.name

/** `supabase/README.md`'s sentence before starting or joining: who sees what. */
fun challengeConsent(kind: ChallengeKind, lift: String?) =
    if (kind == ChallengeKind.Days) "Everyone in this challenge will see your name and, as it goes, the days you lift."
    else lift?.let { "Everyone in this challenge will see your name, whether you have done ${iso(it)} before, and, as it goes, how much your ${iso(it)} estimated one-rep max rises." }
        ?: "Everyone in this challenge will see your name, whether you have done the lift before, and, as it goes, how much your estimated one-rep max on it rises."

fun weeks(n: Int) = if (n == 1) "1 week" else "$n weeks"

private fun days(n: Long) = if (n == 1L) "1 day" else "$n days"

/** "Dec 1 – 14", or "Nov 28 – Dec 11" across a month. */
fun span(c: Challenge): String {
    val a = c.startsOn
    val b = c.lastDay
    return if (a.month == b.month && a.year == b.year) "${Fmt.shortDate(a)} – ${b.dayOfMonth}" else "${Fmt.shortDate(a)} – ${Fmt.shortDate(b)}"
}

/** Today in the challenge's zone, where its days run. */
fun today(c: Challenge, now: Instant): LocalDate = now.atZone(c.zone).toLocalDate()

/** Where the challenge stands, in a few words: when it starts, how long is left, or how it ended. */
fun status(c: Challenge, now: Instant): String {
    val today = today(c, now)
    return when {
        c.state == ChallengeState.CalledOff -> "Called off: fewer than 2 joined"
        c.state == ChallengeState.Ended || now >= c.endsAt -> "Ended ${Fmt.shortDate(c.lastDay)}"
        now < c.startsAt -> when (val n = ChronoUnit.DAYS.between(today, c.startsOn)) {
            0L, 1L -> "Starts tomorrow"
            else -> "Starts in $n days"
        }
        c.members < 2 && now < c.joinsClose -> "Called off at midnight unless a friend joins"
        else -> when (val n = ChronoUnit.DAYS.between(today, c.lastDay) + 1) {
            1L -> "Last day"
            else -> "${days(n)} left"
        }
    }
}

/** A challenge's line in the list: whose it is, then where it stands, so two of one kind tell apart. */
fun rowLine(c: Challenge, now: Instant) = (if (c.mine) "Yours, " else "From ${iso(c.starter)}, ") + status(c, now).replaceFirstChar { it.lowercase() }

/** An invite's line: who asked, how long, and from when. */
fun inviteLine(c: Challenge, now: Instant): String {
    val start = Fmt.day(c.startsOn, today(c, now)).let { if (it == "Today" || it == "Tomorrow") it.lowercase() else it }
    return "From ${iso(c.starter)}, ${weeks(c.weeks)}, starts $start"
}

/** A score as the board writes it: "3 days", "+5.0%", "−2.5%", or "No baseline". */
fun scoreText(kind: ChallengeKind, score: Double?): String = when {
    score == null -> "No baseline"
    kind == ChallengeKind.Days -> days(score.toLong())
    else -> (if (score > 0) "+" else if (score < 0) "−" else "") + "%.1f%%".format(Locale.US, abs(score))
}

/** "Ben", "Ben and Rae", "Ben, Rae and Zoe". */
private fun names(list: List<String>) = list.map(::iso).let { if (it.size <= 1) it.joinToString("") else it.dropLast(1).joinToString(", ") + " and " + it.last() }

/** The board's answer in one sentence: who won, or who leads and by how much. Null when there is nothing to rank yet. */
fun boardSentence(c: Challenge, board: List<Standing>, now: Instant): String? {
    val me = board.firstOrNull { it.me }
    val first = board.filter { it.place == 1 }
    val over = c.state == ChallengeState.Ended || now >= c.endsAt
    if (first.isEmpty()) return null
    val others = first.filterNot { it.me }.map { it.name }
    if (me != null && me.place == null) return "You did no ${iso(c.name.orEmpty())} before the start to measure from, so you are not ranked."
    if (over) return when {
        me?.place == 1 && others.isEmpty() -> "You won."
        me?.place == 1 -> "You and ${names(others)} tied for first."
        first.size == 1 -> "${iso(first.single().name)} won."
        else -> "${names(others)} tied for first."
    }
    val second = board.filter { it.score != null }.map { it.score!! }.distinct().getOrNull(1)
    fun by(a: Double, b: Double) = if (c.kind == ChallengeKind.Days) "by ${days((a - b).toLong())}" else "${scoreText(c.kind, a)} to ${scoreText(c.kind, b)}"
    return when {
        me == null -> null
        me.place == 1 && others.isEmpty() -> if (second == null) "You lead." else "You lead ${by(me.score!!, second)}".let { if (c.kind == ChallengeKind.Days) "$it." else "You lead, ${by(me.score!!, second)}." }
        me.place == 1 -> "You're tied for first with ${names(others)}."
        first.size == 1 -> "${iso(first.single().name)} leads you ".let { if (c.kind == ChallengeKind.Days) it + by(first.single().score!!, me.score!!) + "." else "${iso(first.single().name)} leads you, ${by(first.single().score!!, me.score!!)}." }
        else -> "${names(first.map { it.name })} lead you".let { if (c.kind == ChallengeKind.Days) "$it ${by(first[0].score!!, me.score!!)}." else "$it, ${by(first[0].score!!, me.score!!)}." }
    }
}

/** The dates in [c]'s zone on which [rows] hold a session, with each date's lifting time, up to [until]. */
fun liftedDays(c: Challenge, rows: List<LiftRow>, until: LocalDate): Map<LocalDate, Long> =
    rows.distinctBy { it.session }.map { it.startedAt.atZoneSameInstant(c.zone).toLocalDate() to it.durationSec }
        .filter { (d, _) -> d >= c.startsOn && d <= minOf(c.lastDay, until) }
        .groupBy({ it.first }, { it.second }).mapValues { (_, v) -> v.sum() }

/** The zone's name for a sentence: "Pacific Time". */
fun zoneName(z: ZoneId): String = z.getDisplayName(TextStyle.FULL, Locale.US)

private fun problemLine(problem: SocialProblem?, stale: Boolean): String = when {
    problem == SocialProblem.Offline -> if (stale) "No connection, so this may be out of date." else "No connection, so challenges could not load."
    else -> if (stale) "The server did not answer, so this may be out of date." else "The server did not answer, so challenges could not load."
}

/** Invites first, then running, upcoming and finished ones; the server's order (newest start first) within each. */
private fun ordered(list: List<Challenge>) = list.sortedBy {
    when (it.state) {
        ChallengeState.Invited -> 0
        ChallengeState.Running -> 1
        ChallengeState.Upcoming -> 2
        ChallengeState.Ended -> 3
        ChallengeState.CalledOff -> 4
    }
}

/**
 * Challenges on the Social tab, under the requests: invites with Decline and Join, each challenge the user is in, and Start a challenge.
 * The list is read while the tab shows, and what it holds then is news seen, which clears the tab's dot.
 */
@Composable
fun ColumnScope.ChallengesSection(
    ui: ChallengesUi, friends: List<Person>, now: Instant,
    onLoad: () -> Unit, onSeen: () -> Unit, onOpen: (String) -> Unit, onAsk: (ChallengeAsk) -> Unit,
) {
    val p = LocalPalette.current
    val shown = LocalTabShown.current.value
    LaunchedEffect(shown) { if (shown) onLoad() }
    LaunchedEffect(shown, ui.list) { if (shown) onSeen() }
    val list = ui.list
    GroupHeader("Challenges")
    if (list == null && ui.problem != null) {
        Group {
            GroupRow(first = true, onClick = onLoad) {
                Column(Modifier.weight(1f)) {
                    Txt("Try again", Type.body, color = p.accent)
                    Txt(problemLine(ui.problem, false), Type.footnote, color = p.fg2)
                }
            }
        }
        return
    }
    if (list == null) {
        GroupFooter("Loading challenges…", Modifier.padding(bottom = Space.sm))
        return
    }
    ui.notice?.let { Txt(it, Type.footnote, Modifier.padding(horizontal = Space.lg).padding(bottom = Space.sm), p.red) }
    Group {
        ordered(list).forEachIndexed { i, c ->
            val busy = ui.busy?.takeIf { ui.about == c.id }
            if (c.state == ChallengeState.Invited) {
                GroupRow(first = i == 0) {
                    Column(Modifier.weight(1f)) {
                        Txt(challengeTitle(c), Type.body)
                        Txt(inviteLine(c, now), Type.footnote, color = p.fg2)
                    }
                    Spacer(Modifier.width(Space.md))
                    if (busy != null) Txt(busy.label, Type.subhead, color = p.fg2) else {
                        SmallPill("Decline", { onAsk(ChallengeAsk.Decline(c)) })
                        Spacer(Modifier.width(Space.sm))
                        SmallPill("Join", { onAsk(ChallengeAsk.Join(c)) }, primary = true)
                    }
                }
            } else {
                GroupRow(first = i == 0, onClick = { onOpen(c.id) }) {
                    Column(Modifier.weight(1f)) {
                        Txt(challengeTitle(c), Type.body)
                        Txt(busy?.label ?: rowLine(c, now), Type.footnote, color = p.fg2)
                    }
                    Icon(Icons.chevronRight, p.fg3, 20.dp)
                }
            }
        }
        if (friends.isNotEmpty()) GroupRow(first = list.isEmpty(), onClick = { onAsk(ChallengeAsk.Start()) }) {
            Icon(Icons.plus, p.accent, 20.dp)
            Spacer(Modifier.width(Space.md))
            Txt("Start a challenge", Type.body, color = p.accent)
        }
    }
    if (list.isEmpty()) GroupFooter(
        if (friends.isEmpty()) "Add a friend to start a challenge: days lifted or strength gained, over 1, 2 or 4 weeks."
        else "Compete with friends over 1, 2 or 4 weeks, on days lifted or strength gained.",
    )
}

/** A challenge's page on the app's model; it reads the list and board itself, so it also works as the first screen shown. */
@Composable
fun ChallengePage(account: AccountModel, state: AppState, id: String, onBack: () -> Unit, onAsk: (ChallengeAsk) -> Unit, onSignIn: () -> Unit) {
    val mine = remember(state) { Lifts.rows(state, OffsetDateTime.now()) }
    val m = account.challenges
    ChallengeScreen(account.ui, m.ui, id, mine, Instant.now(), ZoneId.systemDefault(), onBack, { m.open(id) }, { m.clearNotice(); onAsk(it) }, onSignIn)
}

/** One challenge: the answer (place and who leads), the board, the user's own days for days lifted, and Leave. */
@Composable
fun ChallengeScreen(
    account: AccountUi, ui: ChallengesUi, id: String, mine: List<LiftRow>, now: Instant, phoneZone: ZoneId,
    onBack: () -> Unit, onLoad: () -> Unit, onAsk: (ChallengeAsk) -> Unit, onSignIn: () -> Unit,
) {
    val p = LocalPalette.current
    LaunchedEffect(id, account.signedIn) { if (account.signedIn) onLoad() }
    val c = ui.list?.firstOrNull { it.id == id }
    val board = ui.board?.takeIf { ui.boardId == id }
    val problem = if (ui.list == null) ui.problem else ui.boardProblem.takeIf { ui.boardId == id }
    val expired = account.backup == BackupState.Expired || problem == SocialProblem.Expired
    // Over a board already shown, the line says it may be out of date.
    val retry: @Composable (Boolean) -> Unit = { stale ->
        if (problem != null || expired) Problem(
            if (expired) "Signed out on the server. Sign in again to see challenges." else problemLine(problem, stale),
            expired, account.busy == AccountBusy.SigningIn, onSignIn, onLoad,
        )
    }
    ScreenFrame {
        NavRow(onBack)
        when {
            !account.signedIn || (ui.list != null && c == null) -> {
                Txt("Challenge over", Type.largeTitle)
                Spacer(Modifier.height(Space.sm))
                Txt("You are no longer in this challenge: it was called off, you left, or it ended more than 30 days ago.", Type.body, color = p.fg2)
            }
            c == null || (board == null && c.state != ChallengeState.CalledOff) -> {
                c?.let { Txt(challengeTitle(it, liftName(it, liftNames(mine))), Type.largeTitle) }
                if (problem != null || expired) retry(false)
                else {
                    Spacer(Modifier.height(Space.lg))
                    Txt("Loading the board…", Type.body, color = p.fg2)
                }
            }
            else -> Challenge(account, ui, c, board.orEmpty(), mine, now, phoneZone, onAsk) { retry(true) }
        }
    }
}

private fun liftNames(rows: List<LiftRow>) = rows.sortedBy { it.startedAt }.associate { it.exercise to it.name }

@Composable
private fun ColumnScope.Challenge(
    account: AccountUi, ui: ChallengesUi, c: Challenge, board: List<Standing>, mine: List<LiftRow>, now: Instant, phoneZone: ZoneId, onAsk: (ChallengeAsk) -> Unit,
    problem: @Composable () -> Unit,
) {
    val p = LocalPalette.current
    val lift = liftName(c, remember(mine) { liftNames(mine) })
    Txt(challengeTitle(c, lift), Type.largeTitle)
    Spacer(Modifier.height(Space.xs))
    Txt("${if (c.mine) "Your challenge" else "${iso(c.starter)}'s challenge"}, ${span(c)}", Type.body, color = p.fg2)
    problem()
    Spacer(Modifier.height(Space.xxl))
    val me = board.firstOrNull { it.me }
    val ranked = c.state == ChallengeState.Running || c.state == ChallengeState.Ended
    Row(verticalAlignment = Alignment.CenterVertically) {
        if (ranked && me?.place != null) {
            Txt(ordinal(me.place), Type.title1)
            Spacer(Modifier.width(Space.lg))
        }
        Column(Modifier.weight(1f)) {
            val sentence = if (ranked) boardSentence(c, board, now) else null
            Txt(sentence ?: status(c, now), Type.headline)
            if (sentence != null && c.state != ChallengeState.Ended) Txt(status(c, now), Type.footnote, color = p.fg2)
        }
    }
    ui.notice?.let {
        Spacer(Modifier.height(Space.sm))
        Txt(it, Type.footnote, color = p.red)
    }
    if (c.state != ChallengeState.CalledOff) {
        val started = now >= c.startsAt
        GroupHeader(if (c.state == ChallengeState.Ended) "Final board" else if (started) "Board" else "Joined")
        Board(c.kind, board, started)
        if (c.kind == ChallengeKind.Strength) GroupFooter(
            if (!started && me != null && me.score == null) "You have no ${iso(lift.orEmpty())} logged to measure from. Log one before ${Fmt.shortDate(c.startsOn)}, or you will not be ranked."
            else "Each score is how far the best estimated one-rep max of ${iso(lift.orEmpty())} rose over the best in the 14 days before the start.",
        )
    }
    if (c.kind == ChallengeKind.Days && now >= c.startsAt && c.state != ChallengeState.CalledOff) {
        val today = today(c, now)
        val lifted = remember(mine, c, today) { liftedDays(c, mine, today) }
        GroupHeader("Your days")
        DayStrip(c, lifted, today)
        val counted = me?.score?.toLong()
        if (counted != null && lifted.size.toLong() > counted) {
            val n = lifted.size - counted
            GroupFooter("${if (n == 1L) "1 of these days has" else "$n of these days have"} not reached the server yet, so the board does not count ${if (n == 1L) "it" else "them"}.")
        }
    }
    if (c.zone.rules.getOffset(now) != phoneZone.rules.getOffset(now)) GroupFooter("Days run from midnight to midnight in ${zoneName(c.zone)}, the starter's time zone.")
    sharingLine(account)?.let { GroupFooter(it) }
    Spacer(Modifier.height(Space.xxl))
    val cancels = c.mine && now < c.joinsClose
    Group {
        GroupRow(first = true, onClick = { onAsk(ChallengeAsk.Leave(c)) }.takeIf { ui.busy == null }) {
            Txt(ui.busy?.takeIf { ui.about == c.id }?.label ?: if (cancels) "Call off challenge" else "Leave challenge", Type.body, color = p.red)
        }
    }
    GroupFooter(leaveLine(c, cancels))
}

/** What leaving does: ends it for everyone (the starter, before joining closes), takes it off the list (called off), or leaves the board. */
private fun leaveLine(c: Challenge, cancels: Boolean) = when {
    cancels -> "It ends for everyone in it."
    c.state == ChallengeState.CalledOff -> "It goes from your challenges."
    else -> "You leave the board for good."
}

/** Width of the place column, so names line up whatever the place. */
private val PLACE = 40.dp

/**
 * The board: place, name and score in one row each, best first; the user's row in the accent and semibold. Members with no
 * baseline come last, unplaced. A tie shows the same place twice. Before the start it lists who joined, and only who has no baseline.
 */
@Composable
fun Board(kind: ChallengeKind, board: List<Standing>, started: Boolean = true) {
    val p = LocalPalette.current
    Group {
        board.forEachIndexed { i, s ->
            GroupRow(first = i == 0, inset = Space.lg + if (started) PLACE else 0.dp) {
                val style = Type.body.let { if (s.me) it.copy(fontWeight = FontWeight.SemiBold) else it }
                if (started) Txt(s.place?.toString() ?: "", Type.body.tabular(), Modifier.width(PLACE), if (s.me) p.accent else p.fg2, maxLines = 1)
                Txt(if (s.me) "${iso(s.name)} (you)" else s.name, style, Modifier.weight(1f), maxLines = 2)
                Spacer(Modifier.width(Space.md))
                if (started || s.score == null && kind == ChallengeKind.Strength) {
                    Txt(scoreText(kind, s.score), style.tabular(), color = if (s.score == null) p.fg2 else p.fg, maxLines = 1, align = TextAlign.End)
                }
            }
        }
    }
}

/**
 * The challenge's days as a calendar, a week to a row from its start date: each day the user lifted carries the lifting mark, and
 * today is ringed in the accent. Days after today are dimmed.
 */
@Composable
private fun DayStrip(c: Challenge, lifted: Map<LocalDate, Long>, today: LocalDate) {
    val p = LocalPalette.current
    Group {
        Column(Modifier.fillMaxWidth().padding(Space.md), verticalArrangement = Arrangement.spacedBy(Space.sm)) {
            Row(Modifier.fillMaxWidth()) {
                for (d in 0 until 7) Txt(weekday(c.startsOn.plusDays(d.toLong()).dayOfWeek), Type.caption, Modifier.weight(1f), p.fg2, align = TextAlign.Center)
            }
            for (w in 0 until c.weeks) Row(Modifier.fillMaxWidth()) {
                for (d in 0 until 7) {
                    val date = c.startsOn.plusDays(w * 7L + d)
                    DayCell(date, today, lifted[date]?.let { listOf(Segment(Kind.LIFT, it, 1f, 1f)) }, null, Modifier.weight(1f))
                }
            }
        }
    }
    GroupFooter("${days(lifted.size.toLong())} from this phone's log, counted in ${zoneName(c.zone)}.".replaceFirstChar { it.uppercase() })
}

/** The challenge sheets on the app's model: Start stays open on a failure, showing why, and closes once it starts. */
@Composable
fun ColumnScope.ChallengeSheet(ask: ChallengeAsk, account: AccountModel, state: AppState, onClose: () -> Unit, onLeft: () -> Unit) {
    val m = account.challenges
    var closing by remember(ask) { mutableStateOf<ChallengeBusy?>(null) }
    val mine = remember(state) { Lifts.rows(state, OffsetDateTime.now()) }
    ChallengeSheetContent(
        ask, closing?.let { m.ui.copy(busy = it) } ?: m.ui, account.social.ui.circle?.friends.orEmpty(), mine, LocalDate.now(), onClose,
        onStart = { kind, lift, start, weeks, invite -> m.start(kind, lift, start, weeks, invite) { if (it) { closing = ChallengeBusy.Starting; onClose() } } },
        onJoin = { onClose(); m.join(it) },
        onLeave = { onClose(); onLeft(); m.leave(it) },
        onDecline = { onClose(); m.decline(it) },
    )
}

/** Every lift the user has logged, newest first, as (id, name). */
fun loggedLifts(rows: List<LiftRow>): List<Pair<String, String>> =
    rows.sortedByDescending { it.startedAt }.distinctBy { it.exercise }.map { it.exercise to it.name }

/** How many lifts the start sheet lists before Show more. */
private const val LIFTS_SHOWN = 5

@Composable
fun ColumnScope.ChallengeSheetContent(
    ask: ChallengeAsk, ui: ChallengesUi, friends: List<Person>, mine: List<LiftRow>, today: LocalDate, onClose: () -> Unit,
    onStart: (ChallengeKind, String?, LocalDate, Int, List<String>) -> Unit, onJoin: (Challenge) -> Unit, onLeave: (Challenge) -> Unit,
    onDecline: (Challenge) -> Unit = {},
) {
    val p = LocalPalette.current
    when (ask) {
        is ChallengeAsk.Start -> {
            var kind by remember(ask) { mutableIntStateOf(0) }
            var lift by remember(ask) { mutableStateOf<String?>(null) }
            var length by remember(ask) { mutableIntStateOf(1) }
            var ahead by remember(ask) { mutableIntStateOf(0) }
            var invite by remember(ask) { mutableStateOf(emptySet<String>()) }
            var more by remember(ask) { mutableStateOf(false) }
            val lifts = remember(mine) { loggedLifts(mine) }
            val k = if (kind == 0) ChallengeKind.Days else ChallengeKind.Strength
            val picked = lifts.firstOrNull { it.first == lift }
            val start = today.plusDays(ahead.toLong())
            SheetTitle("Start a challenge", null)
            Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(Space.lg)) {
                Segmented(listOf("Days lifted", "Strength gain"), kind, { kind = it })
                Txt(
                    if (k == ChallengeKind.Days) "A point for each day you lift. Two sessions on one day count once."
                    else "How far your best estimated one-rep max on one lift rises over your best in the two weeks before the start.",
                    Type.footnote, color = p.fg2,
                )
                if (k == ChallengeKind.Strength) Column {
                    Txt("Lift", Type.footnote, Modifier.padding(start = Space.lg, bottom = Space.sm), p.fg2)
                    if (lifts.isEmpty()) Txt("Log a lift first: the choices are the lifts you have logged.", Type.subhead, color = p.fg2)
                    else Group {
                        lifts.take(if (more) lifts.size else LIFTS_SHOWN).forEachIndexed { i, (id, name) ->
                            CheckRow(name, id == lift, i == 0) { lift = id }
                        }
                        if (lifts.size > LIFTS_SHOWN) ShowMoreRow(more, { more = !more })
                    }
                }
                Segmented(listOf("1 week", "2 weeks", "4 weeks"), length, { length = it })
                Group {
                    GroupRow(first = true) {
                        Column(Modifier.weight(1f)) {
                            Txt("Starts", Type.body)
                            Txt("Ends ${Fmt.day(start.plusDays(7L * listOf(1, 2, 4)[length] - 1), today)}", Type.footnote, color = p.fg2)
                        }
                        MiniStep(Icons.minus, "Start a day earlier", ahead > 0) { ahead-- }
                        Txt(Fmt.day(start, today), Type.body.tabular(), Modifier.width(112.dp), align = TextAlign.Center, maxLines = 1)
                        MiniStep(Icons.plus, "Start a day later", ahead < MAX_DAYS_AHEAD) { ahead++ }
                    }
                }
                Column {
                    Txt("Friends", Type.footnote, Modifier.padding(start = Space.lg, bottom = Space.sm), p.fg2)
                    Group {
                        friends.forEachIndexed { i, f ->
                            val on = f.id in invite
                            CheckRow(f.name, on, i == 0, enabled = on || invite.size < MAX_INVITES) { invite = if (on) invite - f.id else invite + f.id }
                        }
                    }
                    Txt(
                        if (invite.size >= MAX_INVITES) "$MAX_INVITES friends is the most: a challenge holds 20 people, you included."
                        else "Each friend can join until midnight on the start day. It goes ahead with whoever has joined by then.",
                        Type.footnote, Modifier.padding(start = Space.lg, end = Space.lg, top = Space.sm), p.fg2,
                    )
                }
            }
            Txt(challengeConsent(k, picked?.second), Type.footnote, color = p.fg2)
            val full = atLimit(ui.list)
            if (full) Txt(ChallengesModel.refusal(Refusal.TooManyChallenges), Type.footnote, color = p.fg2)
            else ui.notice?.let { Txt(it, Type.footnote, color = p.red) }
            val ready = invite.isNotEmpty() && (k == ChallengeKind.Days || picked != null) && ui.busy == null && !full
            Row(horizontalArrangement = Arrangement.spacedBy(Space.md)) {
                PillButton("Cancel", onClose, Modifier.weight(1f), onSurface = true)
                PillButton(if (ui.busy == ChallengeBusy.Starting) ChallengeBusy.Starting.label else "Start", {
                    if (ready) onStart(k, picked?.first.takeIf { k == ChallengeKind.Strength }, start, listOf(1, 2, 4)[length], friends.filter { it.id in invite }.map { it.id })
                }, Modifier.weight(1f), primary = true, enabled = ready)
            }
        }
        is ChallengeAsk.Join -> {
            val c = ask.challenge
            SheetTitle("Join ${iso(c.starter)}'s challenge?", "${challengeTitle(c)}, ${weeks(c.weeks)}, ${span(c)}. ${challengeConsent(c.kind, liftName(c, liftNames(mine)))}")
            CancelOr("Join", onClose) { onJoin(c) }
        }
        is ChallengeAsk.Leave -> {
            val c = ask.challenge
            val cancels = c.mine && Instant.now() < c.joinsClose
            if (cancels) SheetTitle("Call off this challenge?", "It ends for everyone in it, and no one can join it.")
            else if (c.state == ChallengeState.CalledOff) SheetTitle("Leave this challenge?", "It goes from your challenges.")
            else SheetTitle("Leave this challenge?", "You leave the board for good and cannot join again. The others carry on.")
            CancelOr(if (cancels) "Call off" else "Leave", onClose, destructive = true) { onLeave(c) }
        }
        is ChallengeAsk.Decline -> {
            val c = ask.challenge
            SheetTitle("Decline ${iso(c.starter)}'s challenge?", "You cannot join it later.")
            CancelOr("Decline", onClose, destructive = true) { onDecline(c) }
        }
    }
}

/** A row that is chosen or not: an empty ring at its end, filled with a check once chosen. */
@Composable
private fun CheckRow(text: String, on: Boolean, first: Boolean, enabled: Boolean = true, onClick: () -> Unit) {
    val p = LocalPalette.current
    GroupRow(first = first, onClick = onClick.takeIf { enabled }, role = Role.Checkbox) {
        Txt(text, Type.body, Modifier.weight(1f).semantics { toggleableState = ToggleableState(on); if (!enabled) disabled() }, if (enabled) p.fg else p.fg3, maxLines = 2)
        Spacer(Modifier.width(Space.md))
        if (on) Box(Modifier.size(22.dp).clip(CircleShape).background(p.accent), contentAlignment = Alignment.Center) { Icon(Icons.check, p.onAccent, 14.dp) }
        else Box(Modifier.size(22.dp).border(1.5.dp, if (enabled) p.fg3 else p.fg3.copy(alpha = 0.4f), CircleShape))
    }
}

/** The Social tab's challenges on the app's model, for [SocialScreen]'s slot. */
@Composable
fun ColumnScope.ChallengesOnSocial(account: AccountModel, circle: Circle, onOpen: (String) -> Unit, onAsk: (ChallengeAsk) -> Unit) {
    val m = account.challenges
    ChallengesSection(m.ui, circle.friends, Instant.now(), m::load, m::markSeen, onOpen, { m.clearNotice(); onAsk(it) })
}
