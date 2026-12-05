package dev.gzclp.tracker.account

import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.content.Intent
import androidx.test.core.app.ApplicationProvider
import com.google.firebase.FirebaseApp
import dev.gzclp.tracker.MainActivity
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** What each push says and opens, that one meant for someone else is dropped, and that push stays off without Firebase's values. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class PushTest {
    private val app get() = ApplicationProvider.getApplicationContext<Application>()
    private val me = "0e6b6d9b-1f43-4d7e-9a43-6f1c2b7d8e01"
    private val ben = "5a1f0c2e-8b3d-4e6f-a7c9-0d1e2f3a4b5c"
    private val ch = "9c8b7a6d-5e4f-4321-8a9b-0c1d2e3f4a5b"

    @After fun reset() {
        Push.screen = null
        Push.resumed = false
    }

    private fun push(type: String, vararg extra: Pair<String, String>) = mapOf("to" to me, "type" to type, "name" to "Ben") + extra

    @Test fun eachKindIsOneSentenceOnItsChannelAndOpensItsScreen() {
        val cases = listOf(
            push("friend_request", "user" to ben) to Note(Push.FRIENDS, "⁨Ben⁩ sent you a friend request.", Push.SOCIAL, "request/$ben"),
            push("friend_accepted", "user" to ben) to Note(Push.FRIENDS, "⁨Ben⁩ accepted your friend request.", "friend/$ben", "friend/$ben"),
            push("challenge_invite", "challenge" to ch) to Note(Push.CHALLENGES, "⁨Ben⁩ invited you to a challenge.", "challenge/$ch", "challenge/$ch"),
            push("challenge_joined", "challenge" to ch, "mine" to "true") to Note(Push.CHALLENGES, "⁨Ben⁩ joined your challenge.", "challenge/$ch", "challenge/$ch"),
            push("challenge_joined", "challenge" to ch, "mine" to "false") to
                Note(Push.CHALLENGES, "⁨Ben⁩ joined a challenge you are in.", "challenge/$ch", "challenge/$ch"),
            push("challenge_ended", "challenge" to ch, "mine" to "false", "place" to "2", "of" to "4") to
                Note(Push.CHALLENGES, "⁨Ben⁩'s challenge ended and you finished 2nd of 4.", "challenge/$ch", "challenge/$ch"),
            push("challenge_ended", "challenge" to ch, "mine" to "true", "place" to "1", "of" to "3") to
                Note(Push.CHALLENGES, "Your challenge ended and you finished 1st of 3.", "challenge/$ch", "challenge/$ch"),
            push("challenge_ended", "challenge" to ch, "mine" to "false", "of" to "3") to
                Note(Push.CHALLENGES, "⁨Ben⁩'s challenge ended.", "challenge/$ch", "challenge/$ch"),
        )
        for ((data, note) in cases) assertEquals(data.toString(), note, Push.note(data, me))
        for ((_, note) in cases) {
            assertTrue(note.text, !note.text.contains('!') && note.text.endsWith('.'))
            assertTrue(note.text, note.text.removePrefix("⁨").first().isUpperCase())
        }
    }

    @Test fun aPushForSomeoneElseOrOfAnUnknownShapeIsDropped() {
        assertNull("signed out", Push.note(push("friend_request", "user" to ben), null))
        assertNull("sent to the account signed in before", Push.note(push("friend_request", "user" to ben), ben))
        assertNull("a kind this app does not know", Push.note(push("lift_logged", "user" to ben), me))
        assertNull("no id to open", Push.note(push("friend_accepted"), me))
        assertNull("an id that is not one", Push.note(push("challenge_invite", "challenge" to "../settings"), me))
        assertNull("no name", Push.note(push("friend_request", "user" to ben) - "name", me))
        assertNull("a name of control characters only", Push.note(push("friend_request", "user" to ben) + ("name" to "\u0007\n"), me))
    }

    @Test fun aNameIsAtMostFortyCharactersAndCannotReorderTheSentence() {
        val hostile = "‮" + "x".repeat(60) + "\n"
        val text = Push.note(push("friend_request", "user" to ben) + ("name" to hostile), me)!!.text
        assertEquals("⁨‮${"x".repeat(39)}⁩ sent you a friend request.", text)
    }

    @Test fun ordinals() {
        assertEquals(listOf("1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "101st"), listOf(1, 2, 3, 4, 11, 12, 13, 21, 22, 101).map(Push::ordinal))
    }

    @Test fun pushIsOffWithoutAllFourFirebaseValues() {
        assertNull(Push.options("", "1:2:android:3", "key", "123"))
        assertNull(Push.options("project", "1:2:android:3", "key", " "))
        assertNotNull(Push.options("project", "1:2:android:3", "key", "123"))
        assertFalse("this build has no Firebase values", Push.on)
        assertFalse(Push.start(app))
        assertTrue("Firebase never started", FirebaseApp.getApps(app).isEmpty())
    }

    @Test fun aPushWhoseScreenIsInFrontReadsItAgainInstead() {
        val accepted = Push.note(push("friend_accepted", "user" to ben), me)!!
        assertFalse("app in the background", Push.refreshes(accepted))
        Push.resumed = true
        Push.screen = Push.challenge(ch)
        assertFalse("another screen", Push.refreshes(accepted))
        Push.screen = Push.friend(ben)
        assertTrue("that friend's page", Push.refreshes(accepted))
        Push.screen = Push.SOCIAL
        assertTrue("Social, which lists friends and challenges", Push.refreshes(accepted))
        Push.resumed = false
        assertFalse("Social, with the app behind another", Push.refreshes(accepted))
    }

    @Test fun onlyATargetOfOursOpensFromOutside() {
        fun open(target: String?, action: String = Push.ACTION_OPEN) = Push.opening(Intent(action).putExtra(Push.EXTRA_TARGET, target))
        assertEquals(Push.SOCIAL, open("social"))
        assertEquals("friend/$ben", open("friend/$ben"))
        assertEquals("challenge/$ch", open("challenge/$ch"))
        for (bad in listOf(null, "", "settings", "friend/", "friend/../settings", "challenge/$ch/edit", "friend/${ben.uppercase()}", "lift/$ch", " social"))
            assertNull(bad, open(bad))
        assertNull("another action", open(Push.SOCIAL, Intent.ACTION_VIEW))
    }

    @Test fun postingUsesItsChannelReplacesByTagAndOpensTheTarget() {
        val nm = app.getSystemService(NotificationManager::class.java)
        Push.post(app, Push.note(push("challenge_joined", "challenge" to ch, "mine" to "true"), me)!!)
        Push.post(app, Push.note(push("challenge_joined", "challenge" to ch, "mine" to "true") + ("name" to "Ada"), me)!!)
        Push.post(app, Push.note(push("friend_request", "user" to ben), me)!!)
        assertEquals(listOf("Challenges", "Friends"), nm.notificationChannels.filter { it.id in setOf(Push.FRIENDS, Push.CHALLENGES) }.map { it.name.toString() }.sorted())
        val shown = shadowOf(nm).activeNotifications.associateBy { it.tag }
        assertEquals(setOf("challenge/$ch", "request/$ben"), shown.keys)
        val joined = shown.getValue("challenge/$ch").notification
        assertEquals(Push.CHALLENGES, joined.channelId)
        assertEquals("⁨Ada⁩ joined your challenge.", joined.extras.getCharSequence("android.text").toString())
        val open: Intent = shadowOf(joined.contentIntent).savedIntent
        assertEquals(MainActivity::class.java.name, open.component!!.className)
        assertEquals(Push.ACTION_OPEN, open.action)
        assertEquals("challenge/$ch", open.getStringExtra(Push.EXTRA_TARGET))
        assertTrue("a replaced notification does not sound again", joined.flags and Notification.FLAG_ONLY_ALERT_ONCE != 0)
        assertEquals(Push.SOCIAL, shadowOf(shown.getValue("request/$ben").notification.contentIntent).savedIntent.getStringExtra(Push.EXTRA_TARGET))
    }
}
