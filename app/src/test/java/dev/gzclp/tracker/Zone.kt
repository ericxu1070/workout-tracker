package dev.gzclp.tracker

import org.junit.rules.ExternalResource
import java.time.ZoneId
import java.util.TimeZone

/**
 * Runs [block] with the process's default zone set to [zone], then puts back the zone it had. Every test class shares one process,
 * so a zone left changed would decide what the next class sees; [TestHygieneTest] fails a test file that sets the zone any other way.
 */
fun inZone(zone: ZoneId, block: () -> Unit) {
    val was = TimeZone.getDefault()
    TimeZone.setDefault(TimeZone.getTimeZone(zone))
    try {
        block()
    } finally {
        TimeZone.setDefault(was)
    }
}

/** [inZone] around each test of a class, the model built in its `@Before` included. */
class InZone(private val zone: ZoneId) : ExternalResource() {
    private var was: TimeZone? = null

    override fun before() {
        was = TimeZone.getDefault()
        TimeZone.setDefault(TimeZone.getTimeZone(zone))
    }

    override fun after() = TimeZone.setDefault(was)
}
