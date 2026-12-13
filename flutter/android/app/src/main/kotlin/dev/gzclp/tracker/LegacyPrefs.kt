package dev.gzclp.tracker

import android.content.Context
import java.io.File

/**
 * The Kotlin app's settings files, read for the Flutter app's one-time carry-over (`oracle/carryover.md`). Only read: a
 * rollback reinstalls the Kotlin app, which reads them as they were.
 */
object LegacyPrefs {
    const val CHANNEL = "dev.gzclp.tracker/legacy_prefs"
    val FILES = setOf("gzclp", "account", "celebrations")

    /** The file [name] as `key -> [type, value]`, or null when the Kotlin app never wrote it. */
    fun read(context: Context, name: String): Map<String, List<Any?>>? {
        if (!File(context.dataDir, "shared_prefs/$name.xml").exists()) return null
        return typed(context.getSharedPreferences(name, Context.MODE_PRIVATE).all)
    }

    /** Each value with its Kotlin type, which the message codec would lose: Int and Long both reach Dart as int, a Set not at all. */
    fun typed(all: Map<String, *>): Map<String, List<Any?>> = all.mapValues { (_, v) ->
        when (v) {
            is String -> listOf("String", v)
            is Boolean -> listOf("Boolean", v)
            is Int -> listOf("Int", v)
            is Long -> listOf("Long", v)
            is Float -> listOf("Float", v.toDouble())
            is Set<*> -> if (v.all { it is String }) listOf("StringSet", v.map { it as String }.sorted()) else listOf("Unknown", null)
            else -> listOf("Unknown", null)
        }
    }
}
