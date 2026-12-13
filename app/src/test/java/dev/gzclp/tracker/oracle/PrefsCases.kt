package dev.gzclp.tracker.oracle

import android.content.Context
import android.content.SharedPreferences
import dev.gzclp.tracker.Prefs
import dev.gzclp.tracker.account.Account
import dev.gzclp.tracker.account.AccountModel
import dev.gzclp.tracker.account.Lifts
import dev.gzclp.tracker.account.SocialModel
import dev.gzclp.tracker.engine.Plates
import dev.gzclp.tracker.engine.Tier
import dev.gzclp.tracker.log.WaterLog
import dev.gzclp.tracker.ui.Celebration
import dev.gzclp.tracker.ui.Celebrations
import dev.gzclp.tracker.ui.Mode
import dev.gzclp.tracker.ui.Palettes
import dev.gzclp.tracker.ui.Theme
import dev.gzclp.tracker.ui.Tint
import kotlinx.serialization.json.JsonElement
import java.lang.reflect.Modifier
import java.util.Random

/**
 * The settings the Kotlin app keeps in its three SharedPreferences files, for the Flutter carry-over (`oracle/carryover.md`).
 * A `carry` case is a raw `gzclp` file, each value tagged with its Kotlin type as the legacy channel sends it, and every
 * [Prefs] getter's answer on it, `saveToGallery` read first as `AppModel` does.
 */
class PrefsCases(private val context: Context) {
    private val gzclp: SharedPreferences = context.getSharedPreferences("gzclp", Context.MODE_PRIVATE)

    val files: Map<String, () -> List<JsonElement>> = linkedMapOf("prefs" to ::all)

    /** Public getters of [Prefs] that [values] does not read; the test fails on any. */
    fun unread(): Set<String> = Prefs::class.java.declaredMethods
        .filter { Modifier.isPublic(it.modifiers) && it.name.startsWith("get") && it.parameterCount == 0 }
        .map { it.name.removePrefix("get").replaceFirstChar(Char::lowercase) }.toSet() - values(Prefs(context)).keys

    private fun all(): List<JsonElement> = listOf(ranges(), account(), celebrations()) + carries()

    private fun case(input: Map<String, Any?>, out: Any?): JsonElement = EngineCasesB.j(mapOf("in" to input, "out" to out))

    private fun values(p: Prefs): Map<String, Any?> = linkedMapOf(
        "saveToGallery" to p.saveToGallery,
        "theme" to mapOf("mode" to p.theme.mode.name, "tint" to p.theme.tint.name),
        "rest" to Tier.entries.associate { it.id to p.rest(it) },
        "folderUri" to p.folderUri,
        "lastSyncMillis" to p.lastSyncMillis,
        "lastSyncError" to p.lastSyncError,
        "restEndMillis" to p.restEndMillis,
        "restTotalSec" to p.restTotalSec,
        "restLabel" to p.restLabel,
        "warmups" to p.warmups,
        "showPlates" to p.showPlates,
        "plates" to p.plates.let { pl -> mapOf("bar" to pl.bar, "pairs" to Plates.SIZES.associate { Plates.label(it) to pl.pairs[it] }) },
        "bodyFemale" to p.bodyFemale,
        "birthYear" to p.birthYear,
        "bodyBuild" to p.bodyBuild,
        "weighInReminder" to p.weighInReminder,
        "weighInMinutes" to p.weighInMinutes,
        "workoutMode" to p.workoutMode,
        "cardioGoalMin" to p.cardioGoalMin,
        "autoAdaptWeights" to p.autoAdaptWeights,
        "waterGoalOverrideMl" to p.waterGoalOverrideMl,
        "waterCupMl" to p.waterCupMl,
        "waterReminder" to p.waterReminder,
        "waterRemindedMillis" to p.waterRemindedMillis,
        "mealReminder" to p.mealReminder,
        "scanNoticeSeen" to p.scanNoticeSeen,
        "stretchReminder" to p.stretchReminder,
        "stretchReminderMinutes" to p.stretchReminderMinutes,
        "stretchSound" to p.stretchSound,
        "stretchHaptics" to p.stretchHaptics,
        "stretchRoutine" to p.stretchRoutine,
        "onboarding" to p.onboarding,
    )

