package dev.gzclp.tracker.ui

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.input.TransformedText
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import dev.gzclp.tracker.account.AccountModel
import dev.gzclp.tracker.account.Circle
import dev.gzclp.tracker.account.FriendLift
import dev.gzclp.tracker.engine.Catalog
import dev.gzclp.tracker.account.LiftRow
import dev.gzclp.tracker.account.Lifts
import dev.gzclp.tracker.account.Person
import dev.gzclp.tracker.log.AppState
import dev.gzclp.tracker.ui.Type.tabular
import java.text.NumberFormat
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs

/** What Social is doing right now; the control that started it waits meanwhile, so nothing runs twice. */
enum class SocialBusy(val label: String) { Saving("Saving…"), Sending("Sending…"), Accepting("Accepting…"), Removing("Removing…") }

/** Why Social's last read did not finish. None of them touches the log. */
enum class SocialProblem { Offline, Unavailable, Expired }

/** Social as the screens show it. Friends' rows are in the phone's zone. */
data class SocialUi(
    /** Null until the first read finishes, so a slow read never shows as "no friends". */
    val circle: Circle? = null,
    /** Friends' rows from the last 30 days, newest first. */
    val feed: List<FriendLift> = emptyList(),
    val loading: Boolean = false,
    val problem: SocialProblem? = null,
    val busy: SocialBusy? = null,
    /** The person [busy] is about, so only their row says so. */
    val about: String? = null,
    /** The last action's failure, such as a code no one has. */
    val notice: String? = null,
    /** The code each request from this phone went to, by addressee: the server names no one until they accept. */
    val sentTo: Map<String, String> = emptyMap(),
    /** The friend page's friend, and all their rows oldest first (null while they load). */
    val friendId: String? = null,
    val friendLifts: List<FriendLift>? = null,
    val friendProblem: SocialProblem? = null,
)

/** The questions Social asks in a sheet. [Add] and [Rename] are classes, so each opening starts with an empty field. */
sealed interface SocialAsk {
    class Add : SocialAsk
    class Rename(val name: String) : SocialAsk
    data class Accept(val person: Person) : SocialAsk
    data class Remove(val person: Person) : SocialAsk
    data class Decline(val person: Person) : SocialAsk
}

private const val SEES =
    "will see when you train and for how long, and for each exercise your best set, how many sets you did and your estimated 1RM, but never your food, water or body weight."

/** `supabase/README.md`'s sentence before accepting [name]'s request; the name is isolated, so a right-to-left one cannot reorder the rest. */
fun acceptConsent(name: String) = "${iso(name)} $SEES"

/** The same sentence before sending a request: the server names no one for a code until they accept. */
const val SEND_CONSENT = "The person with this code $SEES"

/** [s], someone else's text, kept from changing the direction of the sentence around it. */
fun iso(s: String) = "⁨$s⁩"

private val CODE = Regex("[0-9A-HJKMNP-TV-Z]{8}")

/** [typed] as the server reads a friend code (case, spaces and dashes ignored; O, I and L read as 0, 1 and 1); null until it is one. */
fun friendCode(typed: String): String? = typed.filter { it in '0'..'9' || it in 'a'..'z' || it in 'A'..'Z' }.uppercase()
    .map { when (it) { 'O' -> '0'; 'I', 'L' -> '1'; else -> it } }.joinToString("").takeIf(CODE::matches)

fun showCode(code: String) = code.chunked(4).joinToString("-")

/** [typed] as a display name the server takes (1 to 40 characters, no control characters or outer spaces); null when it is none. */
fun displayName(typed: String): String? = Lifts.clean(typed).takeIf { it.isNotEmpty() && it.codePointCount(0, it.length) <= 40 }

/** One exercise both people logged, paired by id: each one's best estimated one-rep max of all time, in lb. */
data class Matchup(val exercise: String, val name: String, val mine: Int, val theirs: Int) {
    /** How far the user is ahead; negative when behind. */
    val margin: Int get() = mine - theirs

    /**
     * The user's part of the split bar: their share of the two bests, or for two negatives (an assisted lift, where less help
     * leads) the other's share of the help. Each side keeps a short mark, so a lift never reads as one person's alone.
     */
    val share: Float get() = when {
        mine == theirs -> 0.5f
        mine > 0 && theirs > 0 -> mine.toFloat() / (mine + theirs)
        mine < 0 && theirs < 0 -> abs(theirs).toFloat() / (abs(mine) + abs(theirs))
        mine > theirs -> 1f
        else -> 0f
    }.coerceIn(0.04f, 0.96f)
}

/** The squat, bench press and deadlift lead, then the rest by name. */
private val BIG = listOf("squat", "bench", "deadlift")
private fun order(id: String) = BIG.indexOf(id).let { if (it < 0) BIG.size else it }

