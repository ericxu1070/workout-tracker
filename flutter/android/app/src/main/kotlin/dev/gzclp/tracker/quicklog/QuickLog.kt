package dev.gzclp.tracker.quicklog

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.graphics.drawable.Icon
import android.util.SizeF
import android.util.TypedValue
import android.widget.RemoteViews
import dev.gzclp.tracker.AlarmStore
import dev.gzclp.tracker.Alarms
import dev.gzclp.tracker.Notice
import dev.gzclp.tracker.R
import dev.gzclp.tracker.pass.PassActivity
import dev.gzclp.tracker.pass.PassWidgets
import dev.gzclp.tracker.remind.Reminders

/**
 * Log weight, Log food and a cup of water from outside the app: a quiet ongoing notification, while Settings' "Quick
 * log in notifications" is on, and a home-screen widget. Each only opens the app; the Dart app writes the log.
 * With a gym pass saved, the notification's body opens [PassActivity] over the lock screen without an unlock.
 */
object QuickLog {
    const val ACTION_FOOD = "dev.gzclp.tracker.LOG_FOOD"
    const val ACTION_WATER = "dev.gzclp.tracker.LOG_WATER"
    const val CHANNEL = "quick_log_quiet"
    val OLD_CHANNELS = listOf("quick_log", "quick_log_low")

    /** Keeps [on] in [AlarmStore], so a reboot can put the notification back, and shows or clears it. */
    fun sync(context: Context, on: Boolean) {
        AlarmStore.edit(context) { it.put("quickLog", on) }
        show(context)
    }

    fun show(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        if (!AlarmStore.read(context).optBoolean("quickLog")) return nm.cancel(Notice.QUICK_LOG.id)
        if (!nm.areNotificationsEnabled()) return
        OLD_CHANNELS.forEach(nm::deleteNotificationChannel)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, "Quick log", NotificationManager.IMPORTANCE_DEFAULT).apply {
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            },
        )
        val pass = PassWidgets.pass(context) != null
        nm.notify(
            Notice.QUICK_LOG.id,
            Notification.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_weight)
                .setContentTitle("Quick log")
                .apply { if (pass) setContentText("Tap for your gym pass") }
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setOngoing(true)
                .setShowWhen(false)
                .setOnlyAlertOnce(true)
                .setContentIntent(if (pass) PassActivity.open(context, 13) else Alarms.openApp(context, 10))
                .addAction(action(context, R.drawable.ic_stat_weight, "Log weight", Alarms.openApp(context, 11, Reminders.ACTION_LOG)))
                .addAction(action(context, R.drawable.ic_stat_meal, "Log food", Alarms.openApp(context, 12, ACTION_FOOD)))
                .addAction(action(context, R.drawable.ic_stat_water, "+ cup", Alarms.openApp(context, 15, ACTION_WATER)))
                .build(),
        )
    }

    private fun action(context: Context, icon: Int, title: String, intent: PendingIntent) =
        Notification.Action.Builder(Icon.createWithResource(context, icon), title, intent).build()

    fun widget(context: Context) = RemoteViews(mapOf(SizeF(250f, 40f) to buttons(context, true), SizeF(320f, 40f) to buttons(context, false)))

    /** The widget's buttons; [narrow] ones say less, so the words stay readable. */
    fun buttons(context: Context, narrow: Boolean) = RemoteViews(context.packageName, R.layout.widget_quick_log).apply {
        setOnClickPendingIntent(R.id.log_weight, Alarms.openApp(context, 21, Reminders.ACTION_LOG))
        setOnClickPendingIntent(R.id.log_food, Alarms.openApp(context, 22, ACTION_FOOD))
        setOnClickPendingIntent(R.id.log_water, Alarms.openApp(context, 23, ACTION_WATER))
        if (narrow) {
            for ((id, text) in listOf(R.id.log_weight_text to "Weight", R.id.log_food_text to "Food", R.id.log_water_text to "+")) {
                setTextViewText(id, text)
                setViewLayoutMargin(id, RemoteViews.MARGIN_START, 4f, TypedValue.COMPLEX_UNIT_DIP)
            }
        }
    }
}

/** The Log weight, Log food and + cup buttons on the home screen. */
class QuickLogWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        manager.updateAppWidget(ids, QuickLog.widget(context))
}
