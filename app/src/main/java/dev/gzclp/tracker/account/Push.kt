package dev.gzclp.tracker.account

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import dev.gzclp.tracker.BuildConfig
import dev.gzclp.tracker.MainActivity
import dev.gzclp.tracker.R
import dev.gzclp.tracker.ui.iso

/** A push as this phone shows it: one sentence on [channel]; a tap opens [target]; [tag] keeps one notification per sender or challenge. */
data class Note(val channel: String, val text: String, val target: String, val tag: String)

/**
 * Notifications about Social through Firebase Cloud Messaging (`supabase/README.md`, "Push"). Off unless the build holds all four
 * Firebase values: then Firebase never starts, no token is made, and nothing here runs. The server sends data only, so this phone words
 * each notification and picks its channel, and Android's own switch for each channel is the setting.
 */
object Push {
    const val FRIENDS = "friends"
    const val CHALLENGES = "challenges"
    const val ACTION_OPEN = "dev.gzclp.tracker.OPEN_PUSH"
    const val EXTRA_TARGET = "target"

    /** A notification's target: the Social tab, a friend's page, or a challenge's page. */
    const val SOCIAL = "social"
    fun friend(id: String) = "friend/$id"
    fun challenge(id: String) = "challenge/$id"

    /** Firebase's options from the four values, or null when any is empty: push is off. */
    fun options(projectId: String, appId: String, apiKey: String, senderId: String): FirebaseOptions? =
        if (listOf(projectId, appId, apiKey, senderId).any(String::isBlank)) null
        else FirebaseOptions.Builder().setProjectId(projectId).setApplicationId(appId).setApiKey(apiKey).setGcmSenderId(senderId).build()

    private val options by lazy { options(BuildConfig.FIREBASE_PROJECT_ID, BuildConfig.FIREBASE_APP_ID, BuildConfig.FIREBASE_API_KEY, BuildConfig.FIREBASE_SENDER_ID) }

    val on: Boolean get() = options != null

    /** Starts Firebase once, when push is on; false, and nothing started, when it is off. */
    @Synchronized
    fun start(context: Context): Boolean {
        val o = options ?: return false
        if (FirebaseApp.getApps(context).isEmpty()) FirebaseApp.initializeApp(context.applicationContext, o)
        return true
    }

    /** The target on screen, kept by MainActivity, and whether the app is in front. */
    @Volatile var screen: String? = null
    @Volatile var resumed = false

    /** Whether a push for [note] should read the screen again instead of notifying: its own screen, or Social, which lists everything, is in front. */
    fun refreshes(note: Note): Boolean = resumed && screen.let { it == note.target || it == SOCIAL }

    private const val ID = "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
    private val UUID = Regex(ID)
    private val PAGE = Regex("(friend|challenge)/$ID")

    /** The target [intent] asks to open, or null when it is not an [ACTION_OPEN] for one of ours: MainActivity is exported, so any app may send one. */
    fun opening(intent: Intent): String? =
        intent.getStringExtra(EXTRA_TARGET)?.takeIf { intent.action == ACTION_OPEN && (it == SOCIAL || PAGE.matches(it)) }

    /**
     * What a push's [data] says to [me], the user signed in here, or null when it is not for them (sent before a sign-out, to a phone
     * another account has now) or not one this app knows. The name was typed on someone else's phone: at most 40 characters, shown isolated.
     */
    fun note(data: Map<String, String>, me: String?): Note? {
        if (me == null || data["to"] != me) return null
        val name = data["name"]?.let { Lifts.clean(it) }?.let { s -> s.codePoints().limit(40).toArray().let { String(it, 0, it.size) } }
            ?.takeIf { it.isNotBlank() }?.let(::iso) ?: return null
        val user = data["user"]?.takeIf(UUID::matches)
        val challenge = data["challenge"]?.takeIf(UUID::matches)
        val mine = data["mine"] == "true"
        return when (data["type"]) {
            "friend_request" -> user?.let { Note(FRIENDS, "$name sent you a friend request.", SOCIAL, "request/$it") }
            "friend_accepted" -> user?.let { Note(FRIENDS, "$name accepted your friend request.", friend(it), friend(it)) }
            "challenge_invite" -> challenge?.let { Note(CHALLENGES, "$name invited you to a challenge.", challenge(it), challenge(it)) }
            "challenge_joined" -> challenge?.let {
                Note(CHALLENGES, if (mine) "$name joined your challenge." else "$name joined a challenge you are in.", challenge(it), challenge(it))
            }
            "challenge_ended" -> challenge?.let {
                val place = data["place"]?.toIntOrNull()?.takeIf { p -> p > 0 }
                val of = data["of"]?.toIntOrNull()?.takeIf { n -> place != null && n >= place }
                val ended = if (mine) "Your challenge ended" else "$name's challenge ended"
                val text = if (place == null) ended else "$ended and you finished ${ordinal(place)}${of?.let { n -> " of $n" }.orEmpty()}"
                Note(CHALLENGES, "$text.", challenge(it), challenge(it))
            }
            else -> null
        }
    }

    internal fun ordinal(n: Int) = "$n" + when {
        n % 100 in 11..13 -> "th"
        n % 10 == 1 -> "st"
        n % 10 == 2 -> "nd"
        n % 10 == 3 -> "rd"
        else -> "th"
    }

    /** Posts [n], replacing an earlier one with its tag without sounding again. Nothing when notifications are off for the app; Android drops it when its channel is off. */
    fun post(context: Context, n: Note) {
        val nm = context.getSystemService(NotificationManager::class.java)
        channels(context)
        if (!nm.areNotificationsEnabled()) return
        val open = Intent(context, MainActivity::class.java).setAction(ACTION_OPEN).putExtra(EXTRA_TARGET, n.target).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        nm.notify(
            n.tag, 0,
            Notification.Builder(context, n.channel)
                .setSmallIcon(R.drawable.ic_stat_social)
                .setContentText(n.text)
                .setStyle(Notification.BigTextStyle().bigText(n.text))
                .setCategory(Notification.CATEGORY_SOCIAL)
                .setAutoCancel(true)
                .setOnlyAlertOnce(true)
                .setContentIntent(PendingIntent.getActivity(context, n.tag.hashCode(), open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
                .build(),
        )
    }

    fun channels(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(FRIENDS, "Friends", NotificationManager.IMPORTANCE_DEFAULT))
        nm.createNotificationChannel(NotificationChannel(CHALLENGES, "Challenges", NotificationManager.IMPORTANCE_DEFAULT))
    }
}