/** Every exercise both logged, paired by id and named as the user names it. A hold has no estimate, so it is no matchup. */
fun matchups(mine: List<LiftRow>, theirs: List<FriendLift>): List<Matchup> {
    val their = theirs.groupBy { it.exercise }
    return mine.groupBy { it.exercise }.mapNotNull { (id, rows) ->
        val t = their[id]?.takeIf { id !in Catalog.hold } ?: return@mapNotNull null
        Matchup(id, rows.first().name, rows.maxOf { it.e1rm }, t.maxOf { it.e1rm })
    }.sortedWith(compareBy<Matchup>({ order(it.exercise) }, { it.name.lowercase() }))
}

/** "3–2": the lifts the user leads, then the lifts the friend leads. */
fun score(list: List<Matchup>) = "${list.count { it.margin > 0 }}–${list.count { it.margin < 0 }}"

/** Who leads, naming both. */
fun leadSentence(list: List<Matchup>, them: String): String {
    val ahead = list.count { it.margin > 0 }
    val behind = list.count { it.margin < 0 }
    return when {
        ahead > behind -> "You lead ${iso(them)}."
        behind > ahead -> "${iso(them)} leads you."
        else -> "You and ${iso(them)} are even."
    }
}

/** The lift nearest to changing hands, a tie first; null when every lift is level. */
fun closest(list: List<Matchup>): String? = list.takeIf { l -> l.any { it.margin != 0 } }?.minByOrNull { abs(it.margin) }?.let {
    "Closest: ${it.name}, " + when {
        it.margin > 0 -> "you lead by ${lbs(it.margin)}"
        it.margin < 0 -> "you trail by ${lbs(-it.margin)}"
        else -> "you are even"
    }
}

/** One of a friend's sessions as their rows tell it. */
data class FriendSession(val user: String, val id: String, val startedAt: OffsetDateTime, val durationSec: Long, val lifts: List<FriendLift>)

/** [rows] grouped into sessions, newest first. */
fun sessions(rows: List<FriendLift>): List<FriendSession> = rows.groupBy { it.user to it.session }.map { (k, v) ->
    FriendSession(k.first, k.second, v.first().startedAt, v.first().durationSec, v.sortedWith(compareBy<FriendLift>({ order(it.exercise) }, { it.name.lowercase() })))
}.sortedWith(compareByDescending<FriendSession> { it.startedAt.toInstant() }.thenBy { it.user }.thenBy { it.id })

/** How many weeks the over-time chart shows at most: the chart draws every point, and a friend can send 10,000 rows. */
const val TREND_WEEKS = 52

/**
 * Each side's best e1RM a week for [exercise], on the latest [TREND_WEEKS] weeks either of them logged it, each point at its week's
 * Monday so the two series share their times.
 */
fun trend(exercise: String, mine: List<LiftRow>, theirs: List<FriendLift>, zone: ZoneId): Pair<List<Pt>, List<Pt>> {
    fun week(t: OffsetDateTime) = t.atZoneSameInstant(zone).toLocalDate().with(DayOfWeek.MONDAY)
    val a = mine.filter { it.exercise == exercise }.groupBy { week(it.startedAt) }.mapValues { (_, v) -> v.maxOf { it.e1rm } }
    val b = theirs.filter { it.exercise == exercise }.groupBy { week(it.startedAt) }.mapValues { (_, v) -> v.maxOf { it.e1rm } }
    val weeks = (a.keys + b.keys).sorted().takeLast(TREND_WEEKS).toSet()
    fun pts(m: Map<LocalDate, Int>) = m.filterKeys { it in weeks }.toSortedMap().map { (d, v) -> Pt(d.atStartOfDay(zone).toOffsetDateTime(), v.toFloat()) }
    return pts(a) to pts(b)
}

private val counts = NumberFormat.getIntegerInstance(Locale.US)

/** A number as people write it, with the minus sign for a negative one (an assisted lift). */
fun num(v: Int) = (if (v < 0) "−" else "") + counts.format(abs(v.toLong()))
private fun lbs(v: Int) = num(v) + " lb"
private fun signed(v: Int) = if (v > 0) "+" + num(v) else num(v)
private fun sets(n: Int) = if (n == 1) "1 set" else "${num(n)} sets"

private val dayTime = DateTimeFormatter.ofPattern("EEE, MMM d, h:mm a", Locale.US)
private val yearTime = DateTimeFormatter.ofPattern("MMM d, yyyy, h:mm a", Locale.US)

/** When a session started, to the minute, with the year once it is not this one. */
fun started(t: OffsetDateTime, today: LocalDate): String = (if (t.year == today.year) dayTime else yearTime).format(t)

/** [name] cut to fit beside a chart's last point. */
private fun short(name: String): String {
    val cps = name.codePoints().toArray()
    return if (cps.size <= 12) name else String(cps, 0, 11) + "…"
}

