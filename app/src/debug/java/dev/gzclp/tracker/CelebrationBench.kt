package dev.gzclp.tracker

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalView
import dev.gzclp.tracker.log.DayNeeds
import dev.gzclp.tracker.log.Streak
import dev.gzclp.tracker.ui.CelebrationOverlay
import dev.gzclp.tracker.ui.Celebrations
import dev.gzclp.tracker.ui.Feel
import dev.gzclp.tracker.ui.GzTheme
import dev.gzclp.tracker.ui.HomeScreen
import dev.gzclp.tracker.ui.LocalMotion
import dev.gzclp.tracker.ui.Motion
import dev.gzclp.tracker.ui.Palettes
import dev.gzclp.tracker.ui.RippleClock
import dev.gzclp.tracker.ui.TabFrame
import dev.gzclp.tracker.ui.Tab
import dev.gzclp.tracker.ui.effectsFor
import dev.gzclp.tracker.ui.party
import dev.gzclp.tracker.ui.ripples
import kotlinx.coroutines.delay
import java.time.LocalDate

/**
 * One celebration over the Workout tab of the app's own log, to record and time it: a milestone of [days], or a record with
 * --ez record true, in Loaded or Performance, in the light or dark theme, still with --ez still true:
 * adb shell am start -n dev.gzclp.tracker.debug/dev.gzclp.tracker.CelebrationBench --ei days 112 --ez loaded true -e theme dark
 */
class CelebrationBench : ComponentActivity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val model = AppModel.get(this)
        val days = intent.getIntExtra("days", 7)
        val loaded = intent.getBooleanExtra("loaded", true)
        val still = intent.getBooleanExtra("still", false)
        val record = intent.getBooleanExtra("record", false)
        val p = if (intent.getStringExtra("theme") == "light") Palettes.light else Palettes.dark
        setContent {
            val view = LocalView.current
            val motion = remember { effectsFor(loaded, !still).let { fx -> Motion(fx, feel = Feel(this, view).takeIf { fx.isNotEmpty() }) } }
            val celebrations = remember { Celebrations() }
            LaunchedEffect(Unit) {
                delay(intent.getLongExtra("delay", 1500))
                if (record) celebrations.record("New record: Squat 245 lb", Offset(view.width * 0.86f, view.height * 0.42f))
                else celebrations.streak(Streak(days, DayNeeds(LocalDate.now(), true, true, true, false), null))
            }
            GzTheme(if (loaded) p.withGlass(true) else p) {
                CompositionLocalProvider(LocalMotion provides motion) {
                    RippleClock(motion.water)
                    Box(Modifier.fillMaxSize().ripples(motion.ripples)) {
                        TabFrame(Tab.Workout, {}) { HomeScreen(model.store.state.value, {}, {}, streakOf = { model.streak(it) }) }
                        CelebrationOverlay(celebrations, party(loaded, !still), motion)
                    }
                }
            }
        }
    }
}
