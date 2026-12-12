package dev.gzclp.tracker.remind

import android.app.AlarmManager
import android.app.Application
import android.app.NotificationManager
import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.AppModel
import dev.gzclp.tracker.Prefs
import dev.gzclp.tracker.R
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** A reminder's mark in the status bar says what it is about. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class HabitAlarmTest {
    private val app get() = ApplicationProvider.getApplicationContext<Application>()

    /** Firing a reminder builds the app model: one left for the next class would show that class an empty log. */
    @Before @After fun reset() = AppModel.reset()

    @Test fun aMealReminderShowsAForkAndKnife() {
        Prefs(app).mealReminder = true
        HabitAlarm.fire(app, HabitKind.MEAL)
        val shown = shadowOf(app.getSystemService(NotificationManager::class.java)).activeNotifications.single()
        assertEquals(HabitKind.MEAL.notificationId, shown.id)
        assertEquals(R.drawable.ic_stat_meal, shown.notification.smallIcon.resId)
    }

    @Test fun aStretchReminderShowsAFigureWithItsArmsOut() {
        Prefs(app).stretchReminder = true
        HabitAlarm.fire(app, HabitKind.STRETCH)
        val shown = shadowOf(app.getSystemService(NotificationManager::class.java)).activeNotifications.single()
        assertEquals(HabitKind.STRETCH.notificationId, shown.id)
        assertEquals(R.drawable.ic_stat_stretch, shown.notification.smallIcon.resId)
    }

    @Test fun aScheduledWeighInReminderPostsWhenItsAlarmGoesOff() {
        Prefs(app).weighInReminder = true
        WeighIn.schedule(app)
        val alarm = shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms
            .map { shadowOf(it.operation).savedIntent }.single { it.getStringExtra("kind") == HabitKind.WEIGH_IN.name }
        WeighInReceiver().onReceive(app, alarm)
        val shown = shadowOf(app.getSystemService(NotificationManager::class.java)).activeNotifications.single()
        assertEquals(HabitKind.WEIGH_IN.notificationId, shown.id)
        assertEquals(HabitKind.WEIGH_IN.channelId, shown.notification.channelId)
        assertEquals(R.drawable.ic_stat_weight, shown.notification.smallIcon.resId)
    }

    /** The stretch reminder once borrowed the weigh-in's weight: no two kinds may share a mark. */
    @Test fun everyKindHasAMarkOfItsOwn() {
        assertEquals(HabitKind.entries.size, HabitKind.entries.map { it.icon }.toSet().size)
    }
}
