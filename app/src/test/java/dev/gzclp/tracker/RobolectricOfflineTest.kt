package dev.gzclp.tracker

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Robolectric takes its Android jar from Gradle's resolution and never downloads one at test time (#187). */
class RobolectricOfflineTest {
    @Test fun robolectricRunsOfflineFromJarsGradleResolved() {
        assertEquals("true", System.getProperty("robolectric.offline"))
        val jars = File(System.getProperty("robolectric.dependency.dir") ?: "").list()?.toList().orEmpty()
        assertTrue("$jars", "android-all-instrumented-15-robolectric-13954326-i7.jar" in jars)
    }
}