/** Why friends' lifts may be behind this phone's log: sharing follows a backup of the whole log, and stops at the server's limit. */
fun sharingLine(a: AccountUi): String? = when {
    a.backup == BackupState.Off -> "Friends see none of your workouts since you deleted your backup. Back up now in Settings shares them again."
    a.backup == BackupState.Diverged -> "New workouts are not shared until you choose which log to keep in Settings."
    a.backup == BackupState.Full -> "Your backup is full, so new workouts are not shared."
    a.backup == BackupState.Stuck -> "Backup stopped at an entry it cannot send, so new workouts are not shared."
    a.liftsFull -> "You share the most lifts the server keeps (10,000), so new workouts are not shared."
    else -> null
}

private fun problemLine(problem: SocialProblem?, expired: Boolean, stale: Boolean): String = when {
    expired -> "Signed out on the server. Sign in again to see friends."
    problem == SocialProblem.Offline -> if (stale) "No connection, so this may be out of date." else "No connection, so friends could not load."
    else -> if (stale) "The server did not answer, so this may be out of date." else "The server did not answer, so friends could not load."
}

/** The Social tab on the app's model. */
@Composable
fun SocialTab(
    account: AccountModel, onSignIn: () -> Unit, onOpen: (String) -> Unit, onOpenChallenge: (String) -> Unit = {}, onChallengeAsk: (ChallengeAsk) -> Unit = {},
    onAsk: (SocialAsk) -> Unit,
) {
    val context = LocalContext.current
    val s = account.social
    SocialScreen(
        account.ui, s.ui, LocalDate.now(), onShow = s::load, onSignIn = onSignIn, onSetName = { s.setName(it) },
        onAsk = { s.clearNotice(); onAsk(it) }, onCancel = s::remove, onOpen = onOpen,
        onShare = { share(context, it) },
    ) { ChallengesOnSocial(account, it, onOpenChallenge, onChallengeAsk) }
}

private fun share(context: Context, code: String) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "Add me as a friend in Repsilon with my friend code ${showCode(code)}.")
    context.startActivity(Intent.createChooser(send, null))
}

/**
 * The Social tab: signed out, one line and Sign in; then a name to choose; then requests, friends' last 30 days, friends, requests
 * sent, and the user's code and name. It reads only while on screen ([LocalTabShown]).
 */
@Composable
fun SocialScreen(
    account: AccountUi, ui: SocialUi, today: LocalDate,
    onShow: () -> Unit, onSignIn: () -> Unit, onSetName: (String) -> Unit, onAsk: (SocialAsk) -> Unit,
    onCancel: (String) -> Unit, onOpen: (String) -> Unit, onShare: (String) -> Unit,
    challenges: @Composable ColumnScope.(Circle) -> Unit = {},
) {
    val p = LocalPalette.current
    val shown = LocalTabShown.current.value
    LaunchedEffect(shown, account.signedIn) { if (shown && account.signedIn) onShow() }
    ScreenFrame {
        Spacer(Modifier.height(52.dp))
        Txt("Social", Type.largeTitle)
        if (!account.signedIn) {
            Spacer(Modifier.height(Space.sm))
            Txt("Add friends by code to see each other's lifts and compare your best sets.", Type.body, color = p.fg2)
            Spacer(Modifier.height(Space.xxl))
            PillButton(
                account.busy?.takeIf { it == AccountBusy.SigningIn }?.label ?: "Sign in with Google", onSignIn, Modifier.fillMaxWidth(),
                primary = true, enabled = account.busy == null,
            )
            account.notice?.let { GroupFooter(it) }
        } else {
            val c = ui.circle
            val expired = account.backup == BackupState.Expired || ui.problem == SocialProblem.Expired
            if (expired || ui.problem != null) Problem(problemLine(ui.problem, expired, c != null), expired, account.busy == AccountBusy.SigningIn, onSignIn, onShow)
            when {
                c == null -> if (ui.problem == null && !expired) {
                    Spacer(Modifier.height(Space.xxl))
                    Txt("Loading friends…", Type.body, color = p.fg2)
                }
                c.name == null -> NameStep(displayName(account.name.orEmpty()).orEmpty(), ui.busy == SocialBusy.Saving, ui.notice, onSetName)
                else -> Circle(account, ui, c, today, onAsk, onCancel, onOpen, onShare, challenges)
            }
        }
    }
}

@Composable
internal fun Problem(line: String, expired: Boolean, signingIn: Boolean, onSignIn: () -> Unit, onRetry: () -> Unit) {
    val p = LocalPalette.current
    Spacer(Modifier.height(Space.xxl))
    Group {
        GroupRow(first = true, onClick = (if (expired) onSignIn else onRetry).takeIf { !signingIn }) {
            Column(Modifier.weight(1f)) {
                Txt(if (!expired) "Try again" else if (signingIn) AccountBusy.SigningIn.label else "Sign in again", Type.body, color = if (signingIn) p.fg2 else p.accent)
                Txt(line, Type.footnote, color = p.fg2)
            }
        }
    }
}

