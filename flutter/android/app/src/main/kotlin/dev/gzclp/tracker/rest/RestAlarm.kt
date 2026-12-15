package dev.gzclp.tracker.rest

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.VibratorManager
import dev.gzclp.tracker.AlarmStore
import dev.gzclp.tracker.Alarms
import dev.gzclp.tracker.Notice
import dev.gzclp.tracker.R
import org.json.JSONObject

/**
 * The Kotlin app's rest timer (`app/.../rest/RestAlarm.kt`): an exact, idle-allowed alarm wakes [RestAlarmReceiver], which vibrates
 * and posts "Rest over"; a countdown notification shows while resting. The armed rest lives in [AlarmStore] in place of the Kotlin
 * app's `rest_end` and `rest_label` prefs.
 */
object RestAlarm {
    private const val CHANNEL_DONE = "rest_done"
    private const val CHANNEL_COUNT = "rest_countdown"

    /** A tap on either rest notification: Dart opens the workout. */
    const val ACTION_OPEN = "dev.gzclp.tracker.OPEN_WORKOUT"
    private val pattern = longArrayOf(0, 450, 200, 450, 200, 450)

    fun start(context: Context, end: Long, label: String) {
        AlarmStore.edit(context) { it.put("rest", JSONObject().put("end", end).put("label", label)) }
        val am = context.getSystemService(AlarmManager::class.java)
        val trigger = SystemClock.elapsedRealtime() + (end - System.currentTimeMillis())
        if (am.canScheduleExactAlarms()) {
            am.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, alarmIntent(context))
        } else {
            am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, trigger, alarmIntent(context))
        }
        channels(context)
        notify(context, countdown(context, end, label))
    }

    /** Ends the rest; with [label], only when [label] names the set that started it. */
    fun cancel(context: Context, label: String? = null) {
        if (label != null && AlarmStore.read(context).optJSONObject("rest")?.optString("label") != label) return
        AlarmStore.edit(context) { it.remove("rest") }
        context.getSystemService(AlarmManager::class.java).cancel(alarmIntent(context))
        context.getSystemService(NotificationManager::class.java).cancel(Notice.REST.id)
    }

    internal fun fire(context: Context) {
        if (AlarmStore.read(context).optJSONObject("rest") == null) return
        AlarmStore.edit(context) { it.remove("rest") }
        channels(context)
        @Suppress("DEPRECATION")
        context.getSystemService(VibratorManager::class.java).defaultVibrator.vibrate(
            VibrationEffect.createWaveform(pattern, -1),
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build(),
        )
        notify(
            context,
            Notification.Builder(context, CHANNEL_DONE)
                .setSmallIcon(R.drawable.ic_stat_rest)
                .setContentTitle("Rest over")
                .setContentText("Start the next set.")
                .setCategory(Notification.CATEGORY_ALARM)
                .setContentIntent(Alarms.openApp(context, 0, ACTION_OPEN))
                .setAutoCancel(true)
                .build(),
        )
    }

    private fun countdown(context: Context, end: Long, label: String) =
        Notification.Builder(context, CHANNEL_COUNT)
            .setSmallIcon(R.drawable.ic_stat_rest)
            .setContentTitle("Resting")
            .setContentText(label)
            .setWhen(end)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setChronometerCountDown(true)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(Alarms.openApp(context, 0, ACTION_OPEN))
            .build()

    private fun notify(context: Context, n: Notification) {
        val nm = context.getSystemService(NotificationManager::class.java)
        if (nm.areNotificationsEnabled()) nm.notify(Notice.REST.id, n)
    }

    private fun channels(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_DONE, "Rest over", NotificationManager.IMPORTANCE_HIGH).apply {
                enableVibration(true)
                vibrationPattern = pattern
                setSound(null, null)
            },
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_COUNT, "Rest countdown", NotificationManager.IMPORTANCE_LOW).apply {
                setSound(null, null)
                enableVibration(false)
            },
        )
    }

    private fun alarmIntent(context: Context) = PendingIntent.getBroadcast(
        context, 0, Intent(context, RestAlarmReceiver::class.java),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
}

class RestAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = RestAlarm.fire(context)
}
