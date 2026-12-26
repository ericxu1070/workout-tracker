package dev.gzclp.tracker.rest

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import dev.gzclp.tracker.AlarmStore
import dev.gzclp.tracker.Alarms
import dev.gzclp.tracker.Notice
import dev.gzclp.tracker.R
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * The workout notification: while a workout with a clock is open, one ongoing, silent notification shows its time so far
 * and, while resting, the rest counting down, both on the system's chronometers, so nothing wakes each second. An exact,
 * idle-allowed alarm wakes [RestAlarmReceiver] as the rest ends, which posts "Rest over" on a high channel that buzzes once, over
 * any app in front. The workout and the armed rest live in [AlarmStore], so a receiver or a reboot can show them without Dart.
 */
object RestAlarm {
    const val CHANNEL_DONE = "rest_done"
    const val CHANNEL_WORKOUT = "workout_quiet"
    val OLD_CHANNELS = listOf("rest_countdown")

    /** A tap on the notification: Dart opens the workout. */
    const val ACTION_OPEN = "dev.gzclp.tracker.OPEN_WORKOUT"

    /** A tap on Log or Undo, its set named by the intent's data. */
    const val ACTION_TAP = "dev.gzclp.tracker.TAP_SET"
    val pattern = longArrayOf(0, 450, 200, 450, 200, 450)

    /** Keeps the open workout, its day's [title], its [start] in epoch milliseconds, its [next] set and its [log] and [undo] buttons, or with none ends it and its rest. */
    fun sync(
        context: Context, title: String?, start: Long?, next: String? = null, log: Map<String, String>? = null, undo: Map<String, String>? = null,
    ) {
        AlarmStore.edit(context) {
            if (title == null || start == null) {
                it.remove("workout")
                it.remove("rest")
            } else {
                it.put(
                    "workout",
                    JSONObject().put("title", title).put("start", start).putOpt("next", next)
                        .putOpt("log", log?.let(::JSONObject)).putOpt("undo", undo?.let(::JSONObject)),
                )
            }
        }
        if (title == null || start == null) context.getSystemService(AlarmManager::class.java).cancel(alarmIntent(context))
        show(context)
    }

    fun start(context: Context, end: Long, label: String) {
        AlarmStore.edit(context) { it.put("rest", JSONObject().put("end", end).put("label", label)) }
        arm(context, end)
        show(context)
    }

    /** After a reboot, which clears every alarm: arms the rest again while it still runs, and shows the workout. */
    fun restore(context: Context) {
        AlarmStore.read(context).optJSONObject("rest")?.getLong("end")?.takeIf { it > System.currentTimeMillis() }
            ?.let { arm(context, it) }
        show(context)
    }

