package dev.gzclp.tracker

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager.GET_META_DATA
import android.content.pm.PackageManager.MATCH_DISABLED_COMPONENTS
import dev.gzclp.tracker.quicklog.QuickLog
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.xmlpull.v1.XmlPullParser

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class IconMenuTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val names = "http://schemas.android.com/apk/res/android"

    /** Every entry of `res/xml/shortcuts.xml`: its id, and what a tap on it starts. */
    private fun entries(): List<Pair<String, Intent>> {
        val found = mutableListOf<Pair<String, Intent>>()
        val xml = context.resources.getXml(R.xml.shortcuts)
        var id = ""
        while (xml.next() != XmlPullParser.END_DOCUMENT) {
            if (xml.eventType != XmlPullParser.START_TAG) continue
            if (xml.name == "shortcut") id = xml.getAttributeValue(names, "shortcutId")
            if (xml.name == "intent") {
                val app = context.getString(xml.getAttributeResourceValue(names, "targetPackage", 0))
                found += id to Intent(xml.getAttributeValue(names, "action")).setClassName(app, xml.getAttributeValue(names, "targetClass"))
            }
        }
        return found
    }

    @Test
    fun `the menu keeps its ids, order and actions`() = assertEquals(
        listOf("water" to QuickLog.ACTION_WATER, "meal" to QuickLog.ACTION_FOOD, "scan" to Alarms.ACTION_SCAN, "workout" to Alarms.ACTION_START),
        entries().map { (id, tap) -> id to tap.action },
    )

    @Test
    fun `the icon of every color has the menu`() {
        for (name in AppIcon.ENTRIES.values) {
            val entry = context.packageManager.getActivityInfo(
                ComponentName(context.packageName, "dev.gzclp.tracker.$name"), GET_META_DATA or MATCH_DISABLED_COMPONENTS,
            )
            assertEquals(name, R.xml.shortcuts, entry.metaData.getInt("android.app.shortcuts"))
        }
    }

    @Test
    fun `each entry goes through a door no other app can open, and its tap reaches the app once`() {
        for ((id, tap) in entries()) {
            assertEquals(ComponentName(context, ShortcutActivity::class.java), tap.component)
            assertFalse(context.packageManager.getActivityInfo(tap.component!!, 0).exported)
            val door = Robolectric.buildActivity(ShortcutActivity::class.java, tap).create().get()
            assertTrue(door.isFinishing)
            val opened = shadowOf(door).nextStartedActivity
            assertEquals(ComponentName(context, AppActivity::class.java), opened.component)
            assertEquals(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP, opened.flags)
            repeat(2) { Alarms.tapped(context, opened) }
            assertEquals(id, tap.action, Alarms.next())
            assertNull(Alarms.next())
        }
    }

    @Test
    fun `another app can not log a cup or start a workout`() {
        for (action in listOf(QuickLog.ACTION_WATER, Alarms.ACTION_START)) {
            Alarms.tapped(context, Intent(context, AppActivity::class.java).setAction(action))
            assertNull(action, Alarms.next())
        }
    }
}
