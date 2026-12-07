package dev.gzclp.tracker.account

import android.app.Activity
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.os.Handler
import android.util.Log
import android.os.Looper
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.google.android.gms.tasks.Tasks
import com.google.firebase.messaging.FirebaseMessaging
import dev.gzclp.tracker.BuildConfig
import dev.gzclp.tracker.log.Store
import dev.gzclp.tracker.ui.AccountBusy
import dev.gzclp.tracker.ui.AccountUi
import dev.gzclp.tracker.ui.BackupState
import dev.gzclp.tracker.ui.Fmt
import java.net.URLEncoder
import java.text.NumberFormat
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneId
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/**
 * The account and its backup as the app uses them. Every request runs on [net], so a slow or missing network never holds up
 * logging or the screen; while signed out nothing is sent at all. [restoreLog] replaces the phone's log with a backup's text
 * (through `Store.restore`, which keeps the replaced log) and returns the entries read.
 */
class AccountModel(private val context: Context, private val store: Store, private val restoreLog: (String) -> Int) {
    private val prefs = context.getSharedPreferences(Account.FILE, Context.MODE_PRIVATE)
    private val api = Supabase(BuildConfig.SUPABASE_URL, BuildConfig.SUPABASE_KEY, transport)
    val account = Account(api, prefs)
    private val backup = Backup(api, account)
    private val lifts = Lifts(api, account, prefs)
    /** The one thread every request runs on, in order; a test waits on it to know no request is still in flight. */
    internal val net = Executors.newSingleThreadExecutor()
    private val onNet = net.asCoroutineDispatcher()
    private val main = Handler(Looper.getMainLooper())
    val social = SocialModel(Social(api, account), account, prefs, net, main, engaged = ::engaged)
    val challenges = ChallengesModel(Challenges(api, account), account, dev.gzclp.tracker.Prefs(context).challengesSeen, net, main, engaged = ::engaged)
    private val later = Runnable { backUp(byUser = false) }
    /** A wait on the connection or the server ends by itself once a connection returns, while the app runs, with no tap needed. */
    private val retry = Runnable { if (saved() in WAITS) backUp(byUser = false) }

    var ui by mutableStateOf(show(null, null))
        private set

