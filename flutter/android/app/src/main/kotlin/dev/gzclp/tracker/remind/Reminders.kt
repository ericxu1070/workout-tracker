package dev.gzclp.tracker.remind

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import dev.gzclp.tracker.AlarmStore
import dev.gzclp.tracker.Alarms
import dev.gzclp.tracker.Notice
import dev.gzclp.tracker.R
import dev.gzclp.tracker.cardio.CardioNotice
import dev.gzclp.tracker.quicklog.QuickLog
import dev.gzclp.tracker.rest.RestAlarm
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit

/** Request codes, channels and marks as in the Kotlin app's `remind/Habit.kt`; each kind posts under the [Notice] of its name. */
enum class HabitKind(val requestCode: Int, val channelId: String, val channelName: String, val icon: Int) {
    WEIGH_IN(1, "weigh_in", "Weigh-in reminder", R.drawable.ic_stat_weight),
    MEAL(2, "meal", "Meal reminder", R.drawable.ic_stat_meal),
    STRETCH(3, "stretch", "Stretch reminder", R.drawable.ic_stat_stretch),
    WATER(4, "water", "Water reminder", R.drawable.ic_stat_water),
    WORKOUT(5, "workout", "Workout reminder", R.drawable.ic_stat_rest);

    val notice: Notice get() = Notice.valueOf(name)
}

/**
 * The Kotlin app's `remind/HabitAlarm.kt` with the times chosen in Dart: each kind keeps the local date-times Dart last sent, and
 * its alarm is armed for the first one still ahead, read in the phone's zone at arming time. A fired reminder posts and arms the
 * next. Dart drops a time once its reminder no longer applies, which is what the Kotlin app checks when the alarm fires.
 */
object Reminders {
    const val ACTION_LOG = "dev.gzclp.tracker.LOG_WEIGHT"
    const val WINDOW_MS = 10 * 60 * 1000L
    private const val WATER_GAP_MIN = 90L

    fun schedule(context: Context, kind: HabitKind, times: List<String>) {
        AlarmStore.edit(context) { json ->
            json.put("reminders", (json.optJSONObject("reminders") ?: JSONObject()).put(kind.name, JSONArray(times)))
        }
        arm(context, kind)
    }

    fun armAll(context: Context) = HabitKind.entries.forEach { arm(context, it) }

    fun dismiss(context: Context, kind: HabitKind) =
        context.getSystemService(NotificationManager::class.java).cancel(kind.notice.id)

    private fun times(context: Context, kind: HabitKind): List<LocalDateTime> {
        val list = AlarmStore.read(context).optJSONObject("reminders")?.optJSONArray(kind.name) ?: return emptyList()
        return (0 until list.length()).map { LocalDateTime.parse(list.getString(it)) }
    }

    private fun arm(context: Context, kind: HabitKind, now: ZonedDateTime = ZonedDateTime.now()) {
        val am = context.getSystemService(AlarmManager::class.java)
        val at = times(context, kind).map { it.atZone(now.zone) }.filter { it.isAfter(now) }.minOrNull()
        if (at == null) return am.cancel(alarmIntent(context, kind))
        am.setWindow(AlarmManager.RTC_WAKEUP, at.toInstant().toEpochMilli(), WINDOW_MS, alarmIntent(context, kind))
    }

    internal fun fire(context: Context, kind: HabitKind, now: ZonedDateTime = ZonedDateTime.now()) {
        arm(context, kind, now)
        if (times(context, kind).isEmpty()) return
        if (!context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()) return
        when (kind) {
            HabitKind.WEIGH_IN -> post(context, kind, "No weigh-in today", "Weigh in before breakfast.", Alarms.openApp(context, 1, ACTION_LOG))
            HabitKind.MEAL -> {
                val meal = when (now.hour) {
                    in 4..10 -> "breakfast"
                    in 11..15 -> "lunch"
                    else -> "dinner"
                }
                post(context, kind, "No $meal logged", "Take a photo before you eat.", Alarms.openApp(context, 0))
            }
            HabitKind.STRETCH -> post(context, kind, "No stretch today", "Start a stretch routine.", Alarms.openApp(context, 0))
            HabitKind.WORKOUT -> post(context, kind, "Workout today", "Start today's workout.", Alarms.openApp(context, 0))
            HabitKind.WATER -> {
                val last = AlarmStore.read(context).optLong("waterReminded", 0).takeIf { it > 0 }?.let { Instant.ofEpochMilli(it).atZone(now.zone) }
                if (last != null && last.toLocalDate() == now.toLocalDate() && ChronoUnit.MINUTES.between(last, now) in 0 until WATER_GAP_MIN) return
                AlarmStore.edit(context) { it.put("waterReminded", now.toInstant().toEpochMilli()) }
                post(context, kind, "Over 500 ml behind on water", "Drink a cup and log it.", Alarms.openApp(context, 0))
            }
        }
    }

    private fun post(context: Context, kind: HabitKind, title: String, text: String, contentIntent: PendingIntent) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(kind.channelId, kind.channelName, NotificationManager.IMPORTANCE_DEFAULT))
        nm.notify(
            kind.notice.id,
            Notification.Builder(context, kind.channelId)
                .setSmallIcon(kind.icon)
                .setContentTitle(title)
                .setContentText(text)
                .setCategory(Notification.CATEGORY_REMINDER)
                .setContentIntent(contentIntent)
                .setAutoCancel(true)
                .build(),
        )
    }

    private fun alarmIntent(context: Context, kind: HabitKind) = PendingIntent.getBroadcast(
        context, kind.requestCode,
        Intent(context, WeighInReceiver::class.java).apply { putExtra("kind", kind.name) },
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
}

/** Keeps the Kotlin app's name, so an alarm that app armed before the update lands here and the update's re-arm replaces it. */
class WeighInReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == null) {
            val kind = intent.getStringExtra("kind")?.let { runCatching { HabitKind.valueOf(it) }.getOrNull() } ?: HabitKind.WEIGH_IN
            Reminders.fire(context, kind)
        } else {
            Reminders.armAll(context)
            CardioNotice.show(context)
            QuickLog.show(context)
            RestAlarm.restore(context)
        }
    }
}
