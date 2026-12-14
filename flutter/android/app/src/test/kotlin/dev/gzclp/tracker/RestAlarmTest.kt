package dev.gzclp.tracker

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibratorManager
import dev.gzclp.tracker.rest.RestAlarm
import dev.gzclp.tracker.rest.RestAlarmReceiver
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlarmManager

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class RestAlarmTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val alarms get() = shadowOf(context.getSystemService(AlarmManager::class.java)).scheduledAlarms
    private val shown get() = shadowOf(context.getSystemService(NotificationManager::class.java)).activeNotifications

    private fun start(label: String) = context.alarms("startRest", "end" to System.currentTimeMillis() + 90_000, "label" to label)

    @Test fun aRestCountsDownAndPostsRestOverAtItsEnd() {
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        val end = System.currentTimeMillis() + 90_000
        context.alarms("startRest", "end" to end, "label" to "Rest after bench press set 1")

        val alarm = alarms.single()
        assertEquals(AlarmManager.ELAPSED_REALTIME_WAKEUP, alarm.type)
        assertTrue(alarm.triggerAtTime in SystemClock.elapsedRealtime() + 60_000..SystemClock.elapsedRealtime() + 90_000)
        assertTrue(alarm.allowWhileIdle)
        assertEquals(ShadowAlarmManager.WINDOW_EXACT, alarm.windowLengthMs)
        val countdown = shown.single()
        assertEquals(Notice.REST.id, countdown.id)
        assertEquals("rest_countdown", countdown.notification.channelId)
        assertEquals("Resting", countdown.notification.extras.getString(Notification.EXTRA_TITLE))
        assertEquals("Rest after bench press set 1", countdown.notification.extras.getString(Notification.EXTRA_TEXT))
        assertEquals(end, countdown.notification.`when`)
        assertTrue(countdown.notification.extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN))
        assertTrue(countdown.isOngoing)
        assertEquals(RestAlarm.ACTION_OPEN, Alarms.take(shadowOf(countdown.notification.contentIntent).savedIntent))

        RestAlarmReceiver().onReceive(context, shadowOf(alarm.operation).savedIntent)
        val over = shown.single()
        assertEquals(Notice.REST.id, over.id)
        assertEquals("rest_done", over.notification.channelId)
        assertEquals("Rest over", over.notification.extras.getString(Notification.EXTRA_TITLE))
        assertEquals("Start the next set.", over.notification.extras.getString(Notification.EXTRA_TEXT))
        assertEquals(Notification.CATEGORY_ALARM, over.notification.category)
        assertEquals(R.drawable.ic_stat_rest, over.notification.smallIcon.resId)
        val tap = shadowOf(over.notification.contentIntent).savedIntent
        assertEquals(MainActivity::class.java.name, tap.component!!.className)
        assertEquals(RestAlarm.ACTION_OPEN, Alarms.take(tap))
        assertEquals(null, Alarms.take(tap))
        val buzz = shadowOf(context.getSystemService(VibratorManager::class.java).defaultVibrator)
        assertArrayEquals(longArrayOf(0, 450, 200, 450, 200, 450), buzz.pattern)
        assertEquals(VibrationAttributes.USAGE_ALARM, (buzz.vibrationAttributesFromLastVibration as VibrationAttributes).usage)
    }

    @Test fun withoutExactAlarmsTheRestStillWakesThePhone() {
        ShadowAlarmManager.setCanScheduleExactAlarms(false)
        start("Rest after squat set 1")
        assertEquals(AlarmManager.ELAPSED_REALTIME_WAKEUP, alarms.single().type)
        assertTrue(alarms.single().allowWhileIdle)
        assertEquals(ShadowAlarmManager.WINDOW_HEURISTIC, alarms.single().windowLengthMs)
    }

    @Test fun clearingTheSetThatStartedTheRestEndsIt() {
        start("Rest after bench press set 2")
        context.alarms("cancelRest", "label" to "Rest after bench press set 1")
        assertEquals(1, alarms.size)
        assertEquals(1, shown.size)
        context.alarms("cancelRest", "label" to "Rest after bench press set 2")
        assertEquals(0, alarms.size)
        assertEquals(0, shown.size)
    }

    @Test fun aCancelledRestNeverSaysRestOver() {
        start("Rest after row set 1")
        val intent = shadowOf(alarms.single().operation).savedIntent
        context.alarms("cancelRest")
        RestAlarmReceiver().onReceive(context, intent)
        assertEquals(0, shown.size)
    }
}