    private val online = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            main.removeCallbacks(retry)
            main.postDelayed(retry, RETRY_MS)
        }
    }

    init {
        runCatching { context.getSystemService(ConnectivityManager::class.java)?.registerDefaultNetworkCallback(online) }
    }

    /**
     * Stops every timer and callback that could queue a request, lets [net] finish what it holds, then stops it. For
     * [dev.gzclp.tracker.AppModel.reset]: a dropped model's request never runs into the next test. Throws when a request is still
     * running after 10 seconds, so a test that leaves one held fails instead of leaking it.
     */
    internal fun close() {
        main.removeCallbacks(later)
        main.removeCallbacks(retry)
        runCatching { context.getSystemService(ConnectivityManager::class.java)?.unregisterNetworkCallback(online) }
        net.shutdown()
        check(net.awaitTermination(10, TimeUnit.SECONDS)) { "A request was still running 10 s after the model was dropped" }
    }

    /** Push is on and the user just sent or accepted a first request, or joined or started a first challenge: MainActivity asks to notify, then clears it. */
    var askNotifications by mutableStateOf(false)

    /** The target ([Push.SOCIAL], [Push.friend], [Push.challenge]) of a notification the user tapped: MainActivity opens it, then clears it. */
    var opening by mutableStateOf<String?>(null)

    /** A new log line: backs up once logging pauses for [QUIET_MS], so a workout's sets go up together. */
    fun backupLater() {
        if (account.session == null) return
        main.removeCallbacks(later)
        main.postDelayed(later, QUIET_MS)
    }

    /** The app came to the front: catch up on anything logged while it could not send. */
    fun refresh() {
        ui = show(ui.busy, ui.notice, ui.noticeFrom)
        backUp(byUser = false)
        challenges.load()
        registerPush()
    }

    /** A push about the screen in front ([Push.screen]): read it again instead of notifying. */
    fun reload() {
        val s = Push.screen ?: return
        when {
            s == Push.SOCIAL -> { social.load(); challenges.load() }
            s.startsWith("friend/") -> social.openFriend(s.substringAfter('/'))
            s.startsWith("challenge/") -> { challenges.load(); challenges.open(s.substringAfter('/')) }
        }
    }

    /**
     * With push on and someone signed in, hands this phone's token to the server once per token and sign-in, replacing the one sent
     * before. [token] is one Firebase just made; without it Firebase is asked. A phone without Play services gets no token and stays quiet.
     */
    fun registerPush(token: String? = null) {
        if (account.session == null || !Push.start(context)) return
        Push.channels(context)
        if (token != null) return net.execute { sendToken(token) }
        runCatching { FirebaseMessaging.getInstance().token.addOnSuccessListener { t -> net.execute { sendToken(t) } } }
    }

    private fun sendToken(t: String) {
        val old = prefs.getString(PUSH_TOKEN, null)
        if (old == t || account.session == null) return
        runCatching {
            if (old != null) account.call { api.rest("DELETE", "push_tokens?token=eq.${enc(old)}", it) }
            account.call { api.rest("POST", "push_tokens", it, buildJsonObject { put("token", t) }.toString(), "return=minimal") }.orWait("Push token")
            prefs.edit().putString(PUSH_TOKEN, t).apply()
        }
    }

    /** This phone's token is no longer anyone's: Firebase drops it, so a row the server could not be told about stops working too. */
    private fun dropPush() {
        if (Push.start(context)) runCatching { Tasks.await(FirebaseMessaging.getInstance().deleteToken()) }
    }

    private fun engaged() {
        if (!Push.on || prefs.getBoolean(PUSH_ASKED, false)) return
        prefs.edit().putBoolean(PUSH_ASKED, true).apply()
        askNotifications = true
    }

    /**
     * Sends what the backup lacks. On its own ([byUser] false) it holds off after Delete backup, for a few hours after
     * `server_full`, and while the backup needs the user to choose; Back up now always tries, and turns it back on.
     */
    fun backUp(byUser: Boolean = true) {
        if (account.session == null) return
        if (byUser) {
            if (ui.busy != null) return
            prefs.edit().putBoolean(AUTO, true).apply()
            ui = show(AccountBusy.BackingUp, null)
        } else if (!prefs.getBoolean(AUTO, true) || prefs.getLong(WAIT_UNTIL, 0) > System.currentTimeMillis() || saved() in HOLD) {
            return
        }
        net.execute {
            attempt()
            main.post { ui = show(if (byUser) null else ui.busy, ui.notice, ui.noticeFrom) }
        }
    }

    /**
     * Google's sheet over [activity], then Supabase; a backup run follows, which also finds a backup made on another phone. Runs on
     * the main thread whatever [kotlinx.coroutines.CoroutineDispatcher] the caller's scope has, so [ui] is never written from [net].
     */
    suspend fun signIn(activity: Activity) = withContext(Dispatchers.Main.immediate) {
        if (ui.busy != null) return@withContext
        ui = show(AccountBusy.SigningIn, null)
        val notice = try {
            val id = google(activity)
            withContext(onNet) {
                account.signIn(id.idToken, id.nonce)
                // Whatever was saved about a backup belonged to whoever signed in before.
                prefs.edit().remove(STATE).remove(SEQ).remove(LAST).remove(WAIT_UNTIL).remove(Lifts.SENT).remove(LIFTS_FULL).remove(SocialModel.SENT_TO).remove(PUSH_TOKEN).putBoolean(AUTO, true).apply()
            }
            social.reset()
            challenges.reset()
            challenges.load()
            registerPush()
            ui = show(AccountBusy.BackingUp, null)
            withContext(onNet) { attempt() }
            null
        } catch (e: CancellationException) {
            ui = show(null, null)
            throw e
        } catch (e: SignInCancelled) {
            null
        } catch (e: Waits) {
            if (e.offline) "No connection, so you are not signed in." else "The server did not answer, so you are not signed in."
        } catch (e: Exception) {
            Log.w(TAG, "sign-in failed: ${e.javaClass.name}")
            "Could not sign in. Try again in a minute."
        }
        ui = show(null, notice)
    }

    /** The screen that showed the notice has closed. */
    fun clearNotice() {
        if (ui.notice != null) ui = ui.copy(notice = null)
    }

    /** Forgets the session on this phone at once; the server and Google's account choice are told after, if they can be. */
    fun signOut() {
        main.removeCallbacks(later)
        val pushToken = prefs.getString(PUSH_TOKEN, null)
        val s = account.signOut()
        prefs.edit().clear().apply()
        social.reset()
        challenges.reset()
        ui = show(null, null)
        net.execute {
            if (s != null && pushToken != null) runCatching { api.rest("DELETE", "push_tokens?token=eq.${enc(pushToken)}", s.access) }
            dropPush()
            s?.let(account::logout)
            runBlocking { forget(context) }
        }
    }

    /** Replaces this phone's log with the backup. An empty or unreadable backup changes nothing. */
    fun restore() = act(AccountBusy.Restoring, "nothing changed") {
        val text = backup.download()
        if (text.isEmpty()) return@act "Your backup is empty, so nothing changed."
        val n = try {
            restoreLog(text)
        } catch (e: IllegalArgumentException) {
            return@act "Your backup holds no program, so nothing changed."
        }
        attempt()
        "Restored ${count(n)} log ${if (n == 1) "entry" else "entries"} from your backup."
    }

    /** "Keep this phone's log": the backup and the lifts are deleted, and this phone's log and lifts go up in their place. */
    fun keepPhone() = act(AccountBusy.BackingUp, "your backup was not changed") {
        backup.delete()
        lifts.cleared()
        prefs.edit().putBoolean(AUTO, true).apply()
        attempt()
        null
    }

    /** Deletes the backup and the lifts friends see, and stops sending either until Back up now. */
    fun deleteBackup() = act(AccountBusy.Deleting, "nothing was deleted") {
        backup.delete()
        lifts.cleared()
        prefs.edit().putBoolean(AUTO, false).remove(LAST).remove(SEQ).putString(STATE, BackupState.Off.name).apply()
        null
    }

    /** Deletes the account and all it holds on the server, then signs out here. */
    fun deleteAccount() = act(AccountBusy.Deleting, "nothing was deleted") {
        backup.deleteAccount()
        prefs.edit().clear().apply()
        dropPush()
        main.post { social.reset(); challenges.reset() }
        runBlocking { forget(context) }
        "Your account was deleted. Your log stays on this phone."
    }

    /** Runs [work] on [net] as [busy]; its answer, or why it could not finish ("..., so [unchanged]."), becomes the notice. */
    private fun act(busy: AccountBusy, unchanged: String, work: () -> String?) {
        if (account.session == null || ui.busy != null) return
        main.removeCallbacks(later)
        ui = show(busy, null)
        net.execute {
            val notice = try {
                work()
            } catch (e: Waits) {
                if (e.offline) "No connection, so $unchanged." else "The server did not answer, so $unchanged."
            } catch (e: Expired) {
                "Sign in again first, so $unchanged."
            } catch (e: SignedOut) {
                null
            } catch (e: Exception) {
                Log.w(TAG, "$busy failed: ${e.javaClass.name}")
                "Could not finish, so $unchanged. Try again in a minute."
            }
            main.post { ui = show(null, notice, busy.takeIf { notice != null }) }
        }
    }

    /**
     * One backup run on [net], saving how it ended, then the lifts friends see. Never throws: every way it stops is a state the screen
     * explains. Lifts follow a backup that holds this phone's whole log only, so a phone that has not chosen between two logs
     * never changes what friends see.
     */
    private fun attempt() {
        val (state, seq) = try {
            when (val r = backup.run(store.bytes())) {
                is BackupResult.Done -> {
                    prefs.edit().putLong(LAST, System.currentTimeMillis()).apply()
                    when (lifts.sync(store.state.value, OffsetDateTime.now())) {
                        LiftsResult.Done -> {
                            prefs.edit().remove(LIFTS_FULL).apply()
                            BackupState.Idle to null
                        }
                        LiftsResult.Full -> {
                            prefs.edit().putBoolean(LIFTS_FULL, true).apply()
                            BackupState.Idle to null
                        }
                        LiftsResult.ServerFull -> {
                            prefs.edit().putLong(WAIT_UNTIL, System.currentTimeMillis() + SERVER_FULL_WAIT_MS).apply()
                            BackupState.ServerBusy to null
                        }
                    }
                }
                is BackupResult.Diverged -> BackupState.Diverged to r.lines
                BackupResult.Full -> BackupState.Full to null
                BackupResult.ServerFull -> {
                    prefs.edit().putLong(WAIT_UNTIL, System.currentTimeMillis() + SERVER_FULL_WAIT_MS).apply()
                    BackupState.ServerBusy to null
                }
                is BackupResult.Stuck -> BackupState.Stuck to r.seq
            }
        } catch (e: SignedOut) {
            return
        } catch (e: Expired) {
            return
        } catch (e: Waits) {
            (if (e.offline) BackupState.Offline else BackupState.Unavailable) to null
        } catch (e: Exception) {
            // An answer this app cannot read: the server's, so it only waits.
            BackupState.Unavailable to null
        }
        if (account.session == null) return
        val edit = prefs.edit().putString(STATE, state.name)
        if (seq != null) edit.putLong(SEQ, seq) else edit.remove(SEQ)
        edit.apply()
    }

    private fun saved() = prefs.getString(STATE, null)?.let { runCatching { BackupState.valueOf(it) }.getOrNull() } ?: BackupState.Idle

    private fun show(busy: AccountBusy?, notice: String?, noticeFrom: AccountBusy? = null): AccountUi {
        val s = account.session
        return AccountUi(
            signedIn = s != null,
            email = s?.email,
            name = s?.name,
            busy = busy,
            backup = if (account.expired) BackupState.Expired else saved(),
            lastBackup = prefs.getLong(LAST, 0).takeIf { it > 0 }?.let {
                val t = Instant.ofEpochMilli(it).atZone(ZoneId.systemDefault()).toOffsetDateTime()
                "${Fmt.date(t)}, ${Fmt.time(t)}"
            },
            seq = prefs.getLong(SEQ, 0).takeIf { it > 0 },
            notice = notice,
            noticeFrom = noticeFrom,
            liftsFull = prefs.getBoolean(LIFTS_FULL, false),
        )
    }

    companion object {
        /** How long logging must pause before new lines go up. */
        const val QUIET_MS = 20_000L
        /** How long backup waits after `server_full` before trying on its own again. */
        const val SERVER_FULL_WAIT_MS = 3 * 60 * 60 * 1000L
        private const val TAG = "Account"
        private const val STATE = "backup"
        private const val SEQ = "backupSeq"
        private const val LAST = "lastBackup"
        private const val AUTO = "autoBackup"
        private const val WAIT_UNTIL = "backupWaitUntil"
        private const val LIFTS_FULL = "liftsFull"
        private const val PUSH_TOKEN = "pushToken"
        private const val PUSH_ASKED = "pushAsked"
        /** States only the user can move on from, so a run on its own does not try. */
        private val HOLD = setOf(BackupState.Full, BackupState.Diverged, BackupState.Stuck)
        /** The waits a returning connection may end. */
        private val WAITS = setOf(BackupState.Offline, BackupState.Unavailable)
        /** How long after a connection returns backup tries again, so the network is ready to use. */
        const val RETRY_MS = 2_000L

        /** Test seams: no test reaches the network or Google's sheet. */
        @Volatile var transport: Transport = Http
        @Volatile var google: suspend (Activity) -> GoogleId = GoogleSignIn::request
        @Volatile var forget: suspend (Context) -> Unit = GoogleSignIn::forget

        private fun count(n: Int) = NumberFormat.getIntegerInstance(Locale.US).format(n)

        private fun enc(s: String) = URLEncoder.encode(s, "UTF-8")
    }
}
