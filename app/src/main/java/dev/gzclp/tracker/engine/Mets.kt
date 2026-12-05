package dev.gzclp.tracker.engine

/** A Compendium [code] and its MET [value]. In a speed ladder, [fromMph] is the lowest speed the row applies at. */
data class Met(val code: String, val value: Double, val fromMph: Double = 0.0)

/**
 * MET values from the 2024 Adult Compendium of Physical Activities, read from pacompendium.com. A code's first two
 * digits name its page: 01 /bicycling/, 02 /conditioning-exercise/, 03 /dancing/, 12 /running/, 15 /sports/,
 * 17 /walking/, 18 /water-activities/, 19 /winter-activities/. Wheelchair, roller hockey and pickleball have no row
 * there, so they get no value, like a custom activity and Other.
 */
object Mets {
    private val running = listOf(
        Met("12026", 3.3), Met("12028", 6.5, 4.0), Met("12029", 7.8, 4.3), Met("12030", 8.5, 5.0), Met("12045", 9.0, 5.5),
        Met("12050", 9.3, 6.0), Met("12060", 10.5, 6.7), Met("12070", 11.0, 7.0), Met("12080", 11.8, 7.5), Met("12090", 12.0, 8.0),
        Met("12100", 12.5, 8.6), Met("12110", 13.0, 9.0), Met("12115", 14.8, 9.3), Met("12120", 14.8, 10.0), Met("12130", 16.8, 11.0),
        Met("12132", 18.5, 12.0), Met("12134", 19.8, 13.0), Met("12135", 23.0, 14.0),
    )
    private val walking = listOf(
        Met("17151", 2.3), Met("17152", 2.8, 2.0), Met("17170", 3.0, 2.5), Met("17190", 3.8, 2.8), Met("17200", 4.8, 3.5),
        Met("17220", 5.5, 4.0), Met("17230", 7.0, 4.5), Met("17231", 8.5, 5.0),
    )
    private val cycling = listOf(
        Met("01010", 4.0), Met("01020", 6.8, 10.0), Met("01030", 8.0, 12.0), Met("01040", 10.0, 14.0), Met("01050", 12.0, 16.0),
        Met("01060", 16.8, 20.0),
    )
    private val ladders = mapOf("running" to running, "treadmill" to running, "walking" to walking, "cycling" to cycling)

    private val general = mapOf(
        "running" to Met("12150", 8.0), "treadmill" to Met("12150", 8.0), "walking" to Met("17160", 3.5),
        "hiking" to Met("17080", 6.0), "cycling" to Met("01014", 7.0), "stationary_bike" to Met("01200", 6.8),
        "swimming" to Met("18240", 5.8), "open_water_swim" to Met("18300", 6.0), "rowing_machine" to Met("02071", 5.0),
        "rowing" to Met("18070", 3.5), "paddling" to Met("18100", 5.0), "elliptical" to Met("02048", 5.0),
        "inline_skating" to Met("15591", 7.5), "cross_country_skiing" to Met("19090", 8.5), "snowshoeing" to Met("19190", 5.3),
        "stair_climber" to Met("02065", 9.3), "stairs" to Met("17131", 6.8), "jump_rope" to Met("02068", 11.0),
        "hiit" to Met("02214", 11.0), "boot_camp" to Met("02008", 5.0), "fitness_class" to Met("02000", 7.3),
        "calisthenics" to Met("02022", 3.8), "yoga" to Met("02150", 2.3), "pilates" to Met("02105", 2.8),
        "stretching" to Met("02101", 2.3), "dancing" to Met("03070", 3.8), "boxing" to Met("15110", 5.8),
        "kickboxing" to Met("15457", 7.3), "martial_arts" to Met("15430", 10.3), "climbing" to Met("15533", 8.0),
        "gymnastics" to Met("15300", 3.8), "basketball" to Met("15055", 7.5), "soccer" to Met("15610", 7.0),
        "american_football" to Met("15210", 8.0), "volleyball" to Met("15710", 4.0), "baseball" to Met("15620", 5.0),
        "softball" to Met("15620", 5.0), "ice_hockey" to Met("15360", 8.0), "rugby" to Met("15560", 8.3),
        "lacrosse" to Met("15460", 8.0), "ultimate" to Met("15250", 8.0), "cricket" to Met("15150", 4.8),
        "handball" to Met("15330", 8.0), "water_polo" to Met("18360", 10.0), "tennis" to Met("15675", 6.8),
        "badminton" to Met("15030", 5.5), "squash" to Met("15652", 7.3), "racquetball" to Met("15530", 7.0),
        "table_tennis" to Met("15660", 4.0), "golf" to Met("15255", 4.5), "fencing" to Met("15200", 6.0),
        "skiing" to Met("19075", 7.0), "snowboarding" to Met("19201", 7.5), "ice_skating" to Met("19030", 7.0),
        "surfing" to Met("18220", 3.0),
    )

    /**
     * The row for a session of [activity]: walking, running and cycling with a distance and a time take the speed band
     * their average speed (to 0.01 mph) falls in; everything else takes the activity's general row. Null with no row.
     */
    fun of(activity: String, distanceM: Int?, durationSec: Long): Met? {
        val ladder = ladders[activity]
        if (ladder != null && distanceM != null && distanceM > 0 && durationSec > 0) {
            val mph = Math.round(distanceM / DistanceUnit.MI.meters / (durationSec / 3600.0) * 100) / 100.0
            return ladder.last { it.fromMph <= mph }
        }
        return general[activity]
    }

    /** kcal = MET x body weight in kg x hours. */
    fun kcal(met: Double, bodyLb: Double, durationSec: Long): Double = met * bodyLb * Norms.KG_PER_LB * durationSec / 3600.0
}
