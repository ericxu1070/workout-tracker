package dev.gzclp.tracker.ui

import androidx.compose.ui.graphics.Color
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ThemeChoiceTest {
    /** The accents the Omarchy themes had, as their files named them. */
    private val omarchyAccents = mapOf(
        "catppuccin-latte" to 0x1e66f5, "catppuccin" to 0x89b4fa, "city-783" to 0xff5c5c, "deep-ocean" to 0x3ee6d6, "desert-dusk" to 0xe8925a,
        "ethereal" to 0x7d82d9, "everforest" to 0x7fbbb3, "flexoki-light" to 0x205ea6, "gruvbox" to 0x7daea3, "hackerman" to 0x82fb9c,
        "kanagawa" to 0xdcd7ba, "last-horizon" to 0xb59790, "lumon" to 0x8bc9eb, "lupine" to 0x3264eb, "matte-black" to 0xe68e0d,
        "miasma" to 0x78824b, "nord" to 0x81a1c1, "retro-82" to 0xfaa968, "ristretto" to 0xf38d70, "rose-pine" to 0x56949f,
        "solitude" to 0x798186, "starship" to 0xff9f0a, "vantablack" to 0x8d8d8d, "white" to 0x6e6e6e,
    )
    private val lightOmarchy = setOf("catppuccin-latte", "flexoki-light", "lupine", "rose-pine", "white")

    @Test fun systemFollowsThePhoneInTheChosenTint() {
        assertEquals(Palettes.dark, Palettes.resolve(Theme(Mode.System, Tint.Graphite), systemDark = true))
        assertEquals(Palettes.light, Palettes.resolve(Theme(Mode.System, Tint.Graphite), systemDark = false))
        assertEquals(Palettes.of(false, Tint.Teal), Palettes.resolve(Theme(Mode.System, Tint.Teal), systemDark = false))
        assertEquals(false, Palettes.resolve(Theme(Mode.Light, Tint.Teal), systemDark = true).dark)
    }

    @Test fun graphiteIsPlainLightAndDarkAndEveryOtherTintTintsItsPages() {
        assertTrue(Palettes.of(true, Tint.Graphite) === Palettes.dark)
        assertTrue(Palettes.of(false, Tint.Graphite) === Palettes.light)
        assertEquals(Color(0xFF000000), Palettes.dark.bg)
        assertEquals(Color(0xFFF2F2F7), Palettes.light.bg)
        val pages = Palettes.all.map { it.bg }
        assertEquals(14, pages.distinct().size)
    }

    @Test fun theDefaultIsDarkBlueNearTokyoNight() {
        assertEquals(Theme(Mode.Dark, Tint.Blue), Theme.DEFAULT)
        assertEquals("Dark · Blue", Theme.DEFAULT.label)
        val p = Palettes.darkBlue
        for ((old, now) in listOf(0xFF1A1B26 to p.bg, 0xFF24283B to p.elevated, 0xFF7AA2F7 to p.accent)) {
            val o = Color(old)
            for ((a, b) in listOf(o.red to now.red, o.green to now.green, o.blue to now.blue)) assertEquals("Tokyo Night $o vs $now", a, b, 0.06f)
        }
    }

    @Test fun eachPaletteIsOneInstanceAndSoIsItsLiquidGlass() {
        for (d in listOf(true, false)) for (t in Tint.entries) {
            val p = Palettes.of(d, t)
            assertTrue(p === Palettes.of(d, t))
            assertTrue(p === Palettes.resolve(Theme(if (d) Mode.Dark else Mode.Light, t), !d))
            assertTrue(p.withGlass(true) === p.withGlass(true))
            assertTrue(p.withGlass(true).glass)
            assertTrue(p.withGlass(false) === p)
            assertTrue(p.withGlass(true).withGlass(true) === p.withGlass(true))
        }
    }

    @Test fun everyOmarchyThemeMapsToItsLightnessAndTheTintNearestItsAccent() {
        for ((id, accent) in omarchyAccents) {
            val want = Theme(if (id in lightOmarchy) Mode.Light else Mode.Dark, Palettes.nearest(Color(0xFF000000 or accent.toLong())))
            assertEquals(id, want, Palettes.saved[id])
            assertEquals(id, want, Palettes.migrate(id, null))
        }
        assertEquals(Tint.Graphite, Palettes.nearest(Color(0xFF8D8D8D)))
        assertEquals(Tint.Graphite, Palettes.nearest(Color(0xFFDCD7BA)))
        assertEquals(Tint.Green, Palettes.nearest(Color(0xFF7DAEA3)))
    }

    @Test fun theBuiltInThemesMapAsTheyLooked() {
        for ((id, want) in listOf(
            "light" to Theme(Mode.Light, Tint.Graphite), "dark" to Theme(Mode.Dark, Tint.Graphite), "system" to Theme(Mode.System, Tint.Graphite),
            "tokyo" to Theme(Mode.Dark, Tint.Blue), "midnight" to Theme(Mode.Dark, Tint.Blue), "jade" to Theme(Mode.Dark, Tint.Green),
        )) assertEquals(id, want, Palettes.migrate(id, null))
        assertEquals(30, Palettes.saved.size)
    }

    @Test fun theLaptopThemeMapsFromItsCachedFile() {
        val gruvbox = "name = \"gruvbox\"\nmode = \"dark\"\nbackground = \"#282828\"\naccent = \"#7daea3\"\n"
        assertEquals(Theme(Mode.Dark, Tint.Green), Palettes.migrate("laptop", gruvbox))
        val latte = "name = \"catppuccin-latte\"\nmode = \"light\"\naccent = \"#1e66f5\"\n"
        assertEquals(Theme(Mode.Light, Tint.Blue), Palettes.migrate("laptop", latte))
        assertEquals(Theme(Mode.Light, Tint.Graphite), Palettes.migrate("laptop", "mode = \"light\"\naccent = \"#8d8d8d\"\n"))
        assertEquals(Theme.DEFAULT, Palettes.migrate("laptop", null))
        assertEquals(Theme.DEFAULT, Palettes.migrate("no-such-theme", null))
    }
}
