package dev.gzclp.tracker.quicklog

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.graphics.drawable.Icon
import android.widget.RemoteViews
import dev.gzclp.tracker.AlarmStore
import dev.gzclp.tracker.Alarms
import dev.gzclp.tracker.Notice
import dev.gzclp.tracker.R
import dev.gzclp.tracker.remind.Reminders

/**
 * Log weight and Log food from outside the app (ADR 56): a silent ongoing notification, while Settings' "Quick log in
 * notifications" is on, and a home-screen widget. Each only opens the app on that sheet; the Dart app writes the log.
 */
object QuickLog {
    const val ACTION_FOOD = "dev.gzclp.tracker.LOG_FOOD"
    const val CHANNEL = "quick_log"

    /** Keeps [on] in [AlarmStore], so a reboot can put the notification back, and shows or clears it. */
    fun sync(context: Context, on: Boolean) {
        AlarmStore.edit(context) { it.put("quickLog", on) }
        show(context)
    }

    fun show(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        if (!AlarmStore.read(context).optBoolean("quickLog")) return nm.cancel(Notice.QUICK_LOG.id)
        if (!nm.areNotificationsEnabled()) return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, "Quick log", NotificationManager.IMPORTANCE_MIN).apply {
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            },
        )
        nm.notify(
            Notice.QUICK_LOG.id,
            Notification.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_weight)
                .setContentTitle("Quick log")
                .setOngoing(true)
                .setShowWhen(false)
                .setOnlyAlertOnce(true)
                .setContentIntent(Alarms.openApp(context, 10))
                .addAction(action(context, R.drawable.ic_stat_weight, "Log weight", 11, Reminders.ACTION_LOG))
                .addAction(action(context, R.drawable.ic_stat_meal, "Log food", 12, ACTION_FOOD))
                .build(),
        )
    }

    private fun action(context: Context, icon: Int, title: String, code: Int, action: String) =
        Notification.Action.Builder(Icon.createWithResource(context, icon), title, Alarms.openApp(context, code, action)).build()

    fun widget(context: Context) = RemoteViews(context.packageName, R.layout.widget_quick_log).apply {
        setOnClickPendingIntent(R.id.log_weight, Alarms.openApp(context, 21, Reminders.ACTION_LOG))
        setOnClickPendingIntent(R.id.log_food, Alarms.openApp(context, 22, ACTION_FOOD))
    }
}

/** The Log weight and Log food buttons on the home screen. */
class QuickLogWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        manager.updateAppWidget(ids, QuickLog.widget(context))
}
