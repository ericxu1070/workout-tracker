package dev.gzclp.tracker.rest

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.Prefs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class RestAlarmTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    @Test fun clearingTheSetThatStartedTheRestEndsIt() {
        RestAlarm.start(context, 90, "Rest after bench press set 2")
        RestAlarm.cancelFor(context, "Rest after bench press set 1")
        assertNotEquals(0L, Prefs(context).restEndMillis)
        RestAlarm.cancelFor(context, "Rest after bench press set 2")
        assertEquals(0L, Prefs(context).restEndMillis)
    }

    @Test fun theRestAlarmPostsRestOverWhenItGoesOff() {
        RestAlarm.start(context, 90, "Rest after bench press set 1")
        val alarm = shadowOf(shadowOf(context.getSystemService(AlarmManager::class.java)).scheduledAlarms.single().operation).savedIntent
        RestAlarmReceiver().onReceive(context, alarm)
        val shown = shadowOf(context.getSystemService(NotificationManager::class.java)).activeNotifications.single()
        assertEquals("rest_done", shown.notification.channelId)
        assertEquals("Rest over", shown.notification.extras.getString(Notification.EXTRA_TITLE))
        assertEquals(0L, Prefs(context).restEndMillis)
    }
}
