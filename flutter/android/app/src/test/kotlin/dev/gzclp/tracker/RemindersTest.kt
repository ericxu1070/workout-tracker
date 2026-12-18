package dev.gzclp.tracker

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import dev.gzclp.tracker.remind.HabitKind
import dev.gzclp.tracker.remind.Reminders
import dev.gzclp.tracker.remind.WeighInReceiver
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.temporal.ChronoUnit

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class RemindersTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val am get() = context.getSystemService(AlarmManager::class.java)
    private val nm get() = context.getSystemService(NotificationManager::class.java)
    private val alarms get() = shadowOf(am).scheduledAlarms
    private val shown get() = shadowOf(nm).activeNotifications
    private val tomorrow = LocalDateTime.now().plusDays(1).truncatedTo(ChronoUnit.DAYS)

    private fun schedule(kind: HabitKind, vararg times: LocalDateTime) =
        context.alarms("scheduleReminder", "kind" to kind.name, "times" to times.map { it.toString() })

    private fun alarmFor(kind: HabitKind) = alarms.single { shadowOf(it.operation).savedIntent.getStringExtra("kind") == kind.name }

    private fun millis(t: LocalDateTime) = t.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

    @Test fun eachKindIsArmedForItsFirstTimeStillAhead() {
        schedule(HabitKind.WEIGH_IN, tomorrow.plusDays(1).withHour(7), tomorrow.withHour(7), tomorrow.minusDays(2).withHour(7))
        schedule(HabitKind.STRETCH, tomorrow.withHour(21).withMinute(30))
        val weighIn = alarmFor(HabitKind.WEIGH_IN)
        assertEquals(AlarmManager.RTC_WAKEUP, weighIn.type)
        assertEquals(Reminders.WINDOW_MS, weighIn.windowLengthMs)
        assertEquals(millis(tomorrow.withHour(7)), weighIn.triggerAtTime)
        assertEquals(millis(tomorrow.withHour(21).withMinute(30)), alarmFor(HabitKind.STRETCH).triggerAtTime)
    }

    @Test fun aScheduledWeighInReminderPostsWhenItsAlarmGoesOff() {
        schedule(HabitKind.WEIGH_IN, tomorrow.withHour(7))
        WeighInReceiver().onReceive(context, shadowOf(alarmFor(HabitKind.WEIGH_IN).operation).savedIntent)
        val n = shown.single()
        assertEquals(HabitKind.WEIGH_IN.notice.id, n.id)
        assertEquals("weigh_in", n.notification.channelId)
        assertEquals(R.drawable.ic_stat_weight, n.notification.smallIcon.resId)
        assertEquals("No weigh-in today", n.notification.extras.getString(Notification.EXTRA_TITLE))
        assertEquals("Weigh in before breakfast.", n.notification.extras.getString(Notification.EXTRA_TEXT))
        assertEquals(Notification.CATEGORY_REMINDER, n.notification.category)
        assertEquals(Reminders.ACTION_LOG, shadowOf(n.notification.contentIntent).savedIntent.action)
    }

    @Test fun eachReminderPostsItsOwnNotification() {
        HabitKind.entries.forEach { schedule(it, tomorrow.withHour(20)) }
        val at = tomorrow.withHour(8).atZone(ZoneId.systemDefault())
        HabitKind.entries.forEach { Reminders.fire(context, it, at) }
        val byKind = shown.associateBy { n -> HabitKind.entries.single { it.notice.id == n.id } }
        assertEquals(HabitKind.entries.toSet(), byKind.keys)
        assertEquals(HabitKind.entries.size, byKind.values.map { it.notification.smallIcon.resId }.toSet().size)
        val texts = byKind.mapValues { (_, n) -> n.notification.extras.getString(Notification.EXTRA_TITLE) + " / " + n.notification.extras.getString(Notification.EXTRA_TEXT) }
        assertEquals(
            mapOf(
                HabitKind.WEIGH_IN to "No weigh-in today / Weigh in before breakfast.",
                HabitKind.MEAL to "No breakfast logged / Take a photo before you eat.",
                HabitKind.STRETCH to "No stretch today / Start a stretch routine.",
                HabitKind.WATER to "Over 500 ml behind on water / Drink a cup and log it.",
                HabitKind.WORKOUT to "Workout today / Start today's workout.",
            ),
            texts,
        )
        HabitKind.entries.forEach { assertEquals(it.channelId, byKind[it]!!.notification.channelId) }
        HabitKind.entries.forEach { assertEquals(it.icon, byKind[it]!!.notification.smallIcon.resId) }
        val taps = byKind.mapValues { (_, n) -> Alarms.take(shadowOf(n.notification.contentIntent).savedIntent) }
        assertEquals(mapOf(HabitKind.WEIGH_IN to Reminders.ACTION_LOG, HabitKind.MEAL to null, HabitKind.STRETCH to null, HabitKind.WATER to null, HabitKind.WORKOUT to null), taps)
    }

    @Test fun theMealReminderNamesTheMealByTheHour() {
        schedule(HabitKind.MEAL, tomorrow.withHour(23))
        val title = { hour: Int ->
            Reminders.fire(context, HabitKind.MEAL, tomorrow.withHour(hour).atZone(ZoneId.systemDefault()))
            shown.single().notification.extras.getString(Notification.EXTRA_TITLE)
        }
        assertEquals("No breakfast logged", title(10))
        assertEquals("No lunch logged", title(11))
        assertEquals("No lunch logged", title(15))
        assertEquals("No dinner logged", title(16))
        assertEquals("No dinner logged", title(3))
    }

    @Test fun waterWaitsNinetyMinutesBetweenReminders() {
        schedule(HabitKind.WATER, tomorrow.withHour(23))
        val fire = { hour: Int, minute: Int ->
            nm.cancelAll()
            Reminders.fire(context, HabitKind.WATER, tomorrow.withHour(hour).withMinute(minute).atZone(ZoneId.systemDefault()))
            shown.size
        }
        assertEquals(1, fire(9, 0))
        assertEquals(0, fire(10, 29))
        assertEquals(1, fire(10, 30))
    }

    @Test fun firingArmsTheNextTime() {
        schedule(HabitKind.STRETCH, tomorrow.withHour(21), tomorrow.plusDays(1).withHour(21))
        Reminders.fire(context, HabitKind.STRETCH, tomorrow.withHour(21).withSecond(3).atZone(ZoneId.systemDefault()))
        assertEquals(millis(tomorrow.plusDays(1).withHour(21)), alarmFor(HabitKind.STRETCH).triggerAtTime)
    }

    @Test fun anEmptyListCancelsTheReminder() {
        schedule(HabitKind.MEAL, tomorrow.withHour(12))
        schedule(HabitKind.MEAL)
        assertEquals(0, alarms.size)
    }

    @Test fun loggingTheWeighInClearsItsReminder() {
        schedule(HabitKind.WEIGH_IN, tomorrow.withHour(7))
        Reminders.fire(context, HabitKind.WEIGH_IN, tomorrow.withHour(7).atZone(ZoneId.systemDefault()))
        context.alarms("dismissReminder", "kind" to HabitKind.WEIGH_IN.name)
        assertEquals(0, shown.size)
    }

    @Test fun afterARebootEveryReminderAndTheCardioNotificationComeBack() {
        schedule(HabitKind.WEIGH_IN, tomorrow.withHour(7))
        schedule(HabitKind.WATER, tomorrow.withHour(9).withMinute(30))
        context.alarms("syncCardio", "name" to "Cycling", "start" to System.currentTimeMillis(), "offset" to 0)
        alarms.toList().forEach { am.cancel(it.operation!!) }
        nm.cancelAll()

        WeighInReceiver().onReceive(context, Intent(Intent.ACTION_BOOT_COMPLETED))

        assertEquals(millis(tomorrow.withHour(7)), alarmFor(HabitKind.WEIGH_IN).triggerAtTime)
        assertEquals(millis(tomorrow.withHour(9).withMinute(30)), alarmFor(HabitKind.WATER).triggerAtTime)
        assertEquals(2, alarms.size)
        assertEquals(Notice.CARDIO.id, shown.single().id)
    }

    @Test fun theUpdateReplacesAlarmsTheKotlinAppLeftAndTheyPostNothing() {
        val old = PendingIntent.getBroadcast(
            context, HabitKind.MEAL.requestCode, Intent(context, WeighInReceiver::class.java).putExtra("kind", "MEAL"),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        am.setWindow(AlarmManager.RTC_WAKEUP, millis(tomorrow), Reminders.WINDOW_MS, old)
        WeighInReceiver().onReceive(context, Intent(Intent.ACTION_MY_PACKAGE_REPLACED))
        assertEquals(0, alarms.size)
        WeighInReceiver().onReceive(context, shadowOf(old).savedIntent)
        assertEquals(0, shown.size)
    }
}
