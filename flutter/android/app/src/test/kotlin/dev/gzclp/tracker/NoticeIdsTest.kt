package dev.gzclp.tracker

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import dev.gzclp.tracker.remind.HabitKind
import dev.gzclp.tracker.remind.Reminders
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
class NoticeIdsTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val shown get() = shadowOf(context.getSystemService(NotificationManager::class.java)).activeNotifications
    private val tomorrow = LocalDateTime.now().plusDays(1).truncatedTo(ChronoUnit.DAYS)
    private val noon = tomorrow.withHour(12).atZone(ZoneId.systemDefault())

    private fun startCardio() = context.alarms("syncCardio", "name" to "Cycling", "start" to System.currentTimeMillis(), "offset" to 0)

    private fun fire(kind: HabitKind) {
        context.alarms("scheduleReminder", "kind" to kind.name, "times" to listOf(tomorrow.withHour(20).toString()))
        Reminders.fire(context, kind, noon)
    }

    private fun titles() = shown.map { it.notification.extras.getString(Notification.EXTRA_TITLE) }.toSet()

    @Test fun aMealReminderLeavesTheCardioNotificationAndItsStopAction() {
        startCardio()
        fire(HabitKind.MEAL)
        assertEquals(setOf("Cycling", "No lunch logged"), titles())
        assertEquals("Stop", shown.single { it.isOngoing }.notification.actions.single().title)
    }

    @Test fun startingCardioLeavesTheMealReminder() {
        fire(HabitKind.MEAL)
        startCardio()
        assertEquals(setOf("Cycling", "No lunch logged"), titles())
    }

    @Test fun noTwoNoticesShareAnId() {
        assertEquals(Notice.entries.size, Notice.entries.map { it.id }.toSet().size)
        assertEquals(Notice.entries.toSet(), (HabitKind.entries.map { it.notice } + Notice.REST + Notice.CARDIO + Notice.QUICK_LOG).toSet())
    }

    @Test fun everyNotificationPostedAtOnceKeepsItsOwnPlace() {
        context.alarms("startRest", "end" to System.currentTimeMillis() + 90_000, "label" to "Squat 1")
        startCardio()
        context.alarms("syncQuickLog", "on" to true)
        HabitKind.entries.forEach(::fire)
        assertEquals(Notice.entries.map { it.id }.toSet(), shown.map { it.id }.toSet())
        assertEquals(Notice.entries.size, shown.size)
    }
}