@Composable
private fun ColumnScope.NameStep(initial: String, busy: Boolean, notice: String?, onSave: (String) -> Unit) {
    val p = LocalPalette.current
    var name by rememberSaveable { mutableStateOf(initial) }
    val clean = displayName(name)
    Spacer(Modifier.height(Space.sm))
    Txt("Choose the name friends see beside your lifts. Saving it gives you a friend code to share.", Type.body, color = p.fg2)
    Spacer(Modifier.height(Space.xxl))
    NameField(name, placeholder = "Your name", max = 40) { name = it }
    notice?.let { GroupFooter(it, color = p.red) }
    Spacer(Modifier.height(Space.lg))
    PillButton(if (busy) SocialBusy.Saving.label else "Save name", { clean?.let(onSave) }, Modifier.fillMaxWidth(), primary = true, enabled = clean != null && !busy)
}

/** How many feed cards, and how many of a friend's sessions, show before Show more: a session is six rows or so. */
private const val FEED_PAGE = 3
private const val PAGE = 5

/** How many friends show before Show more: the server keeps no limit on friends, and the app reads up to 1,000. */
const val FRIENDS_PAGE = 50

/**
 * [text] beside [trailing] while its widest word between spaces fits there; otherwise [trailing] goes on a line of its own under
 * it, at the row's trailing edge. The words are measured here because the line breaker also breaks at a hyphen, and inside a
 * friend code it breaks mid-word. [over] and [under] are footnotes above and below [text]; [gap] is the least room beside it.
 */
@Composable
private fun RowScope.Beside(
    text: String, style: androidx.compose.ui.text.TextStyle, color: androidx.compose.ui.graphics.Color,
    over: String? = null, under: String? = null, gap: androidx.compose.ui.unit.Dp = Space.md, trailing: @Composable () -> Unit,
) {
    val p = LocalPalette.current
    val widest = text.split(' ', WRAP).maxOf { textWidth(it, style) }
    androidx.compose.ui.layout.Layout({
        Column {
            over?.let { Txt(it, Type.footnote, color = p.fg2) }
            Txt(text, style, color = color)
            under?.let { Txt(it, Type.footnote, color = p.fg2) }
        }
        Row(verticalAlignment = Alignment.CenterVertically) { trailing() }
    }, Modifier.weight(1f)) { (t, end), c ->
        val gap = gap.roundToPx()
        val tail = end.measure(c.copy(minWidth = 0, minHeight = 0))
        val room = c.maxWidth - tail.width - gap
        if (widest.roundToPx() <= room) {
            val head = t.measure(androidx.compose.ui.unit.Constraints(maxWidth = room))
            val h = maxOf(head.height, tail.height)
            layout(c.maxWidth, h) { head.placeRelative(0, (h - head.height) / 2); tail.placeRelative(c.maxWidth - tail.width, (h - tail.height) / 2) }
        } else {
            val head = t.measure(androidx.compose.ui.unit.Constraints(maxWidth = c.maxWidth))
            val under = Space.sm.roundToPx()
            layout(c.maxWidth, head.height + under + tail.height) { head.placeRelative(0, 0); tail.placeRelative(c.maxWidth - tail.width, head.height + under) }
        }
    }
}

/** A break the line breaker may take, zero width: it breaks a name at its hyphen rather than inside a word wider than the row. */
private const val WRAP = '\u200B'

/** [name] with a [WRAP] after each hyphen. */
private fun wrapping(name: String) = name.replace("-", "-$WRAP")