    private fun arm(context: Context, end: Long) {
        val am = context.getSystemService(AlarmManager::class.java)
        val trigger = SystemClock.elapsedRealtime() + (end - System.currentTimeMillis())
        if (am.canScheduleExactAlarms()) {
            am.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, alarmIntent(context))
        } else {
            am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, alarmIntent(context))
        }
    }

    /** Ends the rest; with [label], only when [label] names the set that started it. */
    fun cancel(context: Context, label: String? = null) {
        if (label != null && AlarmStore.read(context).optJSONObject("rest")?.optString("label") != label) return
        AlarmStore.edit(context) { it.remove("rest") }
        context.getSystemService(AlarmManager::class.java).cancel(alarmIntent(context))
        show(context)
    }

    internal fun fire(context: Context) {
        if (AlarmStore.read(context).optJSONObject("rest") == null) return
        AlarmStore.edit(context) { it.remove("rest") }
        show(context, over = true)
    }

    /**
     * Hands [tap] to the running app, the only writer of the log, then calls [done]. With no app running, or when it fails to
     * write, nothing is logged, and the buttons give way to one that opens the workout: a receiver may not open it itself.
     */
    internal fun tap(context: Context, tap: String, done: () -> Unit) {
        fun lost() {
            AlarmStore.edit(context) { it.optJSONObject("workout")?.put("lost", true) }
            show(context)
            done()
        }
        val dart = Alarms.dart ?: return lost()
        dart.invokeMethod("tap", tap, object : MethodChannel.Result {
            override fun success(result: Any?) = done()
            override fun error(code: String, message: String?, details: Any?) = lost()
            override fun notImplemented() = lost()
        })
    }

    private fun buttons(context: Context, workout: JSONObject): List<Notification.Action> {
        fun button(label: String, intent: PendingIntent) =
            Notification.Action.Builder(Icon.createWithResource(context, R.drawable.ic_stat_rest), label, intent).build()
        if (workout.optBoolean("lost")) return listOf(button("Not saved: open workout", Alarms.openApp(context, 0, ACTION_OPEN)))
        return listOfNotNull(workout.optJSONObject("log"), workout.optJSONObject("undo")).map {
            val tap = Intent(context, RestAlarmReceiver::class.java).setAction(ACTION_TAP)
                .setData(Uri.fromParts("set", it.getString("tap"), null)).addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
            button(it.getString("label"), PendingIntent.getBroadcast(context, 0, tap, PendingIntent.FLAG_IMMUTABLE))
        }
    }

    /** Shows the workout and its rest as [AlarmStore] holds them, [over] as the rest has just run out; clears it with neither. */
    fun show(context: Context, over: Boolean = false) {
        val nm = context.getSystemService(NotificationManager::class.java)
        val store = AlarmStore.read(context)
        val now = System.currentTimeMillis()
        val workout = store.optJSONObject("workout")
        val rest = store.optJSONObject("rest")?.takeIf { it.getLong("end") > now }
        if (workout == null && rest == null && !over) return nm.cancel(Notice.REST.id)
        if (!nm.areNotificationsEnabled()) return
        channels(nm)
        val title = when {
            rest != null -> rest.getString("label")
            over -> "Rest over"
            else -> workout!!.getString("title")
        }
        val n = Notification.Builder(context, if (over) CHANNEL_DONE else CHANNEL_WORKOUT)
            .setSmallIcon(R.drawable.ic_stat_rest)
            .setContentTitle(title)
            .setContentText(workout?.optString("next")?.ifEmpty { null } ?: if (over) "Start the next set." else null)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setCategory(if (over) Notification.CATEGORY_ALARM else Notification.CATEGORY_WORKOUT)
            .setContentIntent(Alarms.openApp(context, 0, ACTION_OPEN))
            .setShowWhen(over && workout != null)
            .setUsesChronometer(over && workout != null)
            .setWhen(workout?.getLong("start") ?: now)
            .setOnlyAlertOnce(!over)
            .setOngoing(workout != null || rest != null)
            .setAutoCancel(workout == null)
        workout?.let { buttons(context, it) }?.forEach(n::addAction)
        if (workout != null || rest != null) {
            n.setStyle(Notification.DecoratedCustomViewStyle()).setCustomContentView(views(context, title, workout, rest, now))
        }
        nm.notify(Notice.REST.id, n.build())
    }

    /** The title, the time since [workout] started, its next set and the time left in [rest], on chronometers that count by themselves. */
    fun views(context: Context, title: String, workout: JSONObject?, rest: JSONObject?, now: Long) =
        RemoteViews(context.packageName, R.layout.notice_workout).apply {
            val clock = SystemClock.elapsedRealtime()
            setTextViewText(R.id.title, title)
            setViewVisibility(R.id.elapsed, if (workout == null) View.GONE else View.VISIBLE)
            if (workout != null) setChronometer(R.id.elapsed, clock - (now - workout.getLong("start")), "Elapsed %s", true)
            val next = workout?.optString("next").orEmpty()
            setViewVisibility(R.id.next, if (next.isEmpty()) View.GONE else View.VISIBLE)
            setTextViewText(R.id.next, next)
            setViewVisibility(R.id.rest, if (rest == null) View.GONE else View.VISIBLE)
            if (rest != null) {
                setChronometer(R.id.rest, clock + (rest.getLong("end") - now), null, true)
                setChronometerCountDown(R.id.rest, true)
            }
        }

    private fun channels(nm: NotificationManager) {
        OLD_CHANNELS.forEach(nm::deleteNotificationChannel)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_DONE, "Rest over", NotificationManager.IMPORTANCE_HIGH).apply {
                enableVibration(true)
                vibrationPattern = pattern
                setSound(null, null)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            },
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_WORKOUT, "Workout", NotificationManager.IMPORTANCE_DEFAULT).apply {
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            },
        )
    }

    private fun alarmIntent(context: Context) = PendingIntent.getBroadcast(
        context, 0, Intent(context, RestAlarmReceiver::class.java),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
}

class RestAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != RestAlarm.ACTION_TAP) return RestAlarm.fire(context)
        val pending: PendingResult? = goAsync()
        RestAlarm.tap(context, intent.data!!.schemeSpecificPart) { pending?.finish() }
    }
}
