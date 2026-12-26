package dev.gzclp.tracker

import android.app.Activity
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.FlutterException
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.nio.ByteBuffer

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class GoogleSignInTest {
    @Test
    fun `a sheet Android closed ends the sign-in once`() {
        lateinit var handler: BinaryMessenger.BinaryMessageHandler
        val messenger = object : BinaryMessenger {
            override fun send(channel: String, message: ByteBuffer?) = Unit
            override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) = Unit
            override fun setMessageHandler(channel: String, h: BinaryMessenger.BinaryMessageHandler?) { handler = h!! }
        }
        GoogleSignIn.register(Robolectric.buildActivity(Activity::class.java).create().get(), messenger)
        val replies = mutableListOf<String>()
        handler.onMessage(StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("request", "client")).apply { flip() }) { reply ->
            replies += runCatching { StandardMethodCodec.INSTANCE.decodeEnvelope(reply!!.apply { flip() }) }.exceptionOrNull().let { (it as FlutterException).code }
        }
        GoogleSignIn.closed()
        GoogleSignIn.closed()
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("cancelled"), replies)
    }
}
