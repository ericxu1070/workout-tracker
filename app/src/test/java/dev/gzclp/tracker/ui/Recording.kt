package dev.gzclp.tracker.ui

import org.junit.Assume.assumeTrue

/**
 * Skips a test that only renders shots unless shots are being recorded: `recordRoborazziDebug`, which CI's screenshots job runs, records
 * them; `testDebugUnitTest` has nothing for it to check.
 */
fun assumeRecording() = assumeTrue(
    "renders shots only, so it runs under recordRoborazziDebug (as CI does) and not under testDebugUnitTest",
    System.getProperty("roborazzi.test.record") == "true",
)
