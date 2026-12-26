package dev.gzclp.tracker

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.os.VibratorManager
import android.view.View
import android.widget.Chronometer
import android.widget.FrameLayout
import android.widget.TextView
import dev.gzclp.tracker.remind.WeighInReceiver
import dev.gzclp.tracker.rest.RestAlarm
import dev.gzclp.tracker.rest.RestAlarmReceiver
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlarmManager
import java.nio.ByteBuffer

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class RestAlarmTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val nm get() = context.getSystemService(NotificationManager::class.java)
    private val alarms get() = shadowOf(context.getSystemService(AlarmManager::class.java)).scheduledAlarms
    private val shown get() = shadowOf(nm).activeNotifications
    private val started = System.currentTimeMillis() - 25 * 60_000

    private fun start(label: String) = context.alarms("startRest", "end" to System.currentTimeMillis() + 90_000, "label" to label)

    private fun open() = context.alarms("syncWorkout", "title" to "Workout B1", "start" to started, "next" to "Bench press · 225 lb × 3")

    private fun Notification.shows() = contentView.apply(context, FrameLayout(context))

    private fun Notification.title() = extras.getString(Notification.EXTRA_TITLE)

    private fun Notification.alertsOnce() = flags and Notification.FLAG_ONLY_ALERT_ONCE != 0

    private fun views(workout: Boolean, restEnd: Long?): View {
        val now = System.currentTimeMillis()
        return RestAlarm.views(
            context, "t",
            if (workout) JSONObject().put("title", "Workout B1").put("start", started).put("next", "Bench press · 225 lb × 3") else null,
            restEnd?.let { JSONObject().put("end", it).put("label", "l") },
            now,
        ).apply(context, FrameLayout(context))
    }

    @Test fun anOpenWorkoutShowsOneSilentOngoingNotificationOnTheLockScreen() {
        open()
        val n = shown.single()
        assertEquals(Notice.REST.id, n.id)
        assertEquals(RestAlarm.CHANNEL_WORKOUT, n.notification.channelId)
        assertEquals("Workout B1", n.notification.title())
        assertTrue(n.isOngoing)
        assertTrue(n.notification.alertsOnce())
        assertEquals(Notification.VISIBILITY_PUBLIC, n.notification.visibility)
        assertEquals(Notification.CATEGORY_WORKOUT, n.notification.category)
        assertEquals(RestAlarm.ACTION_OPEN, Alarms.take(shadowOf(n.notification.contentIntent).savedIntent))
        val channel = nm.getNotificationChannel(RestAlarm.CHANNEL_WORKOUT)
        assertEquals(NotificationManager.IMPORTANCE_DEFAULT, channel.importance)
        assertNull(channel.sound)
        assertFalse(channel.shouldVibrate())
        assertEquals(Notification.VISIBILITY_PUBLIC, channel.lockscreenVisibility)
        assertNull(nm.getNotificationChannel("rest_countdown"))
        assertEquals(0, alarms.size)
    }

    @Test fun itsChronometersCountTheWorkoutUpAndTheRestDown() {
        val end = System.currentTimeMillis() + 90_000
        val v = views(workout = true, restEnd = end)
        val elapsed = v.findViewById<Chronometer>(R.id.elapsed)
        assertEquals(View.VISIBLE, elapsed.visibility)
        assertFalse(elapsed.isCountDown)
        assertEquals("Elapsed %s", elapsed.format)
        assertTrue(SystemClock.elapsedRealtime() - elapsed.base in 25 * 60_000L - 1_000..25 * 60_000L + 1_000)
        val rest = v.findViewById<Chronometer>(R.id.rest)
        assertEquals(View.VISIBLE, rest.visibility)
        assertTrue(rest.isCountDown)
        assertTrue(rest.base - SystemClock.elapsedRealtime() in 89_000L..91_000L)
        assertEquals("t", v.findViewById<TextView>(R.id.title).text)
        assertEquals("Bench press · 225 lb × 3", v.findViewById<TextView>(R.id.next).text)
        assertEquals(View.GONE, views(workout = false, restEnd = end).findViewById<View>(R.id.next).visibility)
        assertEquals(View.GONE, views(workout = true, restEnd = null).findViewById<View>(R.id.rest).visibility)
        assertEquals(View.GONE, views(workout = false, restEnd = end).findViewById<View>(R.id.elapsed).visibility)
    }

    @Test fun aRestInTheWorkoutCountsDownThenBuzzesOnceAsRestOverAndTheWorkoutStays() {
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        open()
        start("Rest after bench press set 1")
        val alarm = alarms.single()
        assertEquals(AlarmManager.ELAPSED_REALTIME_WAKEUP, alarm.type)
        assertTrue(alarm.triggerAtTime in SystemClock.elapsedRealtime() + 60_000..SystemClock.elapsedRealtime() + 90_000)
        assertTrue(alarm.allowWhileIdle)
        assertEquals(ShadowAlarmManager.WINDOW_EXACT, alarm.windowLengthMs)
        val resting = shown.single()
        assertEquals(RestAlarm.CHANNEL_WORKOUT, resting.notification.channelId)
        assertEquals("Rest after bench press set 1", resting.notification.title())
        assertFalse(resting.notification.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
        assertTrue(resting.notification.alertsOnce())

        RestAlarmReceiver().onReceive(context, shadowOf(alarm.operation).savedIntent)
        val over = shown.single()
        assertEquals(Notice.REST.id, over.id)
        assertEquals(RestAlarm.CHANNEL_DONE, over.notification.channelId)
        assertEquals("Rest over", over.notification.title())
        assertEquals("Bench press · 225 lb × 3", over.notification.extras.getString(Notification.EXTRA_TEXT))
        assertEquals(Notification.CATEGORY_ALARM, over.notification.category)
        val v = over.notification.shows()
        assertEquals("Rest over", v.findViewById<TextView>(R.id.title).text)
        assertEquals(View.VISIBLE, v.findViewById<View>(R.id.elapsed).visibility)
        assertEquals("Bench press · 225 lb × 3", v.findViewById<TextView>(R.id.next).text)
        assertEquals(View.VISIBLE, v.findViewById<View>(R.id.next).visibility)
        assertEquals(View.GONE, v.findViewById<View>(R.id.rest).visibility)
        assertTrue(over.notification.extras.getBoolean(Notification.EXTRA_SHOW_CHRONOMETER))
        assertEquals(started, over.notification.`when`)
        assertFalse(over.notification.alertsOnce())
        assertTrue(over.isOngoing)
        assertEquals(RestAlarm.ACTION_OPEN, Alarms.take(shadowOf(over.notification.contentIntent).savedIntent))
        val done = nm.getNotificationChannel(RestAlarm.CHANNEL_DONE)
        assertEquals(NotificationManager.IMPORTANCE_HIGH, done.importance)
        assertTrue(done.shouldVibrate())
        assertArrayEquals(RestAlarm.pattern, done.vibrationPattern)
        assertNull(done.sound)
        assertEquals(Notification.VISIBILITY_PUBLIC, done.lockscreenVisibility)
        assertFalse(shadowOf(context.getSystemService(VibratorManager::class.java).defaultVibrator).isVibrating)

        start("Rest after bench press set 2")
        assertEquals(RestAlarm.CHANNEL_WORKOUT, shown.single().notification.channelId)
        assertTrue(shown.single().notification.alertsOnce())
    }

    @Test fun aRestWithNoWorkoutStillSaysRestOverAndClearsOnATap() {
        start("Rest after squat set 1")
        assertTrue(shown.single().isOngoing)
        RestAlarmReceiver().onReceive(context, shadowOf(alarms.single().operation).savedIntent)
        val over = shown.single()
        assertEquals("Rest over", over.notification.title())
        assertEquals("Start the next set.", over.notification.extras.getString(Notification.EXTRA_TEXT))
        assertFalse(over.isOngoing)
        assertTrue(over.notification.flags and Notification.FLAG_AUTO_CANCEL != 0)
    }

    @Test fun endingTheWorkoutClearsItsNotificationAndItsRest() {
        open()
        start("Rest after row set 1")
        context.alarms("syncWorkout")
        assertEquals(0, shown.size)
        assertEquals(0, alarms.size)
        RestAlarm.show(context)
        assertEquals(0, shown.size)
    }

    @Test fun aRebootPutsTheWorkoutBackWithoutARestThatRanOut() {
        open()
        AlarmStore.edit(context) { it.put("rest", JSONObject().put("end", System.currentTimeMillis() - 1).put("label", "old")) }
        nm.cancelAll()
        WeighInReceiver().onReceive(context, Intent(Intent.ACTION_BOOT_COMPLETED))
        val n = shown.single { it.id == Notice.REST.id }
        assertEquals("Workout B1", n.notification.title())
        assertEquals(0, alarms.size)
    }

    @Test fun aRebootArmsARestThatStillRunsAgainSoItStillSaysRestOver() {
        open()
        start("Rest after squat set 1")
        val am = context.getSystemService(AlarmManager::class.java)
        am.cancel(alarms.single().operation!!)
        assertEquals(0, alarms.size)
        WeighInReceiver().onReceive(context, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals(AlarmManager.ELAPSED_REALTIME_WAKEUP, alarms.single().type)
        assertEquals("Rest after squat set 1", shown.single { it.id == Notice.REST.id }.notification.title())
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

    private val log = mapOf("label" to "Log 225 lb × 3", "tap" to "log|w1|bench press|T1|2|225|3")
    private val undo = mapOf("label" to "Undo", "tap" to "undo|w1|bench press|T1|1|225|3|null|9")

    private fun buttons() = context.alarms("syncWorkout", "title" to "Workout B1", "start" to started, "log" to log, "undo" to undo)

    private fun labels() = shown.single().notification.actions.orEmpty().map { it.title }

    private fun tap(i: Int) = RestAlarmReceiver().onReceive(context, shadowOf(shown.single().notification.actions[i].actionIntent).savedIntent)

    private fun app(reply: (MethodCall, MethodChannel.Result) -> Unit) {
        val messenger = object : BinaryMessenger {
            override fun send(channel: String, message: ByteBuffer?) = error("no reply asked")
            override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
                message!!.flip()
                val codec = StandardMethodCodec.INSTANCE
                fun answer(b: ByteBuffer?) = callback!!.reply(b?.apply { flip() })
                reply(codec.decodeMethodCall(message), object : MethodChannel.Result {
                    override fun success(result: Any?) = answer(codec.encodeSuccessEnvelope(result))
                    override fun error(code: String, message: String?, details: Any?) = answer(codec.encodeErrorEnvelope(code, message, details))
                    override fun notImplemented() = answer(null)
                })
            }
            override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) = Unit
        }
        Alarms.dart = MethodChannel(messenger, Alarms.CHANNEL)
    }

    @After fun closeTheApp() { Alarms.dart = null }

    @Test fun itsButtonsHandTheirOwnSetToTheRunningAppAndStayOverARestThatEnded() {
        val taps = mutableListOf<Any?>()
        app { call, result -> taps += call.method to call.arguments; result.success(null) }
        buttons()
        assertEquals(listOf("Log 225 lb × 3", "Undo"), labels())
        val old = shadowOf(shown.single().notification.actions[0].actionIntent).savedIntent
        tap(0)
        tap(1)
        assertEquals(listOf("tap" to log["tap"], "tap" to undo["tap"]), taps)
        start("Rest after bench press set 1")
        RestAlarmReceiver().onReceive(context, shadowOf(alarms.single().operation).savedIntent)
        assertEquals("Rest over", shown.single().notification.title())
        assertEquals(listOf("Log 225 lb × 3", "Undo"), labels())
        context.alarms("syncWorkout", "title" to "Workout B1", "start" to started, "log" to mapOf("label" to "Log 225 lb × 2", "tap" to "3"))
        RestAlarmReceiver().onReceive(context, old)
        assertEquals("tap" to log["tap"], taps.last())
    }

    @Test fun aTapWithNoAppRunningOrThatItCannotWriteOffersToOpenTheWorkoutUntilTheAppIsBack() {
        for (failing in listOf(false, true)) {
            if (failing) app { _, result -> result.error("disk", "full", null) }
            buttons()
            tap(0)
            assertEquals(listOf("Not saved: open workout"), labels())
            val open = shadowOf(shown.single().notification.actions.single().actionIntent)
            assertTrue(open.isActivityIntent)
            assertEquals(RestAlarm.ACTION_OPEN, Alarms.take(open.savedIntent))
        }
        buttons()
        assertEquals(2, labels().size)
        open()
        assertEquals(0, labels().size)
    }

    @Test fun skippingARestInAWorkoutKeepsTheWorkout() {
        open()
        start("Rest after row set 1")
        context.alarms("cancelRest")
        assertEquals(0, alarms.size)
        assertEquals("Workout B1", shown.single().notification.title())
    }

    @Test fun aCancelledRestNeverSaysRestOver() {
        start("Rest after row set 1")
        val intent = shadowOf(alarms.single().operation).savedIntent
        context.alarms("cancelRest")
        RestAlarmReceiver().onReceive(context, intent)
        assertEquals(0, shown.size)
    }
}