@Composable
private fun ColumnScope.Circle(
    account: AccountUi, ui: SocialUi, c: Circle, today: LocalDate, onAsk: (SocialAsk) -> Unit,
    onCancel: (String) -> Unit, onOpen: (String) -> Unit, onShare: (String) -> Unit, challenges: @Composable ColumnScope.(Circle) -> Unit,
) {
    val p = LocalPalette.current
    fun busyFor(id: String) = ui.busy?.takeIf { ui.about == id }
    ui.notice?.let {
        Spacer(Modifier.height(Space.sm))
        Txt(it, Type.footnote, Modifier.padding(horizontal = Space.lg), p.red)
    }
    if (c.incoming.isNotEmpty()) {
        GroupHeader("Requests")
        Group {
            c.incoming.forEachIndexed { i, r ->
                GroupRow(first = i == 0) {
                    val b = busyFor(r.id)
                    Beside(r.name, Type.body, p.fg) {
                        if (b != null) Txt(b.label, Type.subhead, color = p.fg2) else {
                            SmallPill("Decline", { onAsk(SocialAsk.Decline(r)) })
                            Spacer(Modifier.width(Space.sm))
                            SmallPill("Accept", { onAsk(SocialAsk.Accept(r)) }, primary = true)
                        }
                    }
                }
            }
        }
        GroupFooter("A name is what its sender typed, not proof of who they are.")
    }
    challenges(c)
    val names = c.friends.associate { it.id to it.name }
    val all = remember(ui.feed, names) { sessions(ui.feed.filter { it.user in names }) }
    GroupHeader("Friends")
    Group {
        val trained = all.groupingBy { it.user }.eachCount()
        var shownFriends by rememberSaveable { mutableIntStateOf(FRIENDS_PAGE) }
        c.friends.take(shownFriends).forEachIndexed { i, f ->
            GroupRow(first = i == 0, onClick = { onOpen(f.id) }) {
                Column(Modifier.weight(1f)) {
                    Txt(wrapping(f.name), Type.body)
                    val n = trained[f.id] ?: 0
                    Txt(busyFor(f.id)?.label ?: if (n == 0) "No workouts in 30 days" else "${num(n)} ${if (n == 1) "workout" else "workouts"} in 30 days", Type.footnote, color = p.fg2)
                }
                Icon(Icons.chevronRight, p.fg3, 20.dp)
            }
        }
        if (c.friends.size > shownFriends) GroupRow(first = false, onClick = { shownFriends += FRIENDS_PAGE }) { Txt("Show more", Type.body, color = p.accent) }
        GroupRow(first = c.friends.isEmpty(), onClick = { onAsk(SocialAsk.Add()) }) {
            Icon(Icons.plus, p.accent, 20.dp)
            Spacer(Modifier.width(Space.md))
            Txt("Add a friend", Type.body, color = p.accent)
        }
    }
    if (c.friends.isEmpty()) {
        GroupFooter("Friends see when you train and for how long, and for each exercise your best set, how many sets you did and your estimated 1RM. Never your food, water or body weight.")
    }
    if (c.friends.isNotEmpty()) {
        GroupHeader("Last 30 days")
        if (all.isEmpty()) GroupFooter("No workouts from friends in the last 30 days.", Modifier.padding(bottom = Space.sm))
        var more by rememberSaveable { mutableIntStateOf(FEED_PAGE) }
        all.take(more).forEachIndexed { i, s ->
            if (i > 0) Spacer(Modifier.height(Space.md))
            SessionCard(s, names[s.user], today) { onOpen(s.user) }
        }
        if (all.size > more) {
            Spacer(Modifier.height(Space.md))
            Group { GroupRow(first = true, onClick = { more += PAGE }) { Txt("Show more", Type.body, color = p.accent) } }
        }
    }
    if (c.outgoing.isNotEmpty()) {
        GroupHeader("Sent requests")
        Group {
            c.outgoing.forEachIndexed { i, id ->
                GroupRow(first = i == 0) {
                    val code = ui.sentTo[id]
                    val b = busyFor(id)
                    Beside(code?.let(::showCode) ?: "Sent from another phone", Type.body.let { if (code != null) it.tabular() else it }, if (code != null) p.fg else p.fg2) {
                        if (b != null) Txt(b.label, Type.subhead, color = p.fg2) else SmallPill("Cancel", { onCancel(id) })
                    }
                }
            }
        }
        GroupFooter("Nothing is shared until they accept.")
    }
    GroupHeader("You")
    Group {
        GroupRow(first = true) {
            Beside(c.code?.let(::showCode) ?: "No code yet", Type.title3.tabular(), if (c.code != null) p.fg else p.fg2, over = "Friend code", gap = 0.dp) {
                c.code?.let { code -> SmallPill("Share", { onShare(code) }) }
            }
        }
        GroupRow(first = false, onClick = { onAsk(SocialAsk.Rename(c.name.orEmpty())) }) {
            Txt("Name", Type.body)
            Spacer(Modifier.width(Space.lg))
            Txt(c.name.orEmpty(), Type.body, Modifier.weight(1f), p.fg2, maxLines = 2, align = TextAlign.End)
            Spacer(Modifier.width(Space.sm))
            Icon(Icons.chevronRight, p.fg3, 20.dp)
        }
    }
    GroupFooter("Give your code to a friend so they can send you a request.")
    sharingLine(account)?.let { GroupFooter(it) }
}

