package dev.gzclp.tracker

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import dev.gzclp.tracker.cardio.CardioNotice
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.time.OffsetDateTime

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class CardioNoticeTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val shown get() = shadowOf(context.getSystemService(NotificationManager::class.java)).activeNotifications
    private val start = OffsetDateTime.parse("2026-12-12T18:05:00-08:00").toInstant().toEpochMilli()

    @Test fun cardioShowsAChronometerCountingUpFromItsStart() {
        context.alarms("syncCardio", "name" to "Outdoor run", "start" to start, "offset" to -28_800)
        val n = shown.single()
        assertEquals(Notice.CARDIO.id, n.id)
        assertEquals("cardio", n.notification.channelId)
        assertEquals("Outdoor run", n.notification.extras.getString(Notification.EXTRA_TITLE))
        assertEquals("Started 6:05 PM", n.notification.extras.getString(Notification.EXTRA_TEXT))
        assertEquals(start, n.notification.`when`)
        assertTrue(n.notification.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
        assertFalse(n.notification.extras.getBoolean(Notification.EXTRA_CHRONOMETER_COUNT_DOWN))
        assertTrue(n.isOngoing)
        assertEquals(Notification.CATEGORY_WORKOUT, n.notification.category)
        assertEquals(R.drawable.ic_stat_rest, n.notification.smallIcon.resId)
        val stop = n.notification.actions.single()
        assertEquals("Stop", stop.title)
        assertEquals(CardioNotice.ACTION_STOP, shadowOf(stop.actionIntent).savedIntent.action)
        assertEquals(MainActivity::class.java.name, shadowOf(stop.actionIntent).savedIntent.component!!.className)
    }

    @Test fun theStopActionReachesTheAppOnce() {
        context.alarms("syncCardio", "name" to "Rowing", "start" to start, "offset" to 0)
        val stop = shadowOf(shown.single().notification.actions.single().actionIntent).savedIntent
        assertEquals(CardioNotice.ACTION_STOP, Alarms.take(stop))
        assertEquals(null, Alarms.take(stop))
        assertEquals(null, Alarms.take(Intent(Intent.ACTION_MAIN)))
        assertEquals(null, Alarms.take(null))
    }

    @Test fun endingCardioClearsIt() {
        context.alarms("syncCardio", "name" to "Rowing", "start" to start, "offset" to 0)
        context.alarms("syncCardio")
        assertEquals(0, shown.size)
    }

    @Test fun nothingPostsWhileNotificationsAreOff() {
        shadowOf(context.getSystemService(NotificationManager::class.java)).setNotificationsEnabled(false)
        context.alarms("syncCardio", "name" to "Rowing", "start" to start, "offset" to 0)
        assertEquals(0, shown.size)
        assertEquals(false, context.alarms("notificationsAllowed"))
    }
}
