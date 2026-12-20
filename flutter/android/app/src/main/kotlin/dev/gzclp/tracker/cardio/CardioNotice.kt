package dev.gzclp.tracker.cardio

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.graphics.drawable.Icon
import dev.gzclp.tracker.AlarmStore
import dev.gzclp.tracker.Alarms
import dev.gzclp.tracker.Notice
import dev.gzclp.tracker.R
import org.json.JSONObject
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * The Kotlin app's ongoing cardio notification (`app/.../cardio/CardioNotice.kt`): a system chronometer counts up from the logged
 * start, so nothing has to run in the background. The run is kept in [AlarmStore] so a reboot can put it back.
 */
object CardioNotice {
    const val ACTION_STOP = "dev.gzclp.tracker.STOP_CARDIO"
    private const val CHANNEL = "cardio"
    private val time = DateTimeFormatter.ofPattern("h:mm a", Locale.US)

    /** The session in progress: its name, its start in epoch milliseconds and the offset it was logged at. */
    data class Run(val name: String, val start: Long, val offset: Int)

    /** Shows [run], or clears the notification when none is running. */
    fun sync(context: Context, run: Run?) {
        AlarmStore.edit(context) {
            if (run == null) it.remove("cardio") else it.put("cardio", JSONObject().put("name", run.name).put("start", run.start).put("offset", run.offset))
        }
        show(context)
    }

    fun show(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        val run = AlarmStore.read(context).optJSONObject("cardio") ?: return nm.cancel(Notice.CARDIO.id)
        if (!nm.areNotificationsEnabled()) return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, "Cardio in progress", NotificationManager.IMPORTANCE_LOW).apply {
                setSound(null, null)
                enableVibration(false)
            },
        )
        val start = run.getLong("start")
        val startedAt = OffsetDateTime.ofInstant(Instant.ofEpochMilli(start), ZoneOffset.ofTotalSeconds(run.getInt("offset")))
        nm.notify(
            Notice.CARDIO.id,
            Notification.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_rest)
                .setContentTitle(run.getString("name"))
                .setContentText("Started ${time.format(startedAt)}")
                .setWhen(start)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setCategory(Notification.CATEGORY_WORKOUT)
                .setContentIntent(Alarms.openApp(context, 3))
                .addAction(
                    Notification.Action.Builder(Icon.createWithResource(context, R.drawable.ic_stat_rest), "Stop", Alarms.openApp(context, 4, ACTION_STOP))
                        .build(),
                )
                .build(),
        )
    }
}