    private fun tagged(all: Map<String, *>): Map<String, Any?> = all.toSortedMap().mapValues { (_, v) ->
        when (v) {
            is Set<*> -> listOf("StringSet", v.map { it as String }.sorted())
            else -> listOf(v!!::class.simpleName, v)
        }
    }

    private fun raw(fill: SharedPreferences.Editor.() -> Unit): Map<String, Any?> {
        gzclp.edit().clear().apply { fill() }.commit()
        return tagged(gzclp.all)
    }

    private fun carry(setting: String?, file: Map<String, Any?>): JsonElement {
        gzclp.edit().clear().commit()
        val e = gzclp.edit()
        file.forEach { (k, tv) ->
            val (tag, v) = tv as List<*>
            when (tag) {
                "String" -> e.putString(k, v as String)
                "Boolean" -> e.putBoolean(k, v as Boolean)
                "Int" -> e.putInt(k, v as Int)
                "Long" -> e.putLong(k, v as Long)
                "Float" -> e.putFloat(k, v as Float)
                "StringSet" -> e.putStringSet(k, (v as List<*>).map { it as String }.toSet())
            }
        }
        e.commit()
        return case(mapOf("kind" to "carry", "setting" to setting, "gzclp" to file), values(Prefs(context)))
    }

    private fun written(setting: String, write: (Prefs) -> Unit): JsonElement {
        gzclp.edit().clear().commit()
        write(Prefs(context))
        return carry(setting, tagged(gzclp.all))
    }

    private fun carries(): List<JsonElement> {
        val out = mutableListOf(carry(null, emptyMap()))
        out += written("theme") { it.theme = Theme(Mode.Light, Tint.Teal) }
        out += written("rest") { p -> Tier.entries.forEachIndexed { i, t -> p.setRest(t, 15 * (i + 3)) } }
        out += written("folderUri") { it.folderUri = "content://com.android.externalstorage.documents/tree/primary%3ASync" }
        out += written("lastSyncMillis") { it.lastSyncMillis = 1_900_000_000_123L }
        out += written("lastSyncError") { it.lastSyncError = "Folder not found" }
        out += written("restEndMillis") { it.restEndMillis = 1_900_000_090_000L }
        out += written("restTotalSec") { it.restTotalSec = 135 }
        out += written("restLabel") { it.restLabel = "Squat 5x3+" }
        out += written("warmups") { it.warmups = false }
        out += written("showPlates") { it.showPlates = false }
        out += written("plates") { it.plates = Plates(35, Plates.SIZES.withIndex().associate { (i, s) -> s to i * 3 % 7 }) }
        out += written("bodyFemale") { it.bodyFemale = true }
        out += written("birthYear") { it.birthYear = 1990 }
        out += written("birthYearCleared") { it.birthYear = null }
        out += written("bodyBuild") { it.bodyBuild = "bodybuilder" }
        out += written("weighInReminder") { it.weighInReminder = false }
        out += written("weighInMinutes") { it.weighInMinutes = 6 * 60 + 45 }
        out += written("workoutMode") { it.workoutMode = 2 }
        out += written("cardioGoalMin") { it.cardioGoalMin = 300 }
        out += written("autoAdaptWeights") { it.autoAdaptWeights = true }
        out += written("waterGoalOverrideMl") { it.waterGoalOverrideMl = 3200 }
        out += written("waterGoalOverrideMlCleared") { it.waterGoalOverrideMl = null }
        out += written("waterCupMl") { it.waterCupMl = 450 }
        out += written("waterReminder") { it.waterReminder = true }
        out += written("waterRemindedMillis") { it.waterRemindedMillis = 1_900_000_500_000L }
        out += written("mealReminder") { it.mealReminder = false }
        out += written("scanNoticeSeen") { it.scanNoticeSeen = true }
        out += written("stretchReminder") { it.stretchReminder = true }
        out += written("stretchReminderMinutes") { it.stretchReminderMinutes = 21 * 60 + 30 }
        out += written("stretchSound") { it.stretchSound = true }
        out += written("stretchHaptics") { it.stretchHaptics = false }
        out += written("stretchRoutine") { it.stretchRoutine = "my-evening" }
        out += written("onboarding") { it.onboarding = Prefs.ONBOARDED }
        out += written("saveToGallery") { it.saveToGallery = true }

        fun legacy(fill: SharedPreferences.Editor.() -> Unit) {
            out += carry("legacy", raw(fill))
        }
        for (id in Palettes.saved.keys + listOf("glass", "laptop", "tokyo-night", "")) legacy { putString("theme", id) }
        legacy { putString("theme", "dark"); putString("mode", "Light"); putString("tint", "Pink") }
        legacy { putString("mode", "Bright"); putString("tint", "Red") }
        val laptops = listOf(
            "mode = \"light\"\naccent = \"#ff0000\"", "accent = \"#888888\"", "accent = \"#7e9cd8\"", "accent = \"#d79921\"",
            "  mode=\"dark\"\n  accent=\"#4FD6BE\"", "accent = \"red\"", "accent = \"#12345\"", "mode = \"light\"", "", "not toml at all",
        )
        for (l in laptops) legacy { putString("theme", "laptop"); putString("laptop_theme", l) }
        val r = Random(301)
        repeat(300) { legacy { putString("theme", "laptop"); putString("laptop_theme", "mode = \"dark\"\naccent = \"#%06x\"".format(r.nextInt(1 shl 24))) } }
        for (cardio in listOf(true, false)) {
            legacy { putBoolean("cardio_mode", cardio) }
            legacy { putBoolean("cardio_mode", cardio); putInt("workout_mode", 2) }
        }
        for (ml in listOf(2500, 3000, 0, 500)) {
            legacy { putInt("water_goal_ml", ml) }
            legacy { putInt("water_goal_ml", ml); putInt("water_goal_override_ml", 1800) }
        }
        legacy { putBoolean("save_to_gallery", false) }
        legacy { putBoolean("save_to_gallery", true); putBoolean("warmups", false) }
        legacy { putBoolean("glass", true) }
        legacy { putInt("birth_year", -4); putInt("water_goal_override_ml", -1); putInt("workout_mode", 7); putString("body_build", "giant") }
        legacy { putInt("rest_t1", 0); putInt("plate_bar", 0); putInt("plate_pairs_45", 99) }
        return out
    }

