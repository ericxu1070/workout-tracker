package dev.gzclp.tracker

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class ShareTest {
    private val activity: Activity = Robolectric.buildActivity(Activity::class.java).setup().get()
    private var replied: String? = null

    private fun call(method: String, args: Any?) = Share.handle(
        activity, MethodCall(method, args),
        object : MethodChannel.Result {
            override fun success(result: Any?) { replied = "success" }
            override fun error(code: String, message: String?, details: Any?) { replied = "error" }
            override fun notImplemented() { replied = "notImplemented" }
        },
    )

    @Test fun textOpensTheChooserOverAPlainTextSend() {
        val text = "Add me as a friend in Repsilon with my friend code ABCD-EFGH."
        call("text", text)
        assertEquals("success", replied)
        val chooser = shadowOf(activity).nextStartedActivity
        assertEquals(Intent.ACTION_CHOOSER, chooser.action)
        @Suppress("DEPRECATION")
        val send = chooser.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)!!
        assertEquals(Intent.ACTION_SEND, send.action)
        assertEquals("text/plain", send.type)
        assertEquals(text, send.getStringExtra(Intent.EXTRA_TEXT))
        assertNull(chooser.getCharSequenceExtra(Intent.EXTRA_TITLE))
    }

    @Test fun anythingElseStartsNothing() {
        assertThrows(NullPointerException::class.java) { call("text", null) }
        assertNull(replied)
        call("open", "x")
        assertEquals("notImplemented", replied)
        assertTrue(shadowOf(activity).nextStartedActivity == null)
    }
}