/** A friend's session: who and when (or only when, on their own page), then each exercise's top set, sets and e1RM. */
@Composable
private fun SessionCard(s: FriendSession, name: String?, today: LocalDate, onOpen: (() -> Unit)?) {
    val p = LocalPalette.current
    Group {
        GroupRow(first = true, onClick = onOpen) {
            Column(Modifier.weight(1f)) {
                Txt(wrapping(name ?: started(s.startedAt, today)), Type.headline)
                Txt(if (name != null) "${started(s.startedAt, today)}, ${Fmt.minutes(s.durationSec)}" else Fmt.minutes(s.durationSec), Type.footnote, color = p.fg2)
            }
            if (onOpen != null) Icon(Icons.chevronRight, p.fg3, 20.dp)
        }
        s.lifts.forEach { l ->
            GroupRow(first = false) {
                val hold = l.exercise in Catalog.hold
                Beside(wrapping(l.name), Type.body, p.fg, under = if (hold) sets(l.sets) else "${sets(l.sets)}, est. 1RM ${lbs(l.e1rm)}") {
                    Txt("${lbs(l.topWeight)} × ${num(l.topReps)}" + if (hold) "\u00A0s" else "", Type.body.tabular())
                }
            }
        }
    }
}

/** A friend's page on the app's model; it reads the friend's rows itself, so it also works when it is the first screen shown. */
@Composable
fun FriendPage(account: AccountModel, state: AppState, id: String, onBack: () -> Unit, onAsk: (SocialAsk) -> Unit, onSignIn: () -> Unit) {
    val mine = remember(state) { Lifts.rows(state, OffsetDateTime.now()) }
    val s = account.social
    FriendScreen(account.ui, s.ui, id, mine, LocalDate.now(), ZoneId.systemDefault(), onBack, { s.openFriend(id) }, { s.clearNotice(); onAsk(it) }, onSignIn)
}

/** One friend: who leads and by how much, the lifts side by side, their sessions, and Remove friend. */
@Composable
fun FriendScreen(
    account: AccountUi, ui: SocialUi, id: String, mine: List<LiftRow>, today: LocalDate, zone: ZoneId,
    onBack: () -> Unit, onLoad: () -> Unit, onAsk: (SocialAsk) -> Unit, onSignIn: () -> Unit,
) {
    val p = LocalPalette.current
    LaunchedEffect(id, account.signedIn) { if (account.signedIn) onLoad() }
    val friend = ui.circle?.friends?.firstOrNull { it.id == id }
    val lifts = ui.friendLifts?.takeIf { ui.friendId == id }
    val problem = if (ui.circle == null) ui.problem else ui.friendProblem.takeIf { ui.friendId == id }
    val expired = account.backup == BackupState.Expired || problem == SocialProblem.Expired
    ScreenFrame {
        NavRow(onBack)
        when {
            !account.signedIn || (ui.circle != null && friend == null) -> {
                Txt("Not friends", Type.largeTitle)
                Spacer(Modifier.height(Space.sm))
                Txt("You no longer share lifts with this person.", Type.body, color = p.fg2)
                Spacer(Modifier.height(Space.xxl))
                PillButton("Back to Social", onBack, Modifier.fillMaxWidth(), primary = true)
            }
            friend == null || lifts == null -> {
                friend?.let { Txt(it.name, Type.largeTitle) }
                if (problem != null || expired) Problem(problemLine(problem, expired, false), expired, account.busy == AccountBusy.SigningIn, onSignIn, onLoad)
                else {
                    Spacer(Modifier.height(Space.lg))
                    Txt("Loading lifts…", Type.body, color = p.fg2)
                }
            }
            else -> Friend(friend, lifts, mine, today, zone, onAsk)
        }
    }
}

@Composable
private fun ColumnScope.Friend(friend: Person, lifts: List<FriendLift>, mine: List<LiftRow>, today: LocalDate, zone: ZoneId, onAsk: (SocialAsk) -> Unit) {
    val p = LocalPalette.current
    Txt(friend.name, Type.largeTitle)
    val list = remember(mine, lifts) { matchups(mine, lifts) }
    Spacer(Modifier.height(Space.lg))
    if (list.isEmpty()) {
        Txt("You and ${iso(friend.name)} have no lifts in common yet. Lifts pair up when you both log the same exercise.", Type.body, color = p.fg2)
    } else {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Txt(score(list), Type.title1)
            Spacer(Modifier.width(Space.lg))
            Column(Modifier.weight(1f)) {
                Txt(leadSentence(list, friend.name), Type.headline)
                closest(list)?.let { Txt(it, Type.footnote, color = p.fg2) }
            }
        }
        GroupHeader("Best estimated 1RM, lb")
        var open by rememberSaveable { mutableStateOf<String?>(null) }
        LeadBars(list, friend.name, open, { open = if (open == it) null else it }) { m ->
            val (a, b) = remember(m, mine, lifts) { trend(m.exercise, mine, lifts, zone) }
            Column(Modifier.padding(horizontal = Space.lg).padding(bottom = Space.md)) {
                LineChart(listOf(a to p.accent, b to p.fg2), listOf("You", short(friend.name)), title = m.name)
                Txt("Each point is the best of a week, over the last $TREND_WEEKS weeks at most.", Type.footnote, color = p.fg2)
            }
        }
    }
    val all = remember(lifts) { sessions(lifts) }
    GroupHeader("Recent workouts")
    if (all.isEmpty()) GroupFooter("${iso(friend.name)} has shared no workouts yet.")
    var more by rememberSaveable { mutableIntStateOf(PAGE) }
    all.take(more).forEachIndexed { i, s ->
        if (i > 0) Spacer(Modifier.height(Space.md))
        SessionCard(s, null, today, null)
    }
    if (all.size > more) {
        Spacer(Modifier.height(Space.md))
        Group { GroupRow(first = true, onClick = { more += PAGE }) { Txt("Show more", Type.body, color = p.accent) } }
    }
    Spacer(Modifier.height(Space.xxl))
    Group { GroupRow(first = true, onClick = { onAsk(SocialAsk.Remove(friend)) }) { Txt("Remove friend", Type.body, color = p.red) } }
    GroupFooter("You stop seeing each other's lifts at once.")
}

