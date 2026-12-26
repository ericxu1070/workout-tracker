package dev.gzclp.tracker

import android.app.Activity
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import dev.gzclp.tracker.cardio.CardioNotice
import dev.gzclp.tracker.pass.PassWidgets
import dev.gzclp.tracker.quicklog.QuickLog
import dev.gzclp.tracker.remind.HabitKind
import dev.gzclp.tracker.remind.Reminders
import dev.gzclp.tracker.rest.RestAlarm
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

/** The alarms channel's calls that need no activity (`flutter/lib/platform/alarms.dart`). */
object Alarms {
    const val CHANNEL = "dev.gzclp.tracker/alarms"
    private const val FROM = "from"
    const val ACTION_SCAN = "dev.gzclp.tracker.SCAN_FOOD"
    const val ACTION_START = "dev.gzclp.tracker.START_WORKOUT"
    val ACTIONS = setOf(
        Reminders.ACTION_LOG, QuickLog.ACTION_FOOD, QuickLog.ACTION_WATER, CardioNotice.ACTION_STOP, RestAlarm.ACTION_OPEN, PassWidgets.ACTION_OPEN,
        ACTION_SCAN, ACTION_START,
    )

    /** The actions that write the log by themselves, so only [ours] count. */
    private val WRITES = setOf(QuickLog.ACTION_WATER, ACTION_START)

    /** The running app's end of [CHANNEL], or null while no Flutter engine runs. */
    var dart: MethodChannel? = null

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startRest" -> RestAlarm.start(context, call.argument<Number>("end")!!.toLong(), call.argument<String>("label")!!)
            "cancelRest" -> RestAlarm.cancel(context, call.argument<String>("label"))
            "syncWorkout" -> RestAlarm.sync(
                context, call.argument<String>("title"), call.argument<Number>("start")?.toLong(), call.argument<String>("next"),
                call.argument<Map<String, String>>("log"), call.argument<Map<String, String>>("undo"),
            )
            "scheduleReminder" -> Reminders.schedule(context, HabitKind.valueOf(call.argument<String>("kind")!!), call.argument<List<String>>("times")!!)
            "dismissReminder" -> Reminders.dismiss(context, HabitKind.valueOf(call.argument<String>("kind")!!))
            "syncCardio" -> CardioNotice.sync(
                context,
                call.argument<String>("name")?.let {
                    CardioNotice.Run(it, call.argument<Number>("start")!!.toLong(), call.argument<Number>("offset")!!.toInt())
                },
            )
            "syncQuickLog" -> QuickLog.sync(context, call.argument<Boolean>("on") == true)
            "notificationsAllowed" -> return result.success(allowed(context))
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    private val taps = ArrayDeque<String>()

    /** Keeps the tap [intent] brought, behind any the app has not taken yet. Recents opens the app with the intent of an old tap: that is no tap. */
    fun tapped(context: Context, intent: Intent?) {
        val action = take(intent) ?: return
        if (action in WRITES && !ours(context, intent!!)) return
        if (intent!!.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) taps += action
    }

    /** Whether [opening] made [intent]: any app can open the exported [AppActivity], but only this one can make a [PendingIntent] of its own. */
    @Suppress("DEPRECATION")
    private fun ours(context: Context, intent: Intent) = intent.getParcelableExtra<PendingIntent>(FROM)?.creatorPackage == context.packageName

    fun next(): String? = taps.removeFirstOrNull()

    /** The notification action [intent] carries, taken from it so it is handed over once. */
    fun take(intent: Intent?): String? = intent?.action?.takeIf { it in ACTIONS }?.also { intent.action = null }

    fun allowed(context: Context) = context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    fun settings(context: Context) = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)

    fun openApp(context: Context, code: Int, action: String? = null): PendingIntent =
        PendingIntent.getActivity(context, code, opening(context, action), PendingIntent.FLAG_IMMUTABLE)

    fun opening(context: Context, action: String?): Intent =
        Intent(context, AppActivity::class.java).setAction(action).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP).apply {
            if (action in WRITES) putExtra(FROM, openApp(context, 24))
        }
}

/** What an entry of the icon's menu (`res/xml/shortcuts.xml`) starts: it opens the app as a widget's button does. */
class ShortcutActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(Alarms.opening(this, intent.action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
    }
}

/** Every notification the app posts, under the one id each keeps. */
enum class Notice(val id: Int) { REST(1), WEIGH_IN(2), MEAL(3), STRETCH(4), WATER(5), WORKOUT(6), QUICK_LOG(7), CARDIO(8) }

/** What Dart last asked for, kept in `files/alarms.json` so the receivers can act without the Flutter engine. */
object AlarmStore {
    private fun file(context: Context) = File(context.filesDir, "alarms.json")

    fun read(context: Context): JSONObject = runCatching { JSONObject(file(context).readText()) }.getOrDefault(JSONObject())

    fun edit(context: Context, change: (JSONObject) -> Unit) {
        val json = read(context).also(change)
        val tmp = File(context.filesDir, "alarms.json.tmp")
        tmp.writeText(json.toString())
        tmp.renameTo(file(context))
    }
}