    private fun ranges(): JsonElement = case(
        mapOf("kind" to "ranges"),
        mapOf(
            "rest" to listOf(15, 600, 15),
            "plateBar" to listOf(5, 100, 5),
            "platePairs" to listOf(0, 20, 1),
            "cardioGoalMin" to listOf(15, 20 * 60, 15),
            "waterGoalMl" to listOf(WaterLog.GOAL_RANGE.first, WaterLog.GOAL_RANGE.last, 100),
            "waterCupMl" to listOf(100, 1000, 50),
            "birthYearsBack" to listOf(13, 90),
            "minutesOfDay" to listOf(0, 24 * 60 - 1),
            "workoutMode" to listOf(0, 2),
            "modes" to Mode.entries.map { it.name },
            "tints" to Tint.entries.map { it.name },
            "builds" to listOf("athletic", "bodybuilder", "normal"),
            "tiers" to Tier.entries.map { it.id },
            "plateSizes" to Plates.SIZES.map(Plates::label),
        ),
    )

    private fun key(owner: Class<*>, name: String): String = owner.getDeclaredField(name).apply { isAccessible = true }.get(null) as String

    private fun account(): JsonElement {
        val m = AccountModel::class.java
        val a = Account::class.java
        fun row(type: String, default: Any?) = mapOf("type" to type, "default" to default)
        return case(
            mapOf("kind" to "account"),
            mapOf(
                "file" to Account.FILE,
                "keys" to mapOf(
                    key(a, "SESSION") to row("String", null),
                    key(a, "EXPIRED") to row("Boolean", false),
                    key(m, "STATE") to row("String", null),
                    key(m, "SEQ") to row("Long", 0),
                    key(m, "LAST") to row("Long", 0),
                    key(m, "AUTO") to row("Boolean", true),
                    key(m, "WAIT_UNTIL") to row("Long", 0),
                    key(m, "LIFTS_FULL") to row("Boolean", false),
                    Lifts.SENT to row("String", null),
                    SocialModel.SENT_TO to row("String", null),
                ),
            ),
        )
    }

    private fun celebrations(): JsonElement {
        val seen = context.getSharedPreferences("celebrations", Context.MODE_PRIVATE)
        seen.edit().clear().commit()
        Celebrations(seen).started(Celebration.Milestone(14, 1, "2030-01-14:14"))
        return case(mapOf("kind" to "celebrations"), mapOf("file" to "celebrations", "keys" to tagged(seen.all)))
    }
}