private val VALUE = 56.dp
private val MARGIN = 64.dp

/**
 * Each shared lift as one split bar, the same length in every row, divided by each side's share: the leader's segment strong
 * (the user's in the accent, the friend's in gray), the trailing one pale. Values sit at both ends and the user's signed lead
 * ends the row. A tapped row opens [detail] under it.
 */
@Composable
fun LeadBars(list: List<Matchup>, them: String, open: String?, onToggle: (String) -> Unit, detail: @Composable (Matchup) -> Unit) {
    val p = LocalPalette.current
    Group {
        Row(Modifier.fillMaxWidth().padding(horizontal = Space.lg).padding(top = Space.md, bottom = Space.sm), verticalAlignment = Alignment.CenterVertically) {
            Txt("You", Type.footnote, Modifier.width(VALUE), p.fg2, maxLines = 1)
            Spacer(Modifier.weight(1f))
            Txt(them, Type.footnote, Modifier.width(VALUE + Space.sm), p.fg2, maxLines = 1, align = TextAlign.End)
            Txt("Lead", Type.footnote, Modifier.width(MARGIN), p.fg2, maxLines = 1, align = TextAlign.End)
        }
        list.forEach { m ->
            val shut = open != m.exercise
            GroupRow(first = false, onClick = { onToggle(m.exercise) }) {
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Txt(m.name, Type.body, Modifier.weight(1f))
                        Icon(Icons.chevronRight, p.fg3, 16.dp, Modifier.rotate(if (shut) 0f else 90f))
                    }
                    Spacer(Modifier.height(Space.xs))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        val number = Type.subhead.tabular()
                        fun lead(on: Boolean) = if (on) number.copy(fontWeight = FontWeight.SemiBold) else number
                        Txt(num(m.mine), lead(m.margin > 0), Modifier.width(VALUE), if (m.margin < 0) p.fg2 else p.fg, maxLines = 1)
                        SplitBar(m, them, Modifier.weight(1f))
                        Txt(num(m.theirs), lead(m.margin < 0), Modifier.width(VALUE + Space.sm), if (m.margin > 0) p.fg2 else p.fg, maxLines = 1, align = TextAlign.End)
                        Txt(signed(m.margin), lead(m.margin != 0), Modifier.width(MARGIN), if (m.margin < 0) p.fg2 else p.fg, maxLines = 1, align = TextAlign.End)
                    }
                }
            }
            Disclosed(!shut) { detail(m) }
        }
    }
}

/** An 8 dp bar split at [Matchup.share] with a gap, under a taller mark at even, which still shows where the split meets it. */
@Composable
private fun SplitBar(m: Matchup, them: String, modifier: Modifier) {
    val p = LocalPalette.current
    val me = if (m.margin >= 0) p.accent else p.accent.copy(alpha = 0.3f)
    val other = if (m.margin <= 0) p.fg2 else p.fg2.copy(alpha = 0.3f)
    val says = when {
        m.margin > 0 -> "You lead by ${lbs(m.margin)}"
        m.margin < 0 -> "${iso(them)} leads by ${lbs(-m.margin)}"
        else -> "Even"
    }
    val tick = p.fg3
    Canvas(modifier.height(14.dp).semantics { contentDescription = says }) {
        val bar = 8.dp.toPx()
        val top = (size.height - bar) / 2
        val gap = if (m.margin == 0) 0f else 1.dp.toPx()
        val split = size.width * m.share
        clipPath(Path().apply { addRoundRect(RoundRect(0f, top, size.width, top + bar, CornerRadius(bar / 2))) }) {
            drawRect(me, Offset(0f, top), Size(split - gap, bar))
            drawRect(other, Offset(split + gap, top), Size(size.width - split - gap, bar))
        }
        drawRect(tick, Offset(size.width / 2 - 0.5.dp.toPx(), 0f), Size(1.dp.toPx(), size.height))
    }
}

