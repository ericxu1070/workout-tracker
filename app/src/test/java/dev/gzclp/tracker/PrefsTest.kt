package dev.gzclp.tracker

import androidx.test.core.app.ApplicationProvider
import dev.gzclp.tracker.ui.Mode
import dev.gzclp.tracker.ui.Palettes
import dev.gzclp.tracker.ui.Theme
import dev.gzclp.tracker.ui.Tint
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class PrefsTest {
    @Test fun themeDefaultsToDarkBlueAndKeepsAChosenOne() {
        val prefs = Prefs(ApplicationProvider.getApplicationContext())
        assertEquals(Theme(Mode.Dark, Tint.Blue), prefs.theme)
        prefs.theme = Theme(Mode.System, Tint.Green)
        assertEquals(Theme(Mode.System, Tint.Green), Prefs(ApplicationProvider.getApplicationContext()).theme)
    }

    @Test fun everyOldThemeIdBecomesAModeAndATintOnFirstLaunch() {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        val raw = context.getSharedPreferences("gzclp", android.content.Context.MODE_PRIVATE)
        for ((id, want) in Palettes.saved + ("glass" to Theme(Mode.Dark, Tint.Blue)) + ("laptop" to Theme(Mode.Dark, Tint.Green))) {
            raw.edit().clear().putString("theme", id).putString("laptop_theme", "mode = \"dark\"\naccent = \"#7daea3\"\n").commit()
            assertEquals(id, want, Prefs(context).theme)
            assertEquals(id, false, raw.contains("theme") || raw.contains("laptop_theme"))
            assertEquals(id, want, Prefs(context).theme)
        }
    }

    @Test fun theOldLiquidGlassThemeLoadsAsDarkBlueInLoaded() {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        context.getSharedPreferences("gzclp", android.content.Context.MODE_PRIVATE).edit().putString("theme", "glass").commit()
        val prefs = Prefs(context)
        assertEquals(Theme(Mode.Dark, Tint.Blue), prefs.theme)
        assertEquals(true, prefs.loaded)
        // Loaded stays on after choosing another theme, and off once Performance is chosen.
        prefs.theme = Theme(Mode.Light, Tint.Graphite)
        assertEquals(true, Prefs(context).loaded)
        prefs.loaded = false
        assertEquals(false, Prefs(context).loaded)
        assertEquals(Theme(Mode.Light, Tint.Graphite), Prefs(context).theme)
    }

    @Test fun theLiquidGlassSwitchCarriesOverToMotionAndAnUntouchedOneTakesTheDefault() {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        val raw = context.getSharedPreferences("gzclp", android.content.Context.MODE_PRIVATE)
        assertEquals(Prefs.LOADED_BY_DEFAULT, Prefs(context).loaded)
        raw.edit().putBoolean("glass", false).commit()
        assertEquals(false, Prefs(context).loaded)
        raw.edit().putBoolean("glass", true).commit()
        assertEquals(true, Prefs(context).loaded)
    }

    @Test fun theBuildDefaultsToAthleticAndKeepsAChosenOne() {
        val prefs = Prefs(ApplicationProvider.getApplicationContext())
        assertEquals("athletic", prefs.bodyBuild)
        prefs.bodyBuild = "normal"
        assertEquals("normal", Prefs(ApplicationProvider.getApplicationContext()).bodyBuild)
    }

    @Test fun waterGoalSetBeforeAutoGoalsCarriesOverButTheOldDefaultDoesNot() {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        val raw = context.getSharedPreferences("gzclp", android.content.Context.MODE_PRIVATE)
        raw.edit().putInt("water_goal_ml", 3200).commit()
        assertEquals(3200, Prefs(context).waterGoalOverrideMl)
        raw.edit().clear().putInt("water_goal_ml", 2500).commit()
        assertEquals(null, Prefs(context).waterGoalOverrideMl)
        val prefs = Prefs(context)
        prefs.waterGoalOverrideMl = 2600
        assertEquals(2600, Prefs(context).waterGoalOverrideMl)
        prefs.waterGoalOverrideMl = null
        assertEquals(null, Prefs(context).waterGoalOverrideMl)
    }
}