/** Social's sheets on the app's model; Add and Rename stay open on a failure, showing why, and close when they succeed. */
@Composable
fun ColumnScope.SocialSheet(ask: SocialAsk, account: AccountModel, onClose: () -> Unit, onRemoved: () -> Unit) {
    val s = account.social
    // Once sent or saved, the sheet keeps its busy look as it slides away, rather than offering its button again.
    var closing by remember(ask) { mutableStateOf<SocialBusy?>(null) }
    fun close(busy: SocialBusy) {
        closing = busy
        onClose()
    }
    SocialSheetContent(
        ask, closing?.let { s.ui.copy(busy = it) } ?: s.ui, onClose,
        onSend = { code -> s.request(code) { if (it) close(SocialBusy.Sending) } },
        onRename = { name -> s.setName(name) { if (it) close(SocialBusy.Saving) } },
        onAccept = { onClose(); s.accept(it) },
        onRemove = { onClose(); onRemoved(); s.remove(it.id) },
        onDecline = { onClose(); s.remove(it.id) },
    )
}

@Composable
fun ColumnScope.SocialSheetContent(
    ask: SocialAsk, ui: SocialUi, onClose: () -> Unit, onSend: (String) -> Unit, onRename: (String) -> Unit, onAccept: (Person) -> Unit, onRemove: (Person) -> Unit,
    onDecline: (Person) -> Unit = {},
) {
    val p = LocalPalette.current
    when (ask) {
        is SocialAsk.Add -> {
            var typed by remember(ask) { mutableStateOf("") }
            val code = friendCode(typed)
            SheetTitle("Add a friend", SEND_CONSENT)
            CodeField(typed) { typed = it }
            ui.notice?.let { Txt(it, Type.footnote, color = p.red) }
            Confirm(if (ui.busy == SocialBusy.Sending) SocialBusy.Sending.label else "Send request", code != null && ui.busy == null, onClose) { code?.let(onSend) }
        }
        is SocialAsk.Rename -> {
            var name by remember(ask) { mutableStateOf(ask.name) }
            val clean = displayName(name)
            SheetTitle("Change your name", "Friends see this name beside your lifts.")
            NameField(name, placeholder = "Your name", max = 40) { name = it }
            ui.notice?.let { Txt(it, Type.footnote, color = p.red) }
            Confirm(if (ui.busy == SocialBusy.Saving) SocialBusy.Saving.label else "Save name", clean != null && ui.busy == null, onClose) { clean?.let(onRename) }
        }
        is SocialAsk.Accept -> {
            SheetTitle("Accept the request from ${iso(ask.person.name)}?", acceptConsent(ask.person.name))
            CancelOr("Accept", onClose) { onAccept(ask.person) }
        }
        is SocialAsk.Remove -> {
            SheetTitle("Remove ${iso(ask.person.name)}?", "You stop seeing each other's lifts at once. ${iso(ask.person.name)} can send you a request again with your code.")
            CancelOr("Remove friend", onClose, destructive = true) { onRemove(ask.person) }
        }
        is SocialAsk.Decline -> {
            SheetTitle("Decline ${iso(ask.person.name)}'s request?", "Nothing is shared. ${iso(ask.person.name)} can send you a request again with your code.")
            CancelOr("Decline", onClose, destructive = true) { onDecline(ask.person) }
        }
    }
}

/** Cancel beside an [action] that waits until [enabled]. */
@Composable
private fun Confirm(action: String, enabled: Boolean, onCancel: () -> Unit, onAction: () -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(Space.md)) {
        PillButton("Cancel", onCancel, Modifier.weight(1f), onSurface = true)
        PillButton(action, onAction, Modifier.weight(1f), primary = true, enabled = enabled)
    }
}

/** A friend code field: capitals, no suggestions, a dash or space allowed as typed. */
@Composable
private fun CodeField(code: String, onChange: (String) -> Unit) {
    val p = LocalPalette.current
    Box(
        Modifier.fillMaxWidth().height(52.dp).clip(RoundedCornerShape(Radius.md)).background(p.fill).padding(horizontal = Space.lg),
        contentAlignment = Alignment.CenterStart,
    ) {
        if (code.isEmpty()) Txt("Friend code, e.g. 7K3M-9QAZ", Type.body, color = p.fg3)
        BasicTextField(
            code, { onChange(it.take(16)) }, Modifier.fillMaxWidth().semantics { contentDescription = "Friend code" },
            textStyle = Type.body.tabular().copy(color = p.fg), singleLine = true, cursorBrush = SolidColor(p.accent),
            // Shown in capitals but kept as typed: a value changed under the keyboard drops keys typed fast.
            visualTransformation = { TransformedText(AnnotatedString(it.text.map { c -> if (c in 'a'..'z') c.uppercaseChar() else c }.joinToString("")), OffsetMapping.Identity) },
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false, keyboardType = KeyboardType.Ascii),
        )
    }
}
